# NetPoP 1.0.0-rc.2 部署指南

候选版用于全新安装验证。Center 和 Agent 使用同一版本，不迁移旧 Center 数据库。真实公网接入、FortiGate 单入口与多入口回程、故障关闭和重启恢复仍待现场验收。

## 快速开始

准备 Linux amd64 或 arm64、Docker 和 Compose v2。在全新目录中使用[本版附件](https://github.com/OLOrz996/netpop/releases/tag/v1.0.0-rc.2)里的 **`compose.quick.yaml`**，核对 `SHA256SUMS` 后将它另存为 **`compose.yaml`**。发行附件中的另一个 `compose.yaml` 供[可选安装脚本](#可选安装脚本)使用。两条路径选择其一。

默认仅在宿主回环地址监听。需要从其他机器访问 Web 或让 VPS 在线注册时，**首次启动前**先填[地址与端口](#地址与端口)。若有同名 Compose 项目，先指定独立的 `COMPOSE_PROJECT_NAME` 并检查端口，禁止复用旧卷。

```sh
docker compose up -d
docker compose logs web
```

1. 在可信的主机终端查看 Web 日志中的管理地址、Web 站点证书 SHA-256 指纹和一次性初始化凭据。首次启动会拉取 `olorz/netpop-center:1.0.0-rc.2` 与 MySQL 8.4。若日志尚未出现，用 `docker compose ps -a` 检查进度。等待 init 正常退出、MySQL 健康，web、control、enrollment 三个服务运行后再查看日志。
2. 打开日志中的管理地址，默认是 [https://localhost:8443](https://localhost:8443)。若浏览器提示本地签发的证书不受信任，先查看该站点的证书详情，把**站点证书**的 SHA-256 指纹与可信主机日志逐字节核对。地址、有效期和指纹均正确，且浏览器允许继续时，才可访问。指纹不符时立即停止。浏览器不允许继续时，参阅[可选的浏览器信任设置](#可选的浏览器信任设置)。
3. 在 **5 分钟内**输入最新凭据，为固定账号 `admin` 设置 12 至 72 个 UTF-8 字节的密码。成功后凭据立即失效。只要数据库中已设置管理员密码，Web 重启时就不会生成或打印新凭据。

若尚未设置密码，每次启动 Web 都会生成新的 5 分钟凭据，旧凭据随原进程退出而失效。凭据过期或丢失时执行下列命令，只用最后一次启动的新凭据。

```sh
docker compose restart web
docker compose logs web
```

**保护 Web 日志。** 任何能读到有效凭据的人都可能在您设密前接管管理端。请限制宿主机、Docker 和日志副本的访问权限，及时设密，避免转发日志或录屏。凭据校验仅保留在 Web 进程内存中，没有单独的凭据文件。两种 Compose 路径都限制了 Web 本地日志大小，旧日志仍可能保留失效凭据的原文。

默认回环模式下，如果浏览器和服务器不在同一台机器，可以从浏览器所在电脑执行 `ssh -N -L 8443:127.0.0.1:8443 用户名@服务器地址` 并保持连接，再通过 localhost 访问。SSH 转发 Web 端口不会开放 Agent 注册服务。

## 地址与端口

需要自定义时，在快速部署的 `compose.yaml` 同目录放置 `.env`。只填写要改变的项。示例域名和 IPv4 需换成实际值。监听地址必须属于主机，域名需能从访问端解析。

```dotenv
NETPOP_WEB_HOST=admin.example.net
NETPOP_WEB_BIND=192.0.2.10
NETPOP_WEB_PORT=8443
NETPOP_CONTROL_HOST=center.example.net
NETPOP_CONTROL_BIND=192.0.2.10
NETPOP_CONTROL_PORT=9445
NETPOP_ENROLLMENT_PORT=9444
```

| 服务 | 默认地址 | 用途 |
|---|---|---|
| Web | `https://localhost:8443` | 仅向管理网开放，浏览器必须信任 Web 证书 |
| 注册 | `https://localhost:9444` | 一次性在线注册，须允许目标 PoP 访问 |
| 控制 | `https://localhost:9445` | 接受 Agent 建立的 mTLS 管理连接 |

Web 和控制主机名默认 `localhost`，两个监听 IPv4 默认 `127.0.0.1`。注册和控制共用主机名及监听 IP。只使用离线配对且由 Center 主动拨号时，两者均可保留回环地址。远程访问只放行必要的管理来源。不要向公网开放 MySQL。

快速路径按这些变量生成访问地址。若经过端口转换，按需额外指定外部 `NETPOP_WEB_ORIGIN`、`NETPOP_CONTROL_ORIGIN` 和 `NETPOP_ENROLLMENT_ORIGIN`。值应为完整的 HTTPS 源，不能带路径或末尾斜杠。证书 SAN 与外部主机名须一致。仅改端口后执行 `docker compose up -d`。改变域名时还要重签证书。

## 可选的浏览器信任设置

浏览器禁止对本地签发证书继续访问，或希望避免反复提示时，可以在**专用浏览器配置**中信任独立的 Web CA。快速部署可在可信主机执行下方命令，仅导出公开证书。

```sh
docker compose run --rm -T init -show-ca > web-ca.pem
```

通过可信通道传送 `web-ca.pem`。核对证书查看器中的 **Web CA** SHA-256 指纹与导出命令在可信终端显示的 CA 指纹一致后再导入。CA 指纹只用于验证导出的 CA，浏览器访问站点时应核对站点证书指纹。请勿导出签发私钥或将控制 CA 用作浏览器信任根。也可使用下文的可选安装脚本配置浏览器已信任的 Web 证书。

## 证书维护

快速路径的 Web 证书有效期 90 天，Web CA 有效期 10 年。请在到期前安排维护。控制端与节点证书最长 365 天，托管通道在剩余 120 天内尝试续签。离线到证书过期的 Agent 需重新配对。Web HTTPS、控制 CA 和 Web CA 均需单独维护。

快速路径可使用现有 CA 和密钥重签两张叶证书。先备份持久卷，在维护窗口停止服务。如需变更域名，先同步更新 `.env`，再将下面两个名称替换为实际控制和 Web 主机名。默认配置两项均填 `localhost`。

```sh
docker compose stop web control enrollment
docker compose run --rm init -renew -san center.example.net -web-host admin.example.net
docker compose up -d
```

重签后从最新的 Web 日志重新核对站点证书指纹和连接。若要使用外部 Web 证书，建议首次部署直接选择下文的安装脚本路径。

## 在线接入 PoP

1. 在 Center 添加节点，选择管理方向和安装范围。使用在线注册时，即使后续由 Center 主动拨号，VPS 初次接入仍需能访问注册端口。若不满足此条件，请用[离线配对](#离线配对)。
2. 在 Debian 12 或 13 的 amd64 或 arm64 主机上准备 systemd、Bash、curl、OpenSSL 3、coreutils 和系统 CA。复制页面生成的安装命令，在目标主机的 root 交互终端执行。命令使用同版 `install-agent.sh`，先核对脚本摘要，再下载并验证签名清单与 Agent。
3. 按提示单独粘贴一次性配对凭据。Agent 私钥始终留在本机。确认 IP、网络资源、来源、目标和端口，核对本机变更计划后再安装。保留 SSH 与控制台恢复通道。
4. 在节点概览核对心跳、期望配置和暂存回执。按需只管理节点、建立独立隧道或部署服务。按节点指引手动配置 FortiGate，安全传递 PSK。先用受限来源验证真实客户端 IP、RPF、策略拒绝与放行、原入口回程。证据不足时保持关闭。

控制证书独立于 Web 证书。升级时 Center 下发版本任务，Agent 直接从官方 GitHub Releases 下载并独立验签。检查候选版时选择预发布渠道。升级会重启 Agent，业务可能短暂中断。

## 持久化与故障处理

- 快速路径默认项目名 `netpop-quick`。数据库保存在 `mysql_data`，凭据保存在 `mysql_secrets` 和 `app_secret`，控制与 Web 身份保存在 `control_issuer`、`control_live`、`web_issuer`、`web_tls`。这些都是带 Compose 项目前缀的持久卷。Web 不挂载签发私钥。
- **不要执行 `docker compose down -v`、清理这些卷或更换项目名后直接重建。** 普通 `docker compose down` 保留卷。停止 Center 不会撤销 Agent 已有发布，需先单独停用入口并核验实际关闭。
- 完整备份应同时保留 Compose 文件、`.env` 和这 7 个卷。先按下方指南创建加密数据库备份，再在维护窗口停止服务，使用 `docker volume ls --filter label=com.docker.compose.project=netpop-quick` 核对清单。用宿主备份工具为停止写入的卷创建一致性快照，保留文件权限和 UID/GID，将副本加密异地保管，完成后在原目录启动。恢复时在隔离项目中还原同一时点的整组卷，再核对撤销记录与实际节点状态。不要将旧签发密钥或未核实的数据库直接接回生产网络。
- 遇到初始化或启动错误，用 `docker compose ps -a` 核对失败服务，再在可信终端查看对应服务的日志。分享诊断信息前请删除一次性凭据和其他敏感内容。修正端口冲突后再运行 `docker compose up -d`。缺失或损坏的凭据须从可信备份恢复，不要清空其他卷。

## 可选安装脚本

需要交互填写地址、使用已有 Web 证书或将凭据保存在宿主文件时，使用单独的私有目录，下载并通过可信渠道核对同版 `install.sh`。这条路径需要 Linux、Docker Compose v2、Bash、curl、OpenSSL、flock 和 coreutils。

```sh
bash install.sh
```

发行脚本自动取得 `SHA256SUMS`、`compose.yaml`、`backup.sh`、`pair.sh` 和 `DEPLOY.md`，核对文件后提示 Web 和控制地址、端口、证书。确认后启动独立的 `netpop-center` 项目，检查数据库、Web 首次设置接口、注册和控制证书。默认只在本机监听。脚本显示管理地址和 Web 站点证书指纹。在可信主机执行 `docker compose logs web`，按照[快速开始](#快速开始)核对站点证书指纹，用最新的 5 分钟凭据设置管理员密码。

- 留空证书路径会生成 90 天 Web 证书，签发 CA 有效期 365 天。需要重新查看站点指纹时运行 `openssl x509 -in tls/web/cert.pem -noout -sha256 -fingerprint`。若要信任本地 CA，按上文方法导入 `issuer/ca.pem`，其指纹另用 `openssl x509 -in issuer/ca.pem -noout -sha256 -fingerprint` 核对。使用现有证书时提供匹配的 PEM 证书链和未加密私钥，浏览器须已信任相应 CA。替换时先核对 SAN 和密钥，备份并替换 `tls/web/cert.pem` 和 `tls/web/key.pem`，仅允许运行账号读取私钥，再运行 `docker compose restart web`。
- 初始化脚本会拒绝覆盖已有凭据或复用已有项目。启动失败后保留文件，按需同步修改 `.env` 中对应的 PORT 和 ORIGIN，再运行 `docker compose up -d --wait`。不要反复重新初始化或删除已有卷。
- 若只想初始化文件，先备齐上述附件、同版安装脚本和校验清单，预先拉取同版 Center 镜像。运行 `bash install.sh -init-only -san center.example.net`。此模式只在本机准备文件，不下载、不启动服务。手动启动前请检查地址及监听范围。单独使用 `-san` 仍进入启动流程。

## 离线配对

注册入口不可达时，配对材料改由可信通道传递。脚本路径已包含 `pair.sh`，快速路径另行下载并核对同版 `pair.sh`，放入安装目录，运行 `mkdir -m 0700 exchange`。快速路径的控制容器以 UID 1000 运行，离线签发请使用宿主 UID 1000 或 root。该步骤需要 Bash 和 OpenSSL。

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

## 备份和恢复

备份助手在宿主运行，依赖 Bash、flock、OpenSSL、gzip、Docker Compose 和 age。它只导出 MySQL 中的 NetPoP 数据。快速路径请下载并核对同版 `backup.sh`，放在 `compose.yaml` 所在目录，按[持久化说明](#持久化与故障处理)另存卷和配置。脚本路径请将 `secrets/`、`issuer/`、`tls/`、`.env` 另行加密保管。两种模式均需单独保护 Agent 本机数据。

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
