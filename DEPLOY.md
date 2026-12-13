# 用 Docker Compose 运行 NetPoP Center

Web 和 control 共用 MySQL 8.4 LTS 的 `netpop` 数据库。Web 在 8443 提供 HTTPS 管理页面，control 在 9445 接收 Agent mTLS 连接，也可主动拨号。MySQL 只接入项目内部网络，数据存放在命名卷 `mysql_data`。Web 和 control 使用数据库应用账号 `netpop`，默认只向宿主回环地址发布端口。

## 准备目录和数据库凭据

请在 Linux 上使用 Docker Compose v2 和 OpenSSL。将 compose.yaml 放到独立目录并进入该目录。

```sh
docker compose pull
umask 077
mkdir -p secrets tls/web tls/control releases
test -e secrets/mysql_app_password || openssl rand -hex 32 >secrets/mysql_app_password
test -e secrets/mysql_root_password || openssl rand -hex 32 >secrets/mysql_root_password
test -e .env || printf 'NETPOP_UID=%s\nNETPOP_GID=%s\n' "$(id -u)" "$(id -g)" > .env
docker compose config --quiet
```

以上 UID/GID 适用于常规 Docker。使用用户映射时，使容器运行账号能读取应用密码文件及其 TLS 私钥。数据库的 root 密码只挂载给 MySQL。首次创建空卷时，MySQL 根据密码文件建立账号；后续启动要保留相应文件。需要固定补丁版本时，可在 `.env` 设置 `NETPOP_MYSQL_IMAGE=mysql:8.4.8`。

## Agent 升级目录

如需提供本版本的升级包，在部署目录解压 agent-releases.tar.gz，保留 releases/ 的文件层级。

打开节点详情的状态页，在 **Agent 升级** 中点击 **查看可用版本**，选择目标版本并确认。列表根据节点上报的架构和当前版本筛选。任务保存在 MySQL 中，节点上线后通过管理会话接收安装包。升级会重启 Agent，业务可能短暂中断。页面显示目标版本、传输进度和最近一次回执状态。

## TLS 与访问地址

| 宿主文件 | 内容 |
| --- | --- |
| `tls/web/cert.pem`、`tls/web/key.pem` | 浏览器信任的 Web 证书链和配套私钥，证书 SAN 包含访问域名，具备 `serverAuth` 用途 |
| `tls/control/cert.pem`、`tls/control/key.pem` | Center 控制证书链和配套私钥，SAN 包含 Agent 拨号使用的域名或 IP，同时具备 `serverAuth` 和 `clientAuth` 用途 |
| `tls/control/ca.pem` | 验证受管 Agent 证书的 CA 公共证书；Agent 端另行信任 Center 的签发 CA 并固定 Center 控制证书指纹 |

有现成证书时直接部署上述文件，并将私钥权限设为 `0600`。仅在全新的本机试用目录中，可用下列命令创建一套短期证书。一套试用 CA 分别签发 Web 和 control 叶证书。CA 私钥留在未挂载的 `issuer` 目录：

```sh
umask 077
mkdir -m 700 issuer
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 30 -subj '/CN=NetPoP Trial CA' \
  -addext 'basicConstraints=critical,CA:TRUE' -addext 'keyUsage=critical,keyCertSign' \
  -keyout issuer/ca.key -out issuer/ca.pem
for role in web control; do
  use=serverAuth
  if [ "$role" = control ]; then use=serverAuth,clientAuth; fi
  openssl req -new -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -subj "/CN=localhost" \
    -keyout "tls/$role/key.pem" -out "issuer/$role.csr"
  printf 'basicConstraints=CA:FALSE\nkeyUsage=digitalSignature\nsubjectAltName=DNS:localhost,IP:127.0.0.1\nextendedKeyUsage=%s\n' "$use" > "issuer/$role.ext"
  openssl x509 -req -days 7 -in "issuer/$role.csr" -CA issuer/ca.pem -CAkey issuer/ca.key \
    -CAcreateserial -extfile "issuer/$role.ext" -out "tls/$role/cert.pem"
done
cp issuer/ca.pem tls/control/ca.pem
```

试用时在专用浏览器配置中信任 `issuer/ca.pem`。正式环境用浏览器已信任的 Web 证书。需要从其他机器访问时，在 `.env` 配置实际监听 IP 和浏览器看到的 HTTPS origin，例如：

```dotenv
NETPOP_WEB_BIND=192.0.2.10
NETPOP_WEB_ORIGIN=https://center.example:8443
NETPOP_CONTROL_BIND=192.0.2.10
```

将示例地址替换为宿主已拥有的地址，证书 SAN 对应各自的访问名称。origin 仅含 HTTPS 协议、主机名和实际外部端口，不带路径与结尾斜杠。只需 Center 主动拨号时，control 的宿主绑定可保留默认值。

## 初始化和登录

证书就位后，在部署目录执行下方命令。Compose 使用已发布的 Center 镜像，等待数据库通过应用账号查询的健康检查，再启动 Web 和 control。

```sh
docker compose up -d
docker compose ps
```

在宿主交互终端为固定 Web 账号 `admin` 设置密码。看到提示后输入 12 至 72 个 UTF-8 字节，终端关闭回显。一次性容器读取相同的数据库凭据。自动化时可加 `-T` 并由密码管理工具通过标准输入提供一行密码。

```sh
docker compose run --rm web admin-init -db netpop
```

现在可以使用账号密码登录 `https://localhost:8443` 或自定义的 HTTPS origin。需要不同端口时，在 `.env` 同时修改 `NETPOP_WEB_PORT` 和 `NETPOP_WEB_ORIGIN`；控制端口由 `NETPOP_CONTROL_PORT` 指定。

使用试用证书时可验证 Web 响应，并取得供 Agent `-peer-pin` 使用的控制证书 SHA-256 指纹：

```sh
curl --fail --cacert issuer/ca.pem https://localhost:8443/ -o /dev/null
openssl x509 -in tls/control/cert.pem -outform DER | openssl dgst -sha256
```

## 接入 Agent

先为每台 Agent 分配独立节点 ID、私钥及双方信任的证书，并在该 Center 数据库中完成指纹绑定。可用离线 CSR 签发流程：在 Agent 本机运行 `identity request`，安全交付 CSR，在 Center 使用 `enrollment token` 与 `enrollment sign`。执行签发时临时挂载签名 CA 的目录和 CSR 交换目录。例如，对已放置 `exchange/pop-a.csr` 的安装目录运行以下命令：

```sh
docker compose run --rm --no-deps -v "$PWD/exchange:/exchange" control \
  enrollment token -db netpop -node pop-a -out /exchange/pop-a.token
docker compose run --rm --no-deps -v "$PWD/exchange:/exchange" -v "$PWD/issuer:/issuer:ro" control \
  enrollment sign -db netpop -node pop-a -token-file /exchange/pop-a.token \
  -csr /exchange/pop-a.csr -ca /issuer/ca.pem -ca-key /issuer/ca.key \
  -san pop-a.example -out /exchange/pop-a.pem
```

提前以权限 `0700` 创建 `exchange`，使用实际节点 ID 和证书 SAN，将签好的证书与 CA 公共证书交回 Agent。签发时只读挂载的 CA 私钥未提供给 web、control 的常驻实例。如果在其他签发系统管理 CA，可在 Web「节点身份」手动绑定已核对的 Agent 叶证书指纹。Web 签发的一次性注册令牌使用另行部署的 `enrollment serve` 监听。

在 Web「管理连接」保存目标节点的方向：

- **Agent 主动连接**。Agent 配置 `-peer https://center.example:9445`、自己的节点证书与私钥、验证 Center 的 CA 和 `-peer-pin`。Agent 需要能访问映射到 control 的宿主端口。
- **Center 主动连接**。Agent 以同一节点身份启动 mTLS 监听，在 Web 中填入 control 容器可访问且与 Agent 证书 SAN 匹配的 HTTPS 地址，例如 `https://pop-a.example:9445`。容器中的 `localhost` 指容器自己。Center 在 NAT 后时可使用此方向。

回到节点概览核对心跳、配置修订和暂存回执。停止服务使用 `docker compose down`，再次 `docker compose up -d` 会复用 MySQL 命名卷与凭据。

## 备份和恢复

在部署目录导出逻辑备份。备份包含管理员凭据摘要、节点身份记录和审计。将 SQL、TLS 材料和数据库密码文件按各自的访问权限保管。

```sh
umask 077
mkdir -p backups
backup="backups/netpop-$(date -u +%Y%m%dT%H%M%SZ).sql"
docker compose exec -T mysql sh -ec 'export MYSQL_PWD="$(cat /run/secrets/mysql_app_password)"; exec mysqldump -unetpop --single-transaction --no-tablespaces --set-gtid-purged=OFF --hex-blob netpop' > "$backup.tmp" && mv "$backup.tmp" "$backup"
```

恢复到**新的 Compose 项目和空卷**。将备份复制到恢复目录，配置该项目的 secrets、证书和独立端口，设置新的 `COMPOSE_PROJECT_NAME`（例如 `netpop-restore`）。确认项目名后先启动 MySQL，导入成功再启动应用。由备份恢复的管理账号继续使用原密码。

```sh
docker compose config --quiet
docker compose up -d --wait mysql
docker compose exec -T mysql sh -ec 'export MYSQL_PWD="$(cat /run/secrets/mysql_app_password)"; exec mysql --binary-mode -unetpop netpop' < backups/netpop-YYYYMMDDTHHMMSSZ.sql
docker compose up -d
docker compose ps
```
