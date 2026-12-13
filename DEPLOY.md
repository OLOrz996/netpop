# NetPoP 1.0.0-rc.3 部署指南

候选版用于全新安装验证。Center 和 Agent 使用同一版本，不迁移旧 Center 数据库。真实公网接入、FortiGate 单入口与多入口回程、故障关闭和重启恢复仍待现场验收。

## 快速开始

准备 Linux amd64 或 arm64、Docker 和 Compose v2。在全新目录中使用[本版附件](https://github.com/OLOrz996/netpop/releases/tag/v1.0.0-rc.3)里的 **`compose.quick.yaml`**，核对 `SHA256SUMS` 后将它另存为 **`compose.yaml`**。发行附件中的另一个 `compose.yaml` 供[可选安装脚本](#可选安装脚本)使用。两条路径选择其一。

两种方式首次启动都只创建 `center` 和 `mysql`。快速部署由 Center 自动准备凭据与证书，MySQL 等待凭据就绪后启动，Center 等待数据库可用后开放管理服务。Center 同时提供 Web、注册与控制连接，重启它会短暂中断三项服务。MySQL 不对外发布端口。默认仅在宿主回环地址监听。需要从其他机器访问 Web 或让 VPS 在线注册时，**首次启动前**先填[地址与端口](#地址与端口)。若有同名 Compose 项目，先指定独立的 `COMPOSE_PROJECT_NAME` 并检查端口，使用独立数据目录。默认数据保存至部署目录下的 `./data`。需要其他位置时，在首次启动前配置[数据目录](#数据目录)。

**RC.2 使用 Docker 命名卷。** 已有安装请沿用原模板、项目名和存储配置。新模板不自动迁移，也不要在已有部署上直接切换数据路径，否则可能启动空数据库并生成另一套身份。

```sh
docker compose up -d
docker compose logs center
```

1. 在可信的主机终端查看 Center 日志中的管理地址、Web 站点证书 SHA-256 指纹和一次性初始化凭据。首次启动会拉取 `olorz/netpop-center:1.0.0-rc.3` 与 MySQL 8.4。若日志尚未出现，用 `docker compose ps -a` 检查进度。确认只有 `center` 和 `mysql`，MySQL 健康、Center 正在运行后再查看日志。
2. 打开日志中的管理地址，默认是 [https://localhost:8443](https://localhost:8443)。若浏览器提示本地签发的证书不受信任，先查看该站点的证书详情，把**站点证书**的 SHA-256 指纹与可信主机日志逐字节核对。地址、有效期和指纹均正确，且浏览器允许继续时，才可访问。指纹不符时立即停止。浏览器不允许继续时，参阅[可选的浏览器信任设置](#可选的浏览器信任设置)。
3. 在 **5 分钟内**输入最新凭据，为固定账号 `admin` 设置 12 至 72 个 UTF-8 字节的密码。成功后凭据立即失效。只要数据库中已设置管理员密码，Web 重启时就不会生成或打印新凭据。

若尚未设置密码，每次启动 Center 都会生成新的 5 分钟凭据，旧凭据随原进程退出而失效。凭据过期或丢失时执行下列命令，只用最后一次启动的新凭据。

```sh
docker compose restart center
docker compose logs center
```

**保护 Center 日志。** 任何能读到有效凭据的人都可能在您设密前接管管理端。请限制宿主机、Docker 和日志副本的访问权限，及时设密，避免转发日志或录屏。凭据校验仅保留在 Web 进程内存中，没有单独的凭据文件。两种 Compose 路径都限制了 Center 本地日志大小，旧日志仍可能保留失效凭据的原文。

默认回环模式下，如果浏览器和服务器不在同一台机器，可以从浏览器所在电脑执行 `ssh -N -L 8443:127.0.0.1:8443 用户名@服务器地址` 并保持连接，再通过 localhost 访问。SSH 转发 Web 端口不会开放 Agent 注册服务。

## 数据目录

两种安装方式均使用宿主目录挂载。将 `compose.yaml`、`.env` 和辅助脚本留在部署目录，所有 Center 命令从这里运行。首次安装为每个项目使用独立的空目录。

| 安装方式 | 自定义示例 |
| --- | --- |
| 单文件 Compose | 首次启动前在部署目录的 `.env` 中写入 `NETPOP_DATA_DIR=/srv/netpop-data` |
| 交互脚本 | 改用 `NETPOP_DATA_DIR=/srv/netpop-data bash install.sh`，脚本自动写入 `.env` |

路径可用 `./` 开头的相对路径或绝对路径，仅使用英文字母、数字、下划线、点、短横线和斜杠，除相对路径开头的 `./` 外，路径段不得为 `.` 或 `..`。不要使用符号链接或尾随斜杠。下文按默认值 `./data` 举例，自定义时请把手工命令中的 `./data` 替换为实际路径。配对与备份助手用 `docker compose config --environment` 读取配置，请确保 Compose 支持该选项，避免环境变量覆盖 `.env`。

快速路径默认由 root 管理数据目录。若计划由 UID 1000 的 Docker 用户配对和备份，可在首次启动前由该用户执行 `mkdir -m 0700 ./data`。脚本路径允许目标目录不存在，或是当前用户所有且权限为 0700 的空目录。数据目录应保持 0700，保留隐藏标记 `.netpop-center`。不要递归修改权限和属主，各服务需要各自的权限。

| 子目录 | 内容 |
| --- | --- |
| `mysql/` | MySQL 数据文件 |
| `startup/` | 快速部署专用的启动协调文件，无密码，无需手动修改 |
| `secrets/`、`issuer/`、`tls/` | 数据库凭据、签发材料、运行证书和密钥 |
| `exchange/` | 离线配对请求及公开证书 |
| `backups/`、`backup-status/`、`backup-timer/` | 加密备份、最近成功记录和可选的定时器文件 |

### 运行权限

快速路径启动时，Center 以 root 初始化或校验数据目录，完成后放弃初始化所需的额外权限。请保留模板中 `/private/bootstrap` 和 `/startup` 的挂载，勿将数据根目录或 `startup/` 开放给其他用户。脚本路径由宿主预先准备文件。

`center` 容器由 `netpop-center supervise` 管理 Web、控制和注册进程。控制和注册使用同一账号，快速路径为 1000:1000，脚本路径以 `.env` 中的 `NETPOP_UID` 和 `NETPOP_GID` 为准（普通用户沿用安装账号，root 安装时用 1000:1000）。Web 与它们同组，使用 UID 1001，控制 UID 为 1001 时改用 1002。请在专用主机使用可信账号与组。控制 CA 私钥仅允许控制与注册进程读取，切勿增加组或其他用户的读取权限。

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
docker compose run --rm --no-deps -T center init -show-ca > web-ca.pem
```

这里的 `init` 是 Center 的维护子命令。`docker compose run --rm` 执行完即清理临时容器。通过可信通道传送 `web-ca.pem`。核对证书查看器中的 **Web CA** SHA-256 指纹与导出命令在可信终端显示的 CA 指纹一致后再导入。CA 指纹只用于验证导出的 CA，浏览器访问站点时应核对站点证书指纹。请勿导出签发私钥或将控制 CA 用作浏览器信任根。也可使用下文的可选安装脚本配置浏览器已信任的 Web 证书。

## 证书维护

快速路径的 Web 证书有效期 90 天，Web CA 有效期 10 年。请在到期前安排维护。控制端与节点证书最长 365 天，托管通道在剩余 120 天内尝试续签。离线到证书过期的 Agent 需重新配对。Web HTTPS、控制 CA 和 Web CA 均需单独维护。

快速路径可使用现有 CA 和密钥重签两张叶证书。先备份整个数据目录和部署配置，在维护窗口停止两个服务，保留项目名和数据目录。如需变更域名，先同步更新 `.env`，再将下面两个名称替换为实际控制和 Web 主机名。默认配置两项均填 `localhost`。

```sh
docker compose down
docker compose run --rm --no-deps center init -renew -san center.example.net -web-host admin.example.net
docker compose up -d
docker compose logs center
```

重签后从最新的 Center 日志重新核对站点证书指纹并确认节点重连。原控制公钥不变，Agent 的 `spki:` 指纹保持不变。若要使用外部 Web 证书，建议首次部署直接选择下文的安装脚本路径。

## 在线接入 PoP

1. 在 Center 添加节点，选择管理方向和安装范围。使用在线注册时，即使后续由 Center 主动拨号，VPS 初次接入仍需能访问注册端口。若不满足此条件，请用[离线配对](#离线配对)。
2. 在 Debian 12 或 13 的 amd64 或 arm64 主机上准备 systemd、Bash、curl、OpenSSL 3、coreutils 和系统 CA。复制页面生成的安装命令，在目标主机的 root 交互终端执行。命令使用同版 `install-agent.sh`，先核对脚本摘要，再下载并验证签名清单与 Agent。
3. 按提示单独粘贴一次性配对凭据。Agent 私钥始终留在本机。确认 IP、网络资源、来源、目标和端口，核对本机变更计划后再安装。保留 SSH 与控制台恢复通道。
4. 在节点概览核对心跳、期望配置和暂存回执。按需只管理节点、建立独立隧道或部署服务。按节点指引手动配置 FortiGate，安全传递 PSK。先用受限来源验证真实客户端 IP、RPF、策略拒绝与放行、原入口回程。证据不足时保持关闭。

控制证书独立于 Web 证书。升级时 Center 下发版本任务，Agent 直接从官方 GitHub Releases 下载并独立验签。检查候选版时选择预发布渠道。升级会重启 Agent，业务可能短暂中断。

## 持久化与故障处理

- 快速路径默认项目名 `netpop-quick`。停止或删除容器后，宿主机数据仍在原目录。停止 Center 不会撤销 Agent 已有发布，需先单独停用入口并核验实际关闭。
- 完整备份应同时保留 `compose.yaml`、`.env`（若有）和整个数据目录。先按下方指南创建加密数据库备份，再在维护窗口执行 `docker compose stop`，停止定时备份和配对操作。为停止写入的目录创建一致性快照，保留权限和 UID/GID，加密异地保管。确认完成后在原部署目录运行 `docker compose up -d`。
- 恢复时使用隔离环境和独立数据目录，还原同一时点的配置和全部文件。先确认绝对路径不会指向原实例。核对撤销记录与实际节点状态，避免两个实例同时接管节点。
- 遇到启动错误，用 `docker compose ps -a` 核对失败服务，在可信终端查看对应日志。分享诊断信息前请删除一次性凭据和敏感内容。缺失或损坏的凭据须从可信备份恢复，不要清空数据目录。
- 快速路径的 MySQL 若出现 `Center startup timed out`，先查看 `docker compose logs center` 中最早的启动错误，核对项目、数据目录及权限。保留 `startup/` 为 root:root、0700。请勿手动创建就绪文件。修正后用 `docker compose up -d` 启动整套服务。

## 可选安装脚本

需要交互填写地址或使用已有 Web 证书时，使用单独的私有目录，下载并通过可信渠道核对同版 `install.sh`。这条路径需要 Linux、Docker Compose v2、Bash、curl、OpenSSL、flock 和 coreutils。

```sh
bash install.sh
```

发行脚本自动取得 `SHA256SUMS`、`compose.yaml`、`backup.sh`、`pair.sh` 和 `DEPLOY.md`，核对文件后提示 Web 和控制地址、端口、证书。确认后启动独立的 `netpop-center` 项目，检查数据库、Web 首次设置接口、注册和控制证书。默认只在本机监听。脚本显示管理地址和 Web 站点证书指纹。在可信主机执行 `docker compose logs center`，按照[快速开始](#快速开始)核对站点证书指纹，用最新的 5 分钟凭据设置管理员密码。

- 留空证书路径会生成 90 天 Web 证书，签发 CA 有效期 365 天。需要重新查看站点指纹时运行 `openssl x509 -in ./data/tls/web/cert.pem -noout -sha256 -fingerprint`。若要信任本地 CA，按上文方法导入 `./data/issuer/ca.pem`，其指纹另用 `openssl x509 -in ./data/issuer/ca.pem -noout -sha256 -fingerprint` 核对。使用现有证书时提供匹配的 PEM 证书链和未加密私钥，浏览器须已信任相应 CA。替换时先核对 SAN 和密钥，备份并替换 `./data/tls/web/cert.pem` 和 `./data/tls/web/key.pem`，保持 `./data/tls/web/` 权限 0750，证书和私钥权限 0640，属组均为 `.env` 中的 `NETPOP_GID`。然后运行 `docker compose restart center`，核对新指纹并等待节点重连。
- 初始化脚本会拒绝覆盖已有凭据或复用已有项目。启动失败后保留文件，按需同步修改 `.env` 中对应的 PORT 和 ORIGIN，再运行 `docker compose up -d --wait`。不要反复重新初始化或删除数据目录。
- 若只想初始化文件，先备齐上述附件、同版安装脚本和校验清单，预先拉取同版 Center 镜像。运行 `bash install.sh -init-only -san center.example.net`。此模式只在本机准备文件，不下载、不启动服务。手动启动前请检查地址及监听范围。单独使用 `-san` 仍进入启动流程。

## 离线配对

注册入口不可达时，配对材料改由可信通道传递。脚本路径已包含 `pair.sh`，快速路径另行下载并核对同版 `pair.sh`，放入部署目录。两种方式初始化时都会创建 `./data/exchange/`。快速路径请使用有权访问数据目录的 root 或 UID 1000。脚本路径使用安装时的 Docker 用户。该步骤需要 Bash 和 OpenSSL。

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

准备完成后运行 `./netpop-agent setup -node pop-a`。将生成的 `/etc/netpop/agent.csr` 通过可信渠道交给 Center 主机，在部署目录中存为 `./data/exchange/pop-a.csr`。Agent 私钥始终留在本机。

### 在 Center 签发配对材料

确认请求来自目标节点，将示例节点名和证书 SAN 替换为实际值。Center 拨号时必须使用与此 SAN 一致的地址。

```sh
bash pair.sh pop-a pop-a.example.net
```

在可信部署主机上读取运行中的控制证书，核对其公钥指纹与脚本输出的 `Agent peer_pin` 一致。不要用 Web 站点证书指纹代替。

```sh
docker compose cp center:/live/cert.pem ./data/exchange/center-control.pem
openssl x509 -in ./data/exchange/center-control.pem -pubkey -noout | openssl pkey -pubin -outform DER | \
  openssl dgst -sha256 -r | awk '{print "spki:" $1}'
```

通过可信渠道单独传递指纹。将 `./data/exchange/pop-a.pair` 整个目录安全传送到 PoP 的 `/root/pop-a.pair`。该目录仅含三份公开证书。不要传送 `./data/issuer/`、令牌或任何私钥。

### 在 PoP 确认本机计划

将 `PIN` 设为独立核对过的完整 `spki:` 指纹。选择一种连接方向，按需限制实际监听地址和管理来源。只做管理接入时省略 `-network`。

```sh
# Center 主动连接 PoP
./netpop-agent setup -node pop-a -pair-dir /root/pop-a.pair -peer-pin "${PIN:?请先设置控制指纹}" \
  -listen 0.0.0.0:9443 -network -install
```

或者让 Agent 主动连接可达的 Center。此时须先按上文配置 Center 控制端口的宿主机监听地址。

```sh
./netpop-agent setup -node pop-a -pair-dir /root/pop-a.pair -peer-pin "${PIN:?请先设置控制指纹}" \
  -peer https://center.example.net:9445 -network -install
```

核对本机接口和地址、网关身份、允许的来源、目标、端口与恢复范围，按提示确认主机变更。在 Center 节点设置的「管理连接」保存相同拨号方向。由 Center 主动连接时，填写 Center 容器可访问的地址，如 `https://pop-a.example.net:9443`。回到节点概览核对心跳、配置修订和暂存回执。

## 备份和恢复

备份助手在宿主运行，依赖 Bash、flock、OpenSSL、gzip、Docker Compose 和 age。它只导出 MySQL 中的 NetPoP 数据。快速路径请下载并核对同版 `backup.sh`，放在 `compose.yaml` 所在目录，按[持久化说明](#持久化与故障处理)备份完整数据目录与部署配置。两种方式都要单独保护 Agent 本机数据。

1. 在可信离线设备运行 `age-keygen -o netpop-backup.key`，将输出的公开接收地址提供给部署主机。妥善保管解密私钥。
2. 在部署目录执行下列命令。输出为新的加密备份路径，Web 仅能读取 `./data/backup-status/latest.json` 中的成功时间和文件大小。使用有权访问 Docker 并能写入数据目录的账号。
3. 将加密文件复制到隔离环境演练验证和还原。备份时间只证明创建完成，不代表已验证可恢复。

```sh
export NETPOP_BACKUP_RECIPIENT='age1替换为公开接收地址'
bash backup.sh create
```

使用原生 age 公开接收地址，生成每天本地时间 03:00 运行的用户定时器。示例只保留最近 7 份备份，使用前请确认异地复制和保留需求。安装路径仅使用英文字母、数字、下划线、点、斜杠和短横线。生成命令不会覆盖已有 `./data/backup-timer/` 或启用任务。

```sh
bash backup.sh schedule 03:00 7
cat ./data/backup-timer/netpop-backup.{service,timer}
```

核对工作目录、接收地址和保留份数后，使用有权访问 Docker 的同一用户启用定时器。确认用户服务在退出登录后仍可运行，必要时由管理员单独配置 linger。避免重复设置 cron。

```sh
timer_dir=$(realpath ./data/backup-timer) || exit 1
mkdir -p "$HOME/.config/systemd/user"
ln -s "$timer_dir/netpop-backup.service" "$HOME/.config/systemd/user/netpop-backup.service"
ln -s "$timer_dir/netpop-backup.timer" "$HOME/.config/systemd/user/netpop-backup.timer"
systemctl --user daemon-reload
systemctl --user enable --now netpop-backup.timer
systemctl --user list-timers netpop-backup.timer
```

停用执行 `systemctl --user disable --now netpop-backup.timer`。手动创建也可用 `NETPOP_BACKUP_KEEP=7 bash backup.sh create`。默认值 0 禁用清理，1–9999 表示保留份数。仅在新备份成功后按文件名时间清理 `./data/backups/` 中匹配脚本命名规则的旧备份，跳过符号链接。异地副本由管理员另行管理。

在隔离环境中用独立项目名、端口和空数据目录启动同版 Compose。快速路径须运行 `docker compose up -d` 同时启动两项服务，MySQL 需要 Center 完成启动协调。确认数据库健康后，将 `NETPOP_BACKUP_IDENTITY` 指向临时可读的解密密钥。使用可信备份并执行以下演练。

```sh
export NETPOP_BACKUP_IDENTITY=/secure/netpop-backup.key
bash backup.sh verify ./data/backups/FILE.sql.gz.age
bash backup.sh drill ./data/backups/FILE.sql.gz.age
```

`verify` 检查解密、压缩完整性、数据库标记与导出结束行。`drill` 会验证备份，导入新建的随机演练库，检查 schema 版本，退出时清理临时账户和本次演练库。若需保留数据库供人工检查，请改用 `bash backup.sh restore ./data/backups/FILE.sql.gz.age netpop_restore_check`。`restore` 仅能创建新的 `netpop_restore_*` 库，在限权临时账户下导入并显示 schema 版本，退出时删除临时账户。数据库保留供人工核对，失败时也可能留下不完整的新库。该操作不会切换运行库。灾难恢复前应在隔离项目中复核证书撤销、节点身份、期望修订和 Agent 实际状态，并确认原 Center 已停用，防止两个实例同时接管节点。
