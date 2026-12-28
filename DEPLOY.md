# NetPoP 1.23.5 部署指南

[图文使用文档](https://olorz996.github.io/netpop/) · [站点与网关](https://olorz996.github.io/netpop/guide/gateway.html#site) · [故障排查](https://olorz996.github.io/netpop/operations/troubleshooting.html)

本指南适用于 [1.23.5 正式版](https://github.com/OLOrz996/netpop/releases/tag/v1.23.5) 全新安装和从 1.0.0 至 1.22.2 的正式版[原地升级](#更新版本)。候选版使用者请先备份，保留原项目名、配置、密钥和数据目录。新建独立部署目录并使用空数据库，不支持直接复用 RC.5 数据库或跨结构恢复旧备份。新旧实例不得同时接管同一节点。

[安装 Center](#安装-center) · [登录](#初始化和登录) · [接入 VPS](#接入-center) · [发布和验证](#发布和验证) · [仅安装 Agent](#安装-agent) · [网络](#地址与端口) · [.env 示例](#env-示例) · [Center 环境变量](#center-环境变量) · [证书](#证书管理) · [更新](#更新版本) · [备份](#备份和恢复) · [排查](#启动排查)

## 安装 Center

准备 Linux amd64 或 arm64 主机及 Docker Compose v2。只需要一个文件，启动 Center 和 MySQL 两个容器。**管理页面默认监听 0.0.0.0:8443，Agent 注册与控制监听 0.0.0.0:9445**。请提前通过防火墙限制访问。管理页可使用 WAF，同时防止绕过 WAF 直连。

1. 在源码仓库外新建私有空目录，下载 [compose.yaml](https://olorz996.github.io/netpop/versions/1.23.5/compose.yaml) 到该目录，确认镜像版本为 `1.23.5`。也可从同版项目首页「快速部署」展开并复制完整模板。
2. 修改顶部 `x-netpop` 下的两个密码。保留 `&mysql_root_password`、`&mysql_password` 及双引号，替换引号内的整段占位内容。建议用密码管理器分别生成两个不同的随机十六进制字符串，每个至少 32 位。请勿使用含 `$` 的密码，避免被 Compose 当作变量。
3. 本机访问可保留默认设置。远程访问或接入 Agent 时，修改第三项 `NETPOP_HOST`，保留 `&host`。默认直连填 `192.168.1.10:8443` 这样的地址。使用 HTTPS 443 的反向代理时只填域名。详见[地址与端口](#地址与端口)。
4. 在 `compose.yaml` 所在目录执行下面两条命令。无需另建 `.env` 或运行安装脚本。

```sh
docker compose up -d
docker compose logs -f center
```

看到管理地址、站点证书指纹和一次性初始化链接后按 Ctrl+C 退出日志查看，容器会继续运行。请勿分享日志、包含密码的模板或渲染后的完整配置。今后所有 Compose 命令都在此部署目录运行。

### 图形界面部署

Portainer 的独立 Docker 环境可尝试在 Stack 编辑器中粘贴首页模板。群晖 Container Manager 可尝试用「项目」导入该文件。部署后查看 `center` 容器日志。以上环境尚未实测，实际支持取决于 Compose 解析、挂载权限和网络配置。这里不涵盖 Docker Swarm。

- 若界面不接受相对宿主路径，或无法确认项目目录是否持久化，请在首次部署前将模板两处 `${NETPOP_DATA_DIR:-./data}` 整体换成同一个**宿主机绝对路径**，例如 `/volume1/docker/netpop/data`。保留后面的 `/mysql:/var/lib/mysql` 和 `/center:/data`，不要让两个容器共用同一个子目录。
- 路径必须位于实际运行容器的机器上。请确认目录可持久写入，宿主机的 `/etc/ssl/certs` 可挂载，编辑器支持 YAML 锚点和环境变量插值。若平台无法满足这些条件，请使用 Linux 主机上的 Docker Compose v2。
- 有权限查看 Stack、项目文件或 Docker 环境的人可能看到密码。请限制管理员权限，勿把填好密码的模板提交到仓库。

### 模板与校验

使用首页模板时可跳过本节。若选择直接下载，请在空目录中保存 [compose.yaml](https://olorz996.github.io/netpop/versions/1.23.5/compose.yaml) 和 [SHA256SUMS](https://github.com/OLOrz996/netpop/releases/download/v1.23.5/SHA256SUMS)。请使用同一版本的原始模板和校验清单，修改文件前执行以下命令。

```sh
awk '$2 == "compose.yaml" {hash=$1; n++} END {if(n!=1) exit 1; print hash "  compose.yaml"}' SHA256SUMS | sha256sum -c -
```

看到 `compose.yaml: OK` 后，从[安装 Center](#安装-center) 第 2 步继续。若校验失败请停止使用下载的文件。

[在线安装页](https://olorz996.github.io/netpop/guide/center.html#compose)的「手动配置」还可以选择 GitHub Raw 或多个加速源并调整顺序。复制页面生成的命令在空目录执行。命令用文档构建时固定的 SHA-256 校验主分支模板，通过后才将临时文件改名为 `compose.yaml`。主分支可能已更新，若摘要不符，请改用前面的固定版本下载链接并重新核验。选择加速源会向第三方公开下载路径和来源 IP。

### 自定义容器镜像

只在 Docker Hub 无法直连或已有可信镜像仓库时配置。在线生成器可直接填写完整镜像名和标签，保存的文件会固定这些镜像。手动部署时，保留原始 `compose.yaml`，在同目录新建 `compose.override.yaml`。

```yaml
services:
  center:
    image: "${NETPOP_CENTER_IMAGE:?required}"
```

将以下两行加入原有 `.env`，替换示例仓库域名和路径。MySQL 镜像按需设置，使用默认镜像时可省略第二行。

```dotenv
NETPOP_CENTER_IMAGE=registry.example.com/olorz/netpop-center:1.23.5
NETPOP_MYSQL_IMAGE=registry.example.com/library/mysql:8.4
```

`NETPOP_CENTER_IMAGE` 仅由覆盖文件读取，会取代原模板的整行镜像设置。升级时直接修改它的标签，更改 `NETPOP_VERSION` 不再生效。`NETPOP_MYSQL_IMAGE` 由原模板读取。使用 `docker compose config --images` 核实实际镜像，与可信上游核对摘要、架构及版本后再启动。手动传入 `-f` 时请同时指定两个文件，备份时也保留覆盖文件。下载加速源不代理容器镜像。

## 初始化和登录

1. 查看日志中最新一组由等号分隔的启动信息，打开「Web 一次性初始化链接」下一行的完整网址。`localhost` 代表服务器本机。从其他设备访问时，可按[地址与端口](#地址与端口)设置实际地址。浏览器自动读取并清除链接片段。
2. 直连时，若浏览器提示不信任签发者，请在证书详情中将站点证书 SHA-256 指纹与可信终端的最新日志逐字核对。经反向代理访问时，按[代理设置](#地址与端口)核对外层站点证书。名称、有效期或指纹异常时停止访问。
3. 在 5 分钟内为固定账号 `admin` 设置密码。首次使用会进入站点创建页。已有站点时请先核对当前站点。

若日志显示域名、当前设备只能访问内网 IP，在确认直连证书包含该 IP 后，可在自己的浏览器地址栏将网址开头换成实际地址，例如 `https://192.168.1.10:8443`。完整保留后面的 `/#setup=…`，不要把凭据提交到其他站点。重设链接也可这样使用，保留 `/#reset=…`。

链接丢失或过期时，执行 `docker compose restart center && docker compose logs -f center`，然后打开新链接。每次重启会使旧凭据失效并短暂中断管理连接。设置密码后不会再生成凭据，重启也不会重置密码。忘记管理员密码时，在私密终端执行 `docker compose exec center /netpop-center reset-password`，打开返回的 5 分钟重设链接。成功后旧会话失效。

## 选择站点和网关

首次登录后，在「站点」填写名称和 ID，点「创建站点」。切换站点时点「选用」。接下来依次在侧栏进入「节点」「隧道」「服务」。日常检查在「运维」完成，站点概览、网络诊断、任务和事件日志可分别查看。备份和管理员操作记录在「系统」中，适用于所有站点。

接入节点后，在「隧道 → 新增网关」设置 FortiGate 的公网 IPv4 和 IKE 身份。新建网关默认「固定内网网段（支持多个）」。填写 1 至 32 个互不重叠的私有 IPv4 网段和各自的出接口。新节点自动继承站点网关。首次保存网关时会补齐本站点等待配置的新节点。使用地址池时，新绑定可分配一对 /32 选择器，主机地址需另行配置。未设置固定发布网段时，业务选择器按启用的服务目标生成。双向网段互访需要额外配置。已有绑定或手工设置不会被静默覆盖。

升级后如有未分配节点，在「节点」按归属筛选未分配节点，先核对原有隧道、服务及部署，再选择归属站点。移站前请查看依赖和影响范围。系统不会为旧节点自动开启网络托管。

## 接入 Center

推荐直接使用 Center 的「安装并接入」命令，不必提前安装 Agent。若只需注册服务或希望在接入前关闭外部探测，请先[单独安装](#安装-agent)。

**[公网 IPv4 自动识别](https://olorz996.github.io/netpop/guide/agent.html#public-ipv4)**。Center 和常驻 Agent 均支持后，Agent 默认约每 5 分钟检查路由源地址、腾讯云 CVM 绑定地址和公网出口。出口查询通过 HTTPS 直连 [ipify](https://www.ipify.org/)（`api.ipify.org`，TCP 443），第三方可见出口 IP 和请求时间。请求不含节点 ID、凭据或业务内容。超时不影响心跳，采样满 10 分钟后不再用于预填。

如需限制探测，在接入或升级前用 root 在 VPS 的 `/etc/netpop/public-ipv4-mode` 中写一行 `local`（仅本机路由）或 `off`（关闭 Agent 探测）。文件不存在或写入 `auto` 时使用默认设置。升级和卸载会保留此文件。已接入的节点请在维护窗口执行 `systemctl restart netpop-agent.service`，可能短时中断转发。关闭后 Center 仍可看到管理连接来源。

目标 VPS 使用 Debian 12 或 13（amd64 或 arm64）。准备 systemd、Bash、curl、OpenSSL 3、coreutils、系统根证书和 GitHub 下载通道。首次执行命令将自动安装缺少的系统依赖，必要时启动 strongSwan。请先检查 UDP 500/4500 和已有 VPN 的冲突。已有 Agent 会复用本机程序。

先按[地址与端口](#地址与端口)让 VPS 能访问 Center 的 TCP 9445。无法直连可用[离线配对](#离线配对)。

1. 进入目标站点，在「节点」点「添加首个节点」或「添加节点」，填写名称和全局唯一的节点 ID，例如 `HK-01`。默认由 Agent 主动连接，无需新增 VPS 入站端口。
2. 点「生成接入命令」，保持页面打开。点「复制安装并接入命令」，在目标 VPS 的 root 交互终端中进入可信空目录执行。命令包含 `--connect`，不含凭据，执行前会校验脚本 SHA-256。
3. **等终端提示粘贴接入码**，再点「复制接入码」，粘贴后按回车。输入时不显示字符。1.2.0 及以上版本的新节点在隐藏提示中粘贴接入码并回车，即表示同意该 Center 持续托管本机网络，不再另行询问。复用旧版本 Agent 时仍沿用其原有授权流程。请仅使用可信 Center 生成的接入码。接入码含一次性凭据，默认 15 分钟有效。请勿在 Shell 提示符下粘贴或保存到文件中，用完清空剪贴板。过期或遗失时可在原节点重新生成。
4. 多网卡时按提示选择主机实际接收流量的 IPv4 地址。未通过检查时先按提示修复，再在原主机继续接入。回到 Center 核对心跳。网络托管不代表隧道已部署或转发可用。
5. 看到「管理连接已建立」后，如需接入更多 VPS，点「继续添加节点」。每台都使用自己的安装命令和一次性接入码。接入完成后在「隧道」保存网关，再逐台点「配置隧道 → FortiGate 指南」，按 [FortiOS 7.4.8 中文表单](https://olorz996.github.io/netpop/guide/fortigate.html#web)手动设置本节点的隧道。
6. 在指南底部点「部署与验证」，再点「部署并验证」。路径安装后核对设备，点「已配置 FortiGate，开始握手」。回到「全部隧道」验证下一台。全部通过后，从侧栏打开「服务」。

逐台核对预填地址。静态对端需确认 FortiGate 看到的 IKE 源地址固定、独享。发布与验收时请核对客户端访问的公网入口，它可能与出口不同。

若缺少[指南参数](https://olorz996.github.io/netpop/guide/fortigate.html#parameters)，可补充当前节点的固定 IKE 源公网 IPv4 或站点共享外网接口。只补这两项不会重建隧道。若缺少阶段 2 选择器，点「补充内网网段」，再逐台预览更新、保存并验证隧道。

**网络托管的范围**。授权后，Center 可以通过结构化配置调整网关、隧道、访问来源、目标和发布端口，部署和恢复不再逐次要求本机确认。请核对主机监听端口、转发设置和恢复计划。保留原有限定范围的节点，除非在本机明确授权替换，否则继续沿用原范围。

<details>
<summary>已有 Agent 的分步命令与手工配置</summary>

**已安装或希望手动配置？** 选择「已安装 Agent」。直接执行「复制不含凭据的命令」的内容，或将公开配置保存为 `/etc/netpop/connect.json`（root:root，0600），执行 `/usr/local/sbin/netpop-agent connect -personal`。这两种方式在 Agent 提示时使用「复制一次性凭据」，无需完整接入码。 旧版 Agent 选择对应的旧版命令，不带 `-personal`。

</details>

**中途断开怎么办？** 如果 Center 已显示配对成功但尚无心跳，先核对服务状态、9445 端口和系统时间。若上次未完成本机配置，可在原主机用原接入码重试。证书仍有效且使用 Agent 主动连接时，可在「节点」选择「继续接入」，在「接入排查」点「复制继续接入命令」，在同一台 VPS 上执行。若签发后连接中断、本机缺少 `agent.pem`，Agent 1.1.0 及以上版本可用「复制证书恢复命令」取回已签发的公有证书。命令会自动识别 1.1 系列并保留原授权。1.0.0 需在 Center 主机导出证书。须保留原私钥和 CA，不能用这条命令迁移节点或恢复已撤销的身份。如果出现与预期不符的节点或 Center 指纹，请取消并核实。确需换绑时参阅[重置说明](#agent-状态重置和卸载)。仅更新原连接参数时，先用 `netpop-agent reconfigure-plan -config FILE` 预览，再用 `netpop-agent reconfigure -config FILE` 应用。将 `FILE` 替换为新配置文件路径。

## 发布和验证

### 选择同一服务的公网入口

1. 在「服务」点「发布服务」。填写协议、内网 IPv4、内网端口和公网端口，建议先把来源限制为测试客户端的公网 IPv4。需要为已有服务增加入口时点「编辑与发布」。
2. 选择一台或多台 VPS。在「单独设置」里为不同入口指定端口和来源。例如，内网目标为 `10.0.0.8:443`，第一台用公网端口 `18443`，第二台用 `28443`。多条端口映射时，单台覆盖的公网端口只作用于第一条。
3. 核对影响范围。新版托管节点在固定范围内沿用已验证的隧道，未变且授权有效的映射继续工作，日常增删改服务无需登录 VPS。仅新增或修改的映射需重新验收。调整对端或协商范围时请先核对维护影响。「仅保存」保留期望配置，「保存并部署」会提交部署任务，每批最多 32 台。任务成功后仍需逐台验收。详见[发布内网服务](https://olorz996.github.io/netpop/guide/service.html#publish)。

### 逐台核对 FortiGate 并实测

1. 提交回执匹配时，服务页自动打开待处理入口。稍后可点「服务名称」继续验收。两个及以上启用入口可点「对照 FortiGate 配置」。按节点核对网关版本、隧道接口、IKE 身份、选择器和每条策略。对照只读取期望配置。切勿把各入口的来源和端口合并成更宽的放行规则。
2. 点「查看 FortiGate 配置指南」，按[本节点指南](https://olorz996.github.io/netpop/guide/fortigate.html#scope)核对入接口、允许来源、目标、内网出接口、来源检查（RPF）和回程。按 DNAT 后的内网端口放行，关闭源 NAT。点「已核对策略，验证原隧道」。Center 不会修改网关。
3. 支持直接发布的节点默认使用自主验证。点「准备发布规则」，等待节点回执，再点「前往启用发布」。核对本节点所有待启用的端口和来源限制，确认网关保留真实客户端 IP、回程经过原隧道后，勾选并点「确认并启用」。无法确认时先检查网关配置。转发授权有效后可继续下一台，公网复测可选。

Center 与 Agent 都支持直接发布时才显示此流程。1.20.0 节点的自主验证仍需限时探测和双向流量记录，更早节点使用严格验证。已有部分样本的计划继续原验证流程。

以下为严格验证步骤。

3. 握手和选择器通过后，备好外部客户端、VPS、内网目标的抓包工具及 FortiGate 会话记录。核对缺少的样本，点「开始限时探测」。收到开启回执后，从指定客户端真实访问该入口，记录请求和回包。结束探测并收到关闭回执后再填写记录。
4. 核对客户端、公网入口、VPS 网卡和内网目标四个实测端点。云映射下，公网入口可能与网卡地址不同。按顺序逐行确认六处观测的地址、时间和文件。内网目标须看到真实客户端 IP，回包必须走原隧道。未核实时保留关闭状态。
5. 补齐样本后点「前往启用发布」。逐项核对公网映射、网关访问策略、MTU、断隧道保护和管理通道。五项通过后再点「验证并启动」。确认当前转发授权有效后，分别从允许和禁止的来源复测。实测通过后点「记录复测通过」，再点「继续核对」进入同一服务的下一台，或返回服务列表。

已有 Agent 记录时，可在相应步骤导入路径报告 v2 或五项验收 JSON v1。每个 JSON 文件最多 128 KiB。浏览器会在本地校验并预览，仍需对照原始材料确认后提交。不要导入 PSK、凭据或网关配置。文件摘要不能证明实测内容真实，最终由 Agent 核验部署和时间范围。

调整入口时，点「服务 → 服务名称 → 管理入口」。「管理范围」默认显示全部入口，可选一台 VPS。手工规则在「服务 → 按公网入口」按节点管理。服务列表分开显示转发授权和入口检测结果。单个端口通过只代表该次检测。异常时，在「运维」查看「网络诊断」或「任务」。浏览器测试使用模拟接口和样例文件，真实公网、FortiGate 多隧道回程、故障关闭及恢复仍需实机验收。

## 安装 Agent

此节仅供希望先安装、稍后接入的用户。完成安装并接入时可跳过。

<details>
<summary>旧 Center 的脚本版本对应关系</summary>

> Center 1.2.0 至 1.5.0 使用 `install-v3.sh`，下载后保存为 `install.sh`。1.1.2、1.1.3 保留 `install-v2.sh`，1.1.1 保留 `install.sh`，1.0.0、1.1.0 保留 `install-agent.sh`。旧版 Center 请继续使用对应页面的安装指令。

</details>

在 Debian 12/13 amd64 或 arm64 的 VPS 上准备 systemd、Bash、curl、OpenSSL 3、coreutils、根证书和到 GitHub 的网络连接，保留 SSH 和控制台恢复通道。安装无需指定 Center、节点 ID、配对凭据或业务配置。

**已有 Center** 时直接跳到[接入 Center](#接入-center)。如果只想先安装，在 root 交互终端的可信空目录执行以下命令。下载会覆盖同名文件。

```sh
curl -qfsSL --http1.1 --proto '=https' --proto-redir '=https' --connect-timeout 5 --speed-limit 1 --speed-time 15 --max-time 45 --retry 2 --retry-all-errors https://raw.githubusercontent.com/OLOrz996/netpop/main/install-v5.sh -o install.sh && echo 'a39ce386a335ed0cabb63fd7d8a8f43399665e7880269315f4daa62f0bf725ad  install.sh' | sha256sum -c - && bash install.sh 1.23.5
```

命令从 GitHub 主分支下载 `install-v5.sh`，与 1.23.5 的 SHA-256 匹配后才运行。脚本会验证发行清单签名和程序摘要。依赖就绪后注册并启动 Agent 服务，等待接入。已有 Agent 时复用本机程序，不自动升级。仅安装不会启用网络转发。使用已校验的脚本时，可运行 `bash install.sh 1.23.5` 单独安装。追加 `--connect` 表示安装后接入，`--ghfast` 仅加速公开文件下载。如要允许网络故障时回退至官方来源，配合 `--ghfast` 追加 `--fallback`。省略版本号将读取公开仓库的 Compose 模板版本。

执行新版安装命令即允许安装器检查本机、在缺包时先刷新软件包索引、展示 APT 预演计划并自动补齐缺失的 `iproute2`、`nftables`、`conntrack`、`strongswan-swanctl`，必要时安装 `charon-systemd` 并启动 strongSwan。缺少 `ss` 时先装基础工具再检查 IKE 端口，已有可用 VICI 则复用现有服务。计划发生变化或遇到冲突时停止。

使用旧脚本交互安装 1.23.5、`netpop-agent install -prepare-only` 或 `setup -network -prepare-host` 时，缺包才会请求授权刷新 APT 索引。刷新成功后请核对并另行确认安装计划。预览与手动摘要授权不会刷新索引。

安装软件包或启动系统 `strongswan.service` 可能占用 UDP 500/4500，加载已有连接并影响路由。请先核对现有网关和配置，发现冲突时停止。旧版 APT 即使报告成功也可能只完成解包。若 `strongswan.service` 报 `status=66` 或缺少配置，先用 `dpkg --audit` 和 `dpkg-query -l libstrongswan charon-systemd strongswan-swanctl` 检查。若为 `iU`，请先处理待配置的软件包，确认达到 `ii` 后再核对 `/etc/strongswan.conf`。优先从可信备份恢复缺失文件。详见[依赖安装排查](https://olorz996.github.io/netpop/operations/troubleshooting.html#dependencies)。已安装 1.2.0 及以上版本的 Agent 时，可在 root 终端运行 `netpop-agent install -prepare-only` 单独检查和修复依赖，不会重新配对或重装 Agent。

### 可选的多源下载

在 Center 选择「自动加速」，按需启用和排序 `gh-proxy.org`、`ghfast.top`、`ghproxy.net`、`gh-proxy.com`。每次调整后重新复制命令。命令只尝试所选来源，允许回退时最后尝试 GitHub。脚本 SHA-256 校验通过后才执行，签名或摘要不符立即停止。第三方能看到公开下载路径和请求 IP，接入码及管理通信仍直接发往 Center。

## Agent 状态、重置和卸载

在目标 VPS 的 root 交互终端执行。先用 `netpop-agent version` 确认本机版本。以下状态、重置和清理卸载命令需要 Agent 1.5.0 或更高版本。安装脚本检测到已有 Agent 时不会升级，请先在 Center 升级旧节点，无需重置。确认时输入的 `reset` 和 `purge` 不会回显。

| 目的 | 命令 | 结果 |
| --- | --- | --- |
| 查看当前连接 | `netpop-agent status` | 只读显示版本、服务状态和接入情况。已配置时显示节点、Center 地址或监听地址、Center 公钥指纹和最近确认的心跳。详细诊断用 `netpop-agent doctor` |
| 重新接入 | `netpop-agent reset` | 输入 `reset` 确认，撤收本机受管网络，归档旧身份和数据，保留程序并重启服务，回到等待接入 |
| 卸载并保留身份 | `netpop-agent uninstall` | 沿用普通卸载流程，先撤收网络，再核对计划并输入 `uninstall`。保留节点数据库和凭据 |
| 卸载并清除数据 | `netpop-agent uninstall --purge` | 输入 `purge` 确认，撤收本机受管网络，永久删除计划列出的受管程序、服务及当前数据。无法撤销 |

**更换节点或 Center** 时，可在原主机执行新接入命令。节点 ID 或 Center 公钥指纹不同时，核对新旧连接与清理计划，确认无误再输入 `reset`，重置成功后自动继续本次接入。其他输入取消。重置前只能核对新凭据格式和 CA，新 Center 尚未验证凭据，签发失败不会自动恢复旧连接。检查新节点签发状态后再决定继续接入或恢复证书。仅地址或拨号方向变化时请使用 `reconfigure-plan` 和 `reconfigure`，保留原身份。

**重置或清除前** 安排维护窗口，保留救援控制台和独立备份，先停用发布并核实业务影响。操作会停服，可能中断连接。必须有可核验的安装清单，先完成未结束的升级、配置切换或普通卸载。撤收失败先处理原错误，不要自行删除数据库。中断后重新执行同一清理命令，按提示核对计划。

重置将原身份、证书、标准部署配置和数据库等受管文件归档到 `/etc/netpop/reset-<随机值>` 和 `/var/lib/netpop/reset-<同值>`。归档含私钥，限制为 root 访问。清理卸载不会删除历史归档、手工接入文件 `/etc/netpop/connect.json`、自定义路径中的非受管文件和系统依赖。再次运行无参数的 `connect` 前先核对或替换手工接入文件。本机操作不会撤销原 Center 中的身份，请另行在原 Center 核对并解除不再使用的配对。

## 下载与本机升级

Center 1.6.1 起支持多源下载。从 1.6.0 升级会保留原有的官方或单一 GHFast 设置，不会自动启用其他来源。

- **下载偏好**。Center 默认直连 GitHub。进入「系统 → 版本更新 → 全局下载偏好」，按需开启「自动加速」和「网络失败时回退 GitHub」，点「保存下载偏好」。版本检查、安装命令、单节点和批量升级使用同一默认值。单次改选不会修改全局设置。自动升级继承当前偏好，已提交任务及同一批次的重试保持原选项。升级任务可查看实际来源、已下载字节、速度、尝试次数及失败状态。
- **旧版本**。Agent 1.6.0 在所选来源包含 `ghfast.top` 时可用 GHFast，更旧的 Agent 仅支持 GitHub。若没有可用来源，请单独选官方直连、允许官方回退，或使用下述 v5 脚本在 VPS 升级。无需重新配对。
- **下载诊断**。进入「运维 → 网络诊断 → 下载来源诊断」，选择节点，分别点「测试 Center 连接」和「测试节点连接」。先测官方来源，确认愿意将公开下载路径和来源 IP 发给第三方后再选择一个加速来源并重新测试。逐次等待结果，查看时间、耗时和错误。默认测试 Raw 的 `release.pub` 并核对公钥。也可选择 Release 测试固定的 v1.5.0 `manifest.json`，只验证清单签名，不会降级。Center 官方直连时还可测试 GitHub API。每次只访问选定来源，不回退，不执行安装，结果不代表大文件下载速度或镜像仓库可用。节点诊断需要支持该能力的在线 Agent。
- **来源与校验**。加速源只用于公开文件，接入码、私钥和控制连接不交给下载服务。脚本下载失败可手动切换来源。允许回退仅适用于网络或服务不可用。程序签名、文件摘要或可信来源校验失败时停止，先核对版本和来源。

1.23.5 版 Agent 提供以下本机命令，使用 root 交互终端。先备份并保留救援控制台。VPS 上的独立命令默认直连官方来源，不会继承 Center 偏好。

1.23.5 的签名升级在确认新进程健康后同步升级助手。早期实验 tar 包可能带有权限为 0777 的目录条目，勿将旧包解压到主目录。遇到 SSH 权限告警，先[检查目录与授权文件](https://olorz996.github.io/netpop/operations/troubleshooting.html#legacy-archive)。

```sh
netpop-agent upgrade --check
netpop-agent upgrade --version 1.23.5 --check
netpop-agent upgrade --ghfast --fallback
```

默认选择最新稳定版。`--check` 仅检查受管安装、版本和发行清单，不执行替换。`--version` 指定目标版本，目标必须高于当前版本。第三行会请求升级，按提示输入 `upgrade` 确认，输入不回显。`--ghfast` 仅使用 GHFast。多源示例为 `netpop-agent upgrade --check --accelerate --sources ghproxy.net,ghfast.top --fallback`。

旧 Agent 尚无本机升级命令时，可在 Center 的「节点」页进入添加节点表单，展开「环境检查与单独安装」，点「复制原地升级命令」。无需生成新的接入码。也可在可信空目录下载并核对该版 `install-v5.sh` 摘要，保存为 `install.sh` 后执行 `bash install.sh 1.23.5 --upgrade`，可追加 `--accelerate --sources ghproxy.net,ghfast.top --fallback` 或 `--ghfast --fallback`。不与 `--connect` 同用。普通安装遇到已有程序仍会复用，不会自动更换。

本机升级仅支持可核验的受管安装、正在运行的服务和兼容的配置与数据库格式。目标须为 1.6.0 或更新版本。保留身份及配置，待接入或 Center 失联时也可执行。重启后检查进程稳定性和程序摘要，失败时尝试回滚。完成后另行检查服务、Center 心跳及真实业务转发。

## 地址与端口

`NETPOP_HOST` 用于生成链接和确定内置证书的主机名，不限制浏览器访问的域名。填写地址时省略协议和路径，**只填域名或 IP 表示 HTTPS 443**。请确保浏览器能访问该端口。

| 使用场景 | `NETPOP_HOST` | 生成的管理地址 | Web 端口映射 |
| --- | --- | --- | --- |
| 本机访问 | 保持默认 | `https://localhost:8443` | 保持默认 |
| 内网直连 | `10.8.0.1:8443` | `https://10.8.0.1:8443` | 保持默认 |
| 反向代理提供 HTTPS 443 | `netpop.example.com` | `https://netpop.example.com` | 保持默认，限制回源访问 |
| 宿主机直接提供 HTTPS 443 | `netpop.example.com` | `https://netpop.example.com` | `0.0.0.0:443:8443` |

**直接映射端口** 时，在 `NETPOP_HOST` 里写浏览器访问的主机和端口，不带协议或路径。比如 `panel.example.com:10443`，同时将 `center` 的第一条端口映射改为 `"0.0.0.0:10443:8443"`。容器内仍监听 8443。端口 443 对应的链接会省略端口号。IPv6 地址带端口时用方括号，例如 `[fd00::1]:10443`。默认映射仅发布 IPv4，使用 IPv6 前需另行配置可达的 IPv6 入口。

Agent 默认使用同一主机的 TCP 9445，例如 `https://panel.example.com:9445`。也可以让 [Agent 直连 IP](#agent-直连-ip)。保留映射 `"0.0.0.0:9445:9445"`。只允许本机访问某个端口时，将映射最左端的 `0.0.0.0` 改为 `127.0.0.1`。更改地址变量不会改变 Docker 端口映射。

**网页同时使用域名和内网 IP** 时，将 `NETPOP_HOST` 设为域名，在 `services.center.environment` 中与 `NETPOP_HOST` 同级增加一行 `NETPOP_WEB_IP: "192.168.1.10"`。它只为内置 Web 证书添加一个 IP，不生成额外链接，也不修改 Agent 地址。直连请用实际可达的 IP 和端口。域名和 IP 的登录会话互相独立。

修改后执行 `docker compose up -d`。Center 按需更新内置站点和控制证书，保留原 CA。重新核对最新站点指纹。若 Agent 已连接旧地址，请安排可达的过渡路径并逐台更新，改证书不会修改远端配置。

**使用一层或多层反向代理** 时，为管理页使用独立域名的根路径 `/`。例如 `NETPOP_HOST=netpop.example.com`，浏览器通过外层 HTTPS 443 访问，外层转给内层反向代理，最后一层连接 Center 的 HTTPS 8443。宿主机可以保留 8443 映射，无需改为 443。若末层代理在同一 Docker 网络中，也可直连服务的容器端口。用防火墙限制回源端口，防止绕开代理或 WAF。

- 每一层都应原样传递浏览器的 `Sec-Fetch-Site` 和 `Origin`，不要自行补写。Center 优先使用 `Sec-Fetch-Site` 防范跨站请求。值为 `same-origin` 时，即使代理改写了 `Host`，也能通过来源检查。
- 为兼顾未发送 `Sec-Fetch-Site` 的客户端，建议保留外部 `Host`（含非标准端口）。此时 Center 会核对 HTTPS `Origin` 和 `Host`，两者不匹配或缺少 `Origin` 时拒绝写请求。`X-Forwarded-*` 不参与判断。
- 最后一层代理连接 Center 时启用 TLS 证书校验。即使回源地址是内网 IP，SNI 和校验名称也应使用证书覆盖的名称，如 `netpop.example.com`。将 Center 的 Web 公共 CA 加入回源信任，或使用可验证的自有证书链。不要跳过验证。
- 浏览器看到的是外层站点证书，指纹可能与 Center 启动日志不同。日志指纹用于核对直连和回源证书。Agent 需要独立可达的 TCP 9445，不经上述 Web 代理链。此多层代理示例尚未实机验收。

在「系统 → 安全与证书」或「添加节点」中查看地址自检。它只验证 Center 侧配置，不能代替从 VPS 实际连接。

若改为「Center 主动连接 Agent」，请填写 Center 可达的 Agent 主机名或 IP，指定 VPS 监听地址并仅允许 Center 连接对应端口（默认 TCP 9443）。在线配对时仍需 Agent 能访问 9445。

### Agent 直连 IP

管理域名经过 CDN、WAF 或反向代理时，Agent 可直接连接 Center 的 IP。Center 从 1.1.3 起将 Agent 注册和控制地址与管理页地址分开。未设置独立 IP 时沿用 `NETPOP_HOST` 的主机名。

1. 保留 Web 的 `NETPOP_HOST`，例如 `panel.example.com`。在部署目录的 `.env` 中增加 `NETPOP_CONTROL_HOST=192.0.2.42`，将示例 IP 换成节点能直接访问的地址。只填一个 IPv4 或 IPv6，如 `2001:db8::42`，不要加方括号、端口、协议或路径。默认 Docker 映射仅发布 IPv4，使用 IPv6 时还需提供可达的 IPv6 入口。
2. 旧模板需在 `services.center.environment` 下与 `NETPOP_HOST: *host` 同级增加 `NETPOP_CONTROL_HOST: "${NETPOP_CONTROL_HOST:-}"`。确认 Center 为 1.1.3 或更高版本后执行 `docker compose config -q`，再执行 `docker compose up -d --force-recreate center`，会短暂中断管理连接。单独执行 `restart` 不加载新变量。
3. 新配对使用 `https://192.0.2.42:9445`，IPv6 示例为 `https://[2001:db8::42]:9445`。管理页仍为 `https://panel.example.com`。Center 保留控制 CA 和控制公钥，并为原域名和配置的 IP 签发控制证书。只需加 IP 时请勿同时更改原域名。请确保防火墙允许受管节点访问 TCP 9445。

**已接入节点保留原地址。** 原域名仍可直达 9445 时无需修改。切换前请保留原连接路径，并在一台主动拨号的 Agent 上先验证。以 root 在节点执行以下命令，记录输出的私有目录。

```sh
work=$(mktemp -d /root/netpop-peer.XXXXXXXX) &&
install -m 600 /etc/netpop/control.json "$work/before.json" &&
cp "$work/before.json" "$work/next.json" &&
printf '%s\n' "$work"
```

仅修改 `next.json` 的 `peer`，例如 `"peer": "https://192.0.2.42:9445"`。保留 `peer_pin`、CA、证书、私钥路径及其他配置。不要直接编辑受管的 `control.json`。在同一终端执行并按提示核对计划。

```sh
netpop-agent reconfigure -config "$work/next.json" -restart
```

核对 Center 中该节点的新心跳后再切下一台。若已完成更新但新地址不通，确认原地址仍可达，用 `netpop-agent reconfigure -config "$work/before.json" -restart` 回退。由 Center 主动拨号的节点保留 `listen`，无需添加 `peer`。变更或清空独立 IP 前，请先迁回仍依赖该 IP 的节点。留空后新接入地址恢复使用 `NETPOP_HOST` 的主机名。

## .env 示例

如果希望升级模板时保留自己的配置，安装时跳过直接修改模板的第 2、3 步。保留 `x-netpop` 下所有原始占位表达式，在 `compose.yaml` 同目录创建仅本人可读写的 `.env`（Linux 权限 0600）。将以下内容复制进去，**两行等号后都必须填入自己的密码**。用密码管理器分别生成两个不同的随机十六进制字符串，每个至少 32 位。没有默认密码。

```dotenv
MYSQL_ROOT_PASSWORD=
MYSQL_PASSWORD=

# 使用默认映射直连时，取消下一行注释并换成实际地址
# NETPOP_HOST=192.168.1.10:8443

# 通过 HTTPS 443 反向代理访问时，改用下面的地址
# NETPOP_HOST=netpop.example.com

# 自定义外部 Web 端口时，改用下面的地址并同步修改 ports
# NETPOP_HOST=panel.example.com:10443

# 管理页继续用域名，Agent 在线注册及主动拨号直连一个 IP
# NETPOP_CONTROL_HOST=192.0.2.42

# 首次部署前可指定持久化目录
# NETPOP_DATA_DIR=/srv/netpop-data
```

在部署目录执行 `docker compose config -q` 检查配置，再按[安装步骤](#安装-center)启动并查看日志。以后修改环境变量后重新执行 `docker compose up -d`，单纯重启不会加载新环境。不要提交或分享 `.env`、完整的 `docker compose config` 输出或含密码的截图。已有数据库不会因修改这两项密码而自动改密，直接修改可能导致连接失败。

## Center 环境变量

**常规安装无需修改服务的环境变量。** 模板中 `center` 服务启动所需的最小配置只有两行。下面是片段，依赖顶部定义的密码，不能单独作为 Compose 文件运行。

```text
environment:
  NETPOP_MYSQL_PASSWORD: *mysql_password
```

建议保留模板中的可选行 `NETPOP_HOST: *host`，让顶部第三项地址生效。省略时 Center 默认使用 `localhost:8443`。独立的 Agent IP 可留空。

以下是**发行版 Compose 模板**支持从宿主机传入的全部设置。已导出的 shell 变量优先于同目录 `.env`。两个密码缺失或为空会阻止启动。顶部已写成固定文本的字段不再读取同名变量。未指定的地址由 Center 启动时推导，`docker compose config` 不会展示容器内部推导出的默认值。

| 变量 | 必填 | 默认值 | 用途和取值示例 |
| --- | --- | --- | --- |
| `MYSQL_ROOT_PASSWORD` | 是 | 无 | 初始化 MySQL 管理员密码，仅交给数据库容器 |
| `MYSQL_PASSWORD` | 是 | 无 | 初始化 MySQL 的 `netpop` 用户，Center 使用同一密码连接数据库 |
| `NETPOP_HOST` | 否 | `localhost:8443` | Web 管理地址。仅填域名或 IP 时链接使用 HTTPS 443，其他 Web 端口须写出，如 `panel.example.com:8443` |
| `NETPOP_CONTROL_HOST` | 否 | 沿用 `NETPOP_HOST` 的主机名 | Agent 注册和主动拨号的独立 IPv4 或 IPv6，端口固定 9445。示例 `192.0.2.42` |
| `NETPOP_DATA_DIR` | 否 | `./data` | 宿主数据目录，例如 `/srv/netpop-data`，包含 `center` 和 `mysql`。修改路径不会搬迁原有数据 |
| `NETPOP_VERSION` | 否 | `1.23.5` | Center 镜像标签，不带 v。源码模板固定使用本地镜像，忽略此项 |
| `NETPOP_MYSQL_IMAGE` | 否 | `mysql:8.4` | 完整的 MySQL 镜像名和标签。更换前核对数据兼容性 |

<details>
<summary>可选设置、容器内部及直接启动变量</summary>

### 可选的 Center 服务设置

下列设置需要在 `services.center.environment` 中手动添加。只写入 `.env` 不会生效。若希望从 `.env` 读取，在 `environment` 中添加对应的空键（例如 `NETPOP_WEB_IP:`），再在 `.env` 中设置值。

| 可选行 | 作用 |
| --- | --- |
| `NETPOP_WEB_IP: "192.168.1.10"` | 内置 Web 证书额外包含的一个 IP，不带协议、路径或端口 |
| `NETPOP_HEALTH_FILE: "/data/tls/web/health.json"` | 服务监测配置。首次初始化后在宿主机 `./data/center/tls/web/health.json`（默认数据目录）准备不超过 64 KiB 的普通文件，属组与同目录的 `cert.pem` 一致，权限 0640，再启用该项 |

### 容器内部和直接启动变量

下面这些变量由模板固定设置、进程自动设置或仅供自定义启动使用。**只在宿主机 `.env` 写入这些变量不会生效**。标准安装请保留默认值，无需自行传入。

| 变量 | 配置来源和用途 |
| --- | --- |
| `MYSQL_DATABASE`、`MYSQL_USER`、`MYSQL_ROOT_HOST` | MySQL 容器固定为 `netpop`、`netpop`、`localhost`。数据库不发布宿主端口 |
| `NETPOP_CONTAINER` | Center 镜像内置为 `1`，启用容器默认配置 |
| `NETPOP_MYSQL_ADDR`、`NETPOP_MYSQL_USER` | Center 连接数据库所需的地址和用户，容器默认 `mysql:3306` 和 `netpop`。原生直启连接数据库时须显式提供 |
| `NETPOP_MYSQL_PASSWORD`、`NETPOP_MYSQL_PASSWORD_FILE` | Center 进程必须且只能选一种。模板将 `MYSQL_PASSWORD` 传给前者，后者供自定义部署指定进程可读的密码文件路径 |
| `NETPOP_WEB_SETUP_MODE` | 容器默认 `ephemeral`，启用短时首设链接。原生直启留空时不启用临时链接 |
| `NETPOP_SUPERVISED_WEB` | 守护进程仅为托管的 Web 子进程设置为 `1`，用于权限隔离检查等内部逻辑，勿手动设置 |
| `NETPOP_UID`、`NETPOP_GID` | 控制和备份进程的非 root 用户和组，默认均为 `1000`。Web 默认使用独立用户 `1001` 和相同组，改动可能破坏文件权限 |
| `NETPOP_BACKUP_STATUS_DIR` | Web 读取备份状态记录的目录，默认 `/data/backup-status`，不改变归档存储路径 |
| `NETPOP_RELEASE_PUBLIC_KEY` | 自定义发行验签公钥文件路径，默认使用内嵌公钥。更改会影响发行信任，请保留默认值 |

原生直启 `web` 时，监听和浏览器站点分别由 `-listen`、`-origin` 指定，默认是 `127.0.0.1:8443` 和 `https://127.0.0.1:8443`。`-health-file` 显式指定时优先于 `NETPOP_HEALTH_FILE`。Compose 的宿主端口映射只在容器部署时适用。

</details>

## 证书管理

「系统 → 安全与证书」显示 CA 到期日。请在到期前安排维护，保留原密钥和完整备份。更换 Web CA 需更新浏览器信任，更换节点控制 CA 则涉及重新配对。

内置 Web 证书自动续期并在运行时重新加载。CA、私钥或数据损坏时应恢复可信备份，勿删除目录重新签发。Web 与控制证书独立。

两端均升级至 1.3.2 及以上后，托管连接可在 Agent 证书剩余超过 120 天时预存下一期证书。节点离线跨过到期日后，下次连接会尝试自动切换。请先检查系统时间、服务状态和控制 CA 有效期。没有可用的预存证书或原私钥丢失时，保留原节点和本机数据库，在「节点配对」点击「解除配对」后重新签发。撤销的身份无法借此恢复。

地址不匹配时，修正 `NETPOP_HOST` 或检查额外的 `NETPOP_WEB_IP`，再执行 `docker compose up -d`。在可信终端核对最新日志中的站点指纹。若希望消除浏览器信任提示，可在「系统 → 安全与证书」下载 Web 公共 CA 并导入受信任的浏览器。仅因 CA 未受信任而提示且浏览器允许继续时，可在核对后选择继续，无需导出 CA。

**使用自有站点证书**时，在 `center` 服务的 `volumes` 追加 `- ./external:/external:ro`，放入完整证书链 `cert.pem` 和私钥 `key.pem`。仅授权容器内 Web 用户读取私钥，私钥权限设为 `0600`。默认 UID:GID 为 `1001:1000`。当 `NETPOP_UID=1001` 时，Web UID 改为 `1002`，组始终使用 `NETPOP_GID`（默认 `1000`）。检查父目录是否允许 Web 用户进入，不要向同组其他进程开放私钥。使用私有 CA 时请提供 `ca.pem` 供健康检查信任。证书须覆盖 `NETPOP_HOST` 的主机名和实际直连 IP，首次挂载后执行 `docker compose up -d`。外部证书自行续期，更换后重启 Center。

## 更新版本

更新后刷新浏览器，避免使用旧页面提交配置。旧版详情链接会提示从对应列表重新选择。选定站点后，打开「服务 → 按公网入口」核对发布规则，打开「隧道 → 配置隧道」核对节点隧道。已有网段、固定选择器及互访授权会保留，无需重新分配地址池。

**从 1.0.0 至 1.23.3 的正式版升级到 1.23.5**，先[备份并验证恢复](#备份和恢复)，再按 Center、单台 Agent、其余 Agent 的顺序更新。保留原 Compose 目录、项目名、密码、`NETPOP_DATA_DIR`、证书和 Agent 本机配置，不用初始化数据库或重新配对。若开启自动升级，请协调维护时段，避免同时变更多台主机。

若要禁止升级后的外部探测，请在更新 Agent 前[设置探测范围](https://olorz996.github.io/netpop/guide/agent.html#public-ipv4)。新版通过管理连接协商公网地址上报能力，任一端为 1.14.0 或更早版本时仍可手动填写。

使用新文本密钥的节点不能直接回退到 1.17.0 或更早的 Agent。旧密钥仍按十六进制解析，FortiGate CLI 需加 0x 前缀。

从 1.12.0 至 1.20.0 升级时，Center 沿用 MySQL schema 13，Agent 沿用 SQLite 23。从更早版本升级时，Center 启动后增量迁移至 MySQL schema 13。从 1.10.0 或 1.11.0 升级时新增 `gateway_networks` 表，保存多网段设置。保持 Agent SQLite 23 并补建服务变更记录表。从 1.9.0 升级还会新增 `node_codes` 表。旧节点可在「更多 → 编辑资料」补填 ID，已有隧道名称和证书不变。从 1.8.0 升级还会新增 `gateway_cleanups` 表，保存退役清理清单和人工确认记录。从 schema 9 升级会一并补建网关和隧道设置表，从 schema 7 或 8 升级还会补齐下载设置表。中断可重启继续，旧备份可在空库恢复。如需回退，请用原版程序将升级前备份恢复到独立空库，不要让旧版 Center 写入新版数据库。

若升级前「配置隧道路由」失败，请保留原部署、接口和数据库。Center 与 Agent 都升级后，按[恢复 XFRM 路径](https://olorz996.github.io/netpop/operations/troubleshooting.html#xfrm-recovery)核对历史接口。只有确认归属后才能在原 VPS 补回空标记，随后在 Center 主动重试。

1.23.5 沿用 v5 安装器。启用多网段或在线更新服务前，请先升级相关 Agent，确认其已上报对应能力，并核对网络托管授权。升级不会扩大原有授权。旧版遗留的未配置软件包需要在 VPS 上处理，单独更新 Center 或重新运行普通安装命令不会升级已有 Agent。首次安装未完成时，请使用 1.23.5 安装命令。Agent 已安装时请按[原地升级步骤](#下载与本机升级)更新，再检查依赖。

看到 `profile_required` 时核对本机部署配置及授权。遇到策略路由 220 提示时，按[预检排查](https://olorz996.github.io/netpop/operations/troubleshooting.html#preflight)核对规则与路由表。混合版本可能只显示通用提示，更新两端后重新预检。

在原有发行模板的 `.env` 设置 `NETPOP_VERSION=1.23.5` 或修改 `compose.yaml` 内的镜像默认版本。如使用镜像覆盖文件，请更新 `NETPOP_CENTER_IMAGE` 的完整标签。建议固定版本号。在原部署目录执行以下命令。

```sh
docker compose exec center /netpop-center backup preflight &&
docker compose pull center &&
docker compose up -d center &&
docker compose ps
```

刷新浏览器，在「系统 → 版本更新」核对 Center 版本，确认旧节点心跳恢复、各入口配置与升级前一致。先试升一台 Agent，核对隧道、转发授权和实际外网访问，再逐台升级其他 Agent。

1.0.0 Agent 保留原接入流程，证书恢复与 `authorize-network` 需要 1.1.0 或更新版本的 Agent。已配对的管理节点升级到 1.2.0 或更高版本后，如需启用个人托管，请在主机检查依赖并运行 `netpop-agent authorize-network -personal`，按提示审阅授权。

`backup preflight` 会核对最近备份，必要时创建备份。若未配置恢复公钥或备份失败，请先处理错误。若仅拉取失败，可继续运行原镜像。若新版已改动数据库，先保留现场并停止异常实例，使用原版和升级前的备份隔离恢复。Agent 升级由 Center 触发，Agent 从官方发行页下载并独立验签，维护期间连接可能暂时中断。默认手动升级 Agent，也可在「版本更新」选择跟随正式版或 Center 版本，并限制 UTC 维护时段。自动策略每 15 分钟检查一次。

## 备份和恢复

1. 在「系统 → 备份与恢复」点「生成并下载恢复私钥」，保存到可信离线位置。私钥只在浏览器生成，不上传。确认保存后提交公钥。核对浏览器显示的 SHA-256 指纹，在可信部署主机执行页面给出的 `docker compose exec center /netpop-center backup trust 指纹`，再刷新页面。勿覆盖旧归档对应的私钥。
2. 打开「系统 → 备份与恢复」，刷新后立即备份或设置备份周期和保留份数。下载加密归档并校验摘要。另行保护 `compose.yaml`、可选的 `.env`、外部证书及 Agent 本机数据。归档涵盖业务表、签发材料及内置证书。业务数据与字段开销合计上限 64 MiB，超限时请停机备份完整数据目录并核对数据库一致性。另存备份策略。恢复后需要重新登录和重新生成未使用的配对凭据。密文校验不等于恢复演练。
3. 在隔离主机准备同版配置、全新目录和独立项目名。检查所有绝对路径不会指向原数据，阻断到现有节点的连接。将下方占位路径替换为真实绝对路径后执行。

```sh
docker compose up -d --wait mysql &&
docker compose run --rm --no-deps -T -v /绝对路径/备份:/archive:ro -v /绝对路径/recovery.pem:/key:ro center backup restore -confirm-new
```

核对还原结果和节点撤销记录，再在隔离环境启动 Center，确认管理登录、期望配置和节点身份。正式切换前先确认旧 Center 已停止，避免两个实例接管同一节点。恢复失败时保留现场和原归档。

<details>
<summary>命令行备份与恢复参考</summary>

在部署目录也可使用 `docker compose exec center /netpop-center backup create` 创建备份。运行 `docker compose exec center /netpop-center backup verify 归档文件名` 核对密文摘要。

</details>

## 离线配对

1. VPS 安装后，在 root 终端执行 `netpop-agent setup -node pop-a`。把 `/etc/netpop/agent.csr` 通过可信渠道传到 Center 主机的 `./data/center/exchange/pop-a.csr`。私钥留在 VPS。
2. 在 Center 部署目录执行 `docker compose exec center /netpop-center pair pop-a pop-a.example.net`，替换为实际节点和 Center 能访问的 VPS 主机名。核对签发结果及控制公钥指纹。
3. 将生成的 `./data/center/exchange/pop-a.pair` 安全传到 VPS 的 `/root/pop-a.pair`。将 `PIN` 设置为经独立渠道核对的完整 `spki:` 指纹，替换实际监听地址，仅允许 Center 来源。

```sh
netpop-agent setup -node pop-a -pair-dir /root/pop-a.pair -peer-pin "${PIN:?}" -listen 0.0.0.0:9443 -network -install
```

4. 审阅计划并确认后，在「节点 → 更多 → 管理连接」中选择「Center 主动连接 Agent」，填写证书对应的 VPS HTTPS 地址和端口。等待心跳。

## 启动排查

- 运行 `docker compose ps -a`。应有 Center 和 MySQL 两个服务，首次拉取镜像和初始化数据库可能需要几分钟。检查 `docker compose logs --tail 80 mysql`，在可信终端检查 `docker compose logs --tail 30 center`。不要公开凭据。
- 已有 MySQL 数据时，修改 `.env` 不会重设库内密码。请恢复与原数据匹配的配置。不要清空数据目录。MySQL 不健康时先核对密码、空间和挂载权限。
- 浏览器无法访问时，核对端口、主机防火墙、WAF 和 HTTPS 地址。Agent 无法接入时，从 VPS 核对 DNS、TCP 9445、证书名称、系统时钟及临时配对凭据。在 VPS 检查 `systemctl status netpop-agent` 和 `journalctl -u netpop-agent -n 80 --no-pager`。
- 数据目录必须属于当前项目，避免符号链接。另起实例时配置独立的 `COMPOSE_PROJECT_NAME`、端口和数据路径。
