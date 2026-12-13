# NetPoP 1.0.0-rc.1 部署指南

本候选版用于全新安装和验证。Center 与 Agent 使用同一版本。请使用独立的 Compose 项目和空数据库，勿复用已有部署的卷或凭据。如宿主机已有其他 NetPoP 实例，运行任何 Compose 命令前请指定独立的 `COMPOSE_PROJECT_NAME`，并为所有服务使用独立端口。此版本不提供旧库迁移。真实公网、FortiGate 单入口及多入口回程、故障关闭与主机重启仍待现场验收。

Web 和 control 共用 MySQL 8.4 LTS 的 `netpop` 数据库。Web 在 8443 提供 HTTPS 管理页面，control 在 9445 接收 Agent mTLS 连接，也可主动拨号。MySQL 只接入项目内部网络，数据存放在命名卷 `mysql_data`。Web 和 control 使用数据库应用账号 `netpop`，默认只向宿主回环地址发布端口。

## 准备目录和数据库凭据

在 Linux amd64 或 arm64 上准备 Docker、Compose v2、Bash 和 OpenSSL。新建私有部署目录，进入后从[本版附件](https://github.com/OLOrz996/netpop/releases/tag/v1.0.0-rc.1)下载 `compose.yaml`、`install.sh`、`pair.sh`、`backup.sh`、`DEPLOY.md` 和 `SHA256SUMS`。通过可信渠道核对校验清单，再检查文件并准备 Center 镜像。

```sh
for file in compose.yaml install.sh pair.sh backup.sh DEPLOY.md; do
  awk -v name="$file" '$2 == name' SHA256SUMS | sha256sum -c - || exit 1
done
docker pull olorz/netpop-center:1.0.0-rc.1
```

首次安装推荐使用下面的脚本。将 `center.example.net` 替换为 Agent 访问控制端的 DNS 名或 IP。长期使用时同时传入 `-web-cert /path/to/cert.pem -web-key /path/to/key.pem`。缺省时生成仅供 localhost 试用 7 天的 Web 证书。

```sh
bash install.sh -san center.example.net
docker compose config --quiet
docker compose pull mysql
```

妥善保存输出的 `spki:` 控制公钥指纹。脚本只初始化文件。核对下文 [Web 证书](#web-证书)和访问设置，再转到[初始化和登录](#初始化和登录)。

### 手动准备目录（可选）

仅未使用安装脚本时执行本节和下文的手动证书生成步骤。

```sh
docker compose pull mysql
umask 077
mkdir -p secrets tls/web issuer tls/control-live backup-status exchange
test -e secrets/mysql_app_password || openssl rand -hex 32 >secrets/mysql_app_password
test -e secrets/mysql_root_password || openssl rand -hex 32 >secrets/mysql_root_password
test -e .env || printf 'NETPOP_UID=%s\nNETPOP_GID=%s\n' "$(id -u)" "$(id -g)" > .env
docker compose config --quiet
```

以上 UID/GID 适用于常规 Docker。使用用户映射时，使容器运行账号能读取应用密码文件及其 TLS 私钥。数据库的 root 密码只挂载给 MySQL。首次创建空卷时，MySQL 根据密码文件建立账号；后续启动要保留相应文件。需要固定补丁版本时，可在 `.env` 设置 `NETPOP_MYSQL_IMAGE=mysql:8.4.13`。

## Agent 升级

在节点详情中检查 GitHub 官方发布版本。查看候选版时启用预发布渠道，选择更高的兼容版本并确认。Web 只读取版本与签名清单，Agent 从官方仓库直接下载并独立验签。Web 容器只读挂载宿主 `/etc/ssl/certs` 的系统 CA 用于访问 GitHub。确保该目录包含可信根证书包。升级会重启 Agent，业务可能短暂中断。

## TLS 与访问地址

### 初始化控制身份

若已运行安装脚本，请跳过本节。手动安装时，以与容器 UID/GID 一致的用户在部署目录执行一次。将域名改为 Agent 连接 Center 使用的 DNS 名或 IP。只主动拨号时也要指定一个固定名称。

```sh
docker compose run --rm --no-deps -T -v "$PWD/issuer:/init" web trust init -dir /init/control -san center.example.net &&
  install -m 0600 issuer/control/cert.pem tls/control-live/cert.pem
```

保留输出的 `spki:` 和后续 64 位小写十六进制公钥摘要，整体作为 Agent 的 `peer_pin`。control 只读挂载 `issuer/control`，其中 `ca.pem` 和 `ca.key` 为 10 年控制 CA 及签名密钥，`key.pem` 为控制端私钥。常驻 Web 无权读取这些文件。控制证书和节点证书最长 365 天，在剩余 120 天进入续签窗口。仅 `tls/control-live/cert.pem` 用于运行和更新，重启时不要用初始证书覆盖。保护备份和签发目录。中心在本机持有签发密钥，需限制宿主访问。离线到证书过期的 Agent 需重新配对。

### Web 证书

将浏览器信任的证书链和私钥分别存放在 `tls/web/cert.pem` 和 `tls/web/key.pem`，私钥权限设为 `0600`。Web 证书单独续期。仅限全新的本机试用环境，可创建独立短期 Web CA 和证书。

```sh
umask 077
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 30 -subj '/CN=NetPoP Trial Web CA' \
  -addext 'basicConstraints=critical,CA:TRUE' -addext 'keyUsage=critical,keyCertSign' \
  -keyout issuer/ca.key -out issuer/ca.pem
openssl req -new -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -subj '/CN=localhost' \
  -keyout tls/web/key.pem -out issuer/web.csr
printf 'basicConstraints=CA:FALSE\nkeyUsage=digitalSignature\nsubjectAltName=DNS:localhost,IP:127.0.0.1\nextendedKeyUsage=serverAuth\n' > issuer/web.ext
openssl x509 -req -days 7 -in issuer/web.csr -CA issuer/ca.pem -CAkey issuer/ca.key \
  -CAcreateserial -extfile issuer/web.ext -out tls/web/cert.pem
```

试用时在专用浏览器配置中信任 `issuer/ca.pem`。正式环境用浏览器已信任的 Web 证书。需要从其他机器访问时，在 `.env` 配置实际监听 IP 和浏览器看到的 HTTPS origin，例如：

```dotenv
NETPOP_WEB_BIND=192.0.2.10
NETPOP_WEB_ORIGIN=https://center.example:8443
NETPOP_CONTROL_BIND=192.0.2.10
```

将示例地址替换为宿主已拥有的地址，证书 SAN 对应各自的访问名称。origin 仅含 HTTPS 协议、主机名和实际外部端口，不带路径与结尾斜杠。只需 Center 主动拨号时，control 的宿主绑定可保留默认值。

## 初始化和登录

证书就位后，在部署目录执行下方命令。Compose 等待数据库通过应用账号查询的健康检查，再启动 Web 和 control。

```sh
docker compose up -d --wait
docker compose ps
```

在宿主交互终端为固定 Web 账号 `admin` 设置密码。看到提示后输入 12 至 72 个 UTF-8 字节，终端关闭回显。一次性容器读取相同的数据库凭据。自动化时可加 `-T` 并由密码管理工具通过标准输入提供一行密码。

```sh
docker compose run --rm web admin-init -db netpop
```

现在可以使用账号密码登录 `https://localhost:8443` 或自定义的 HTTPS origin。需要不同端口时，在 `.env` 同时修改 `NETPOP_WEB_PORT` 和 `NETPOP_WEB_ORIGIN`；控制端口由 `NETPOP_CONTROL_PORT` 指定。

使用试用证书时可验证 Web 响应，并取得供 Agent `-peer-pin` 使用的控制公钥指纹。

```sh
curl --fail --cacert issuer/ca.pem https://localhost:8443/ -o /dev/null
printf 'spki:'; openssl x509 -in tls/control-live/cert.pem -pubkey -noout | openssl pkey -pubin -outform DER | openssl dgst -sha256 -r | cut -d' ' -f1
```

## 接入 Agent

以下使用离线配对，适合 Center 位于 NAT 后的情况。每台 PoP 使用独立的节点 ID、密钥和证书。

### 在 Debian VPS 上准备节点

以 root 身份在私有目录下载同版 `SHA256SUMS` 和对应架构的 Agent 二进制文件，先核实清单来源。以下示例使用 Debian 的架构名称 `amd64` 或 `arm64`。

```sh
umask 077
arch=$(dpkg --print-architecture)
file="netpop-agent-linux-$arch"
awk -v name="$file" '$2 == name' SHA256SUMS | sha256sum -c - || exit 1
install -m 0700 "$file" ./netpop-agent
./netpop-agent version
./netpop-agent init-plan
./netpop-agent dependencies-plan
```

按实际需要检查依赖、strongSwan、VICI、转发状态和防火墙冲突。缺少工具时，核对 `dependencies-plan` 后使用 `dependencies-install -approve-plan SHA256`。需要 charon-systemd 时，预览和安装均加入 `-with-charon-systemd`。需要启动 charon 或启用转发时，分别用 `charon-plan`、`forwarding-plan` 预览，核对后使用 `charon-start -approve-plan SHA256` 或 `forwarding-enable -approve-plan SHA256`。这些子命令均由 `./netpop-agent` 执行，将 SHA256 替换为对应本机计划的 `plan_sha256`。先保留 SSH 和控制台恢复通道，遇到其他网络管理器冲突时停止并核对归属。

准备完成后运行 `./netpop-agent setup -node pop-a`。将生成的 `/etc/netpop/agent.csr` 通过可信渠道交给 Center 主机，存为部署目录下的 `exchange/pop-a.csr`。Agent 私钥始终留在本机。

### 在 Center 签发配对材料

确认请求来自目标节点，将示例节点名和证书 SAN 替换为实际值。Center 拨号时必须使用与此 SAN 一致的地址。

```sh
bash pair.sh pop-a pop-a.example.net
```

核对输出的控制公钥指纹与初始化记录一致，将 `exchange/pop-a.pair` 整个目录安全传送到 PoP 的 `/root/pop-a.pair`。该目录仅含三份公开证书。不要传送 `issuer/`、令牌或任何私钥。

### 在 PoP 确认本机计划

将 `PIN` 设为独立核对过的完整 `spki:` 指纹。选择一种连接方向，按需限制实际监听地址和管理来源。只做管理接入时省略 `-network`。

```sh
# Center 主动连接 PoP
./netpop-agent setup -node pop-a -pair-dir /root/pop-a.pair -peer-pin "${PIN:?请先设置控制指纹}" \
  -listen 0.0.0.0:9443 -network -install
```

或者让 Agent 主动连接可达的 Center。此时须先按上文配置 control 的宿主机监听地址。

```sh
./netpop-agent setup -node pop-a -pair-dir /root/pop-a.pair -peer-pin "${PIN:?请先设置控制指纹}" \
  -peer https://center.example.net:9445 -network -install
```

核对本机接口和地址、网关身份、允许的来源、目标、端口与恢复范围，按提示确认主机变更。在 Center 节点设置的「管理连接」保存相同拨号方向。由 Center 主动连接时，填写 control 容器可访问的地址，如 `https://pop-a.example.net:9443`。回到节点概览核对心跳、配置修订和暂存回执。

### 配置隧道与服务

在 Center 选择站点和网关，按需配置独立隧道或分配服务。按节点指引手动设置 FortiGate，使用可信渠道配置对应 PSK，检查选择器、RPF、放行与拒绝策略。每台 PoP 保留独立身份和回程。

部署时先使用受限的测试来源。确认内网服务看到真实客户端地址，回包沿原隧道和原 PoP 返回，再核验探测记录并启用。仅凭心跳、隧道建立或转发租约无法确认实际服务可用。证据不足时保持关闭，不降级为入站源 NAT。

在部署目录运行 `docker compose down` 只会停止 Center 及其数据库，Agent 仍按本机授权维护已有业务。需要停用发布时，请先在 Center 停用入口并核对 Agent 已关闭转发。再次运行 `docker compose up -d` 会复用 MySQL 命名卷与凭据。

## 备份和恢复

备份助手在宿主运行，依赖 Bash、flock、OpenSSL、gzip、Docker Compose 和 age。它只导出 MySQL 中的 NetPoP 数据。请将 `secrets/`、`issuer/`、`tls/`、`.env` 和 Agent 本机数据另行加密保管。

1. 在可信离线设备运行 `age-keygen -o netpop-backup.key`，将输出的公开接收地址提供给部署主机。妥善保管解密私钥。
2. 在部署目录执行下列命令。输出为新的加密备份路径，Web 仅能读取 `backup-status/latest.json` 中的成功时间和文件大小。若使用定时任务，确保其运行 UID 可写入目录并与 Web 容器配置一致。
3. 将加密文件复制到隔离环境演练验证和还原。备份时间只证明创建完成，不代表已验证可恢复。

```sh
export NETPOP_BACKUP_RECIPIENT='age1替换为公开接收地址'
bash backup.sh create
```

使用原生 age 公开接收地址，生成每天本地时间 03:00 运行的用户定时器。示例只保留最近 7 份备份，使用前请确认异地复制和保留需求。安装路径仅使用英文字母、数字、下划线、点、斜杠和短横线。生成命令不会覆盖已有 `backup-timer/` 或启用任务。

```sh
bash backup.sh schedule 03:00 7
cat backup-timer/netpop-backup.{service,timer}
```

核对工作目录、接收地址和保留份数后，使用有权访问 Docker 的同一用户启用定时器。确认用户服务在退出登录后仍可运行，必要时由管理员单独配置 linger。避免重复设置 cron。

```sh
mkdir -p "$HOME/.config/systemd/user"
ln -s "$PWD/backup-timer/netpop-backup.service" "$HOME/.config/systemd/user/netpop-backup.service"
ln -s "$PWD/backup-timer/netpop-backup.timer" "$HOME/.config/systemd/user/netpop-backup.timer"
systemctl --user daemon-reload
systemctl --user enable --now netpop-backup.timer
systemctl --user list-timers netpop-backup.timer
```

停用执行 `systemctl --user disable --now netpop-backup.timer`。手动创建也可用 `NETPOP_BACKUP_KEEP=7 bash backup.sh create`。默认值 0 禁用清理，1–9999 表示保留份数。仅在新备份成功后按文件名时间清理 `backups/` 中匹配脚本命名规则的旧备份，跳过符号链接。异地副本由管理员另行管理。

在隔离环境中启动同版 Compose 的 MySQL，将 `NETPOP_BACKUP_IDENTITY` 指向临时可读的解密密钥。使用可信备份并执行以下演练。

```sh
export NETPOP_BACKUP_IDENTITY=/secure/netpop-backup.key
bash backup.sh verify backups/FILE.sql.gz.age
bash backup.sh drill backups/FILE.sql.gz.age
```

`verify` 检查解密、压缩完整性、数据库标记与导出结束行。`drill` 会验证备份，导入新建的随机演练库，检查 schema 版本，退出时清理临时账户和本次演练库。若需保留数据库供人工检查，请改用 `bash backup.sh restore backups/FILE.sql.gz.age netpop_restore_check`。`restore` 仅能创建新的 `netpop_restore_*` 库，在限权临时账户下导入并显示 schema 版本，退出时删除临时账户。数据库保留供人工核对，失败时也可能留下不完整的新库。该操作不会切换运行库。灾难恢复前应在隔离项目中复核证书撤销、节点身份、期望修订和 Agent 实际状态，并确认原 Center 已停用，防止两个实例同时接管节点。
