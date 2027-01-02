# NetPoP 1.23.24 部署指南

[图文使用文档](https://olorz996.github.io/netpop/) · [站点与网关](https://olorz996.github.io/netpop/guide/gateway.html#site) · [故障排查](https://olorz996.github.io/netpop/operations/troubleshooting.html)

本手册为 [1.23.24 正式版](https://github.com/OLOrz996/netpop/releases/tag/v1.23.24) 离线部署与运维速查，适用于全新安装及从 1.0.0 至 1.23.20 正式版[原地升级](#更新版本)。完整界面操作步骤请优先参阅[在线文档站](https://olorz996.github.io/netpop/)。

[安装 Center](#安装-center) · [登录](#初始化和登录) · [接入 VPS](#接入-center) · [发布和验证](#发布和验证) · [仅安装 Agent](#安装-agent) · [网络](#地址与端口) · [.env 示例](#env-示例) · [Center 环境变量](#center-环境变量) · [证书](#证书管理) · [更新](#更新版本) · [备份](#备份和恢复) · [排查](#启动排查)

## 安装 Center

准备 Linux（amd64/arm64）与 Docker Compose v2。默认监听 `0.0.0.0:8443`（Web）和 `0.0.0.0:9445`（Agent 注册与控制），请先配置防火墙限制来源。

1. 在私有空目录保存 [compose.yaml](https://olorz996.github.io/netpop/versions/1.23.24/compose.yaml)（镜像版本 `1.23.24`），如需校验可同步下载 [SHA256SUMS](https://github.com/OLOrz996/netpop/releases/download/v1.23.24/SHA256SUMS)：
   ```sh
   awk '$2 == "compose.yaml" {hash=$1; n++} END {if(n!=1) exit 1; print hash "  compose.yaml"}' SHA256SUMS | sha256sum -c -
   ```
2. 修改 `x-netpop` 下两个密码（保留 `&` 锚点，各自使用 32 位以上随机十六进制字符串，勿含 `$`）；远程访问时修改 `NETPOP_HOST`。也可保留模板并使用[.env 示例](#env-示例)。
3. 执行启动并查看初始化日志：
   ```sh
   docker compose up -d
   docker compose logs -f center
   ```

Portainer 或群晖 Container Manager 部署时，将两处 `${NETPOP_DATA_DIR:-./data}` 替换为同一宿主机绝对路径并保留 `/mysql` 与 `/center` 子目录（图形界面部署尚未实机验证）。

### 自定义容器镜像

仅在无法直连 Docker Hub 或使用私有镜像仓库时配置。保留原始 `compose.yaml`，在同目录新建 `compose.override.yaml`：

```yaml
services:
  center:
    image: "${NETPOP_CENTER_IMAGE:?required}"
```

在 `.env` 中加入以下设置（使用默认 MySQL 镜像时可省略第二行）：

```dotenv
NETPOP_CENTER_IMAGE=registry.example.com/olorz/netpop-center:1.23.24
NETPOP_MYSQL_IMAGE=registry.example.com/library/mysql:8.4
```

`NETPOP_CENTER_IMAGE` 会覆盖默认镜像设置，升级时直接修改其标签（`NETPOP_VERSION` 不再生效）。启动前用 `docker compose config --images` 核对；使用 `-f` 时须同时传入两个文件，备份时一并保留 `compose.override.yaml`。

## 初始化和登录

1. 在最新启动日志中核对站点证书 SHA-256 指纹（反向代理部署核对外层证书），打开「Web 一次性初始化链接」（保留 `/#setup=…`）。
2. 5 分钟内为 `admin` 设置密码。链接过期或丢失时运行 `docker compose restart center && docker compose logs -f center` 重新获取。
3. 忘记密码时，在部署主机私密终端执行 `docker compose exec center /netpop-center reset-password`。

## 选择站点和网关

登录后在侧栏顶部「站点范围 → 管理全部站点」创建或选用站点，再按 `节点 → 隧道与网关 → 服务与入口` 顺序配置。

- 「隧道与网关 → 新增网关」默认选择固定内网网段（支持 1–32 个不重叠私有 IPv4 网段与出接口），并支持可选的隧道内延迟探测私网 IPv4（留空自动回退探测 FortiGate 公网 IPv4）。
- 升级前无归属的旧节点可在「节点」筛选「未分配节点」后分配站点。详见[站点与网关指南](https://olorz996.github.io/netpop/guide/gateway.html#site)。

## 接入 Center

推荐直接使用「安装并接入」命令（目标为 Debian 12/13 amd64/arm64，能访问 TCP 9445；无法直连见[离线配对](#离线配对)）。

1. 在「节点」点击「添加节点」（空站点为「添加首个节点」），填写名称与全局唯一节点 ID，生成接入命令。
2. 在 VPS 可信空目录以 root 执行安装命令，**等终端提示后再粘贴接入码回车**（不回显；回车即授权 Center 持续托管本机网络，接入码默认 15 分钟有效，用完清空剪贴板）。若终端提示写入重启后生效的 IPv4 转发配置，核对计划后输入 yes。
3. 看到「管理连接已建立」后可继续添加其他节点（每台独立命令与接入码）。
4. 在「隧道与网关」逐台点击「配置隧道 → FortiGate 指南」，按设备表单手工配置后执行「部署与验证」。

Agent 默认约每 5 分钟通过 `api.ipify.org` 采样公网出口；如需关闭外部探测，在接入或升级前将 `/etc/netpop/public-ipv4-mode` 写为 `local` 或 `off`（修改后重启 `netpop-agent.service`）。详细排障与已有 Agent 接入步骤见[添加 Agent 节点](https://olorz996.github.io/netpop/guide/agent.html#connect)。

## 发布和验证

1. 在「服务与入口」点击「发布服务」，填写内网目标、协议、端口和允许来源，勾选已验证节点（按需在「单独设置」覆盖端口或来源），核对后点击「保存并部署」（每批最多 32 台）。
2. 打开服务名称逐台核对 FortiGate 放行策略（多入口可点「对照 FortiGate 配置」），确认无入站源 NAT 且回包走原隧道。
3. 默认自主验证无需限时探测，准备规则后勾选并「确认并启用」，可选从外网复测。旧节点或需要证据留档时可切换严格验证（限时探测 120 秒、6 处时间/抓包记录与五项验收，支持导入 ≤ 128 KiB JSON 报告）。

完整步骤见[发布内网服务](https://olorz996.github.io/netpop/guide/service.html#publish)与[FortiGate 配置](https://olorz996.github.io/netpop/guide/fortigate.html#scope)。

## 安装 Agent

此节仅供先安装、稍后接入的场景（已有 Center 时直接用上方「接入 Center」）。在 Debian 12/13（amd64/arm64）root 交互终端的可信空目录执行：

```sh
(f=$(mktemp /root/.np.XXXXXX) || exit $?; trap 'rm -f -- "$f"' EXIT; h=GitHub; curl -qfsSL --proto '=https' --proto-redir '=https' --connect-timeout 5 -m 30 --retry 2 https://raw.githubusercontent.com/OLOrz996/netpop/main/install-v6.sh -o "$f" || exit $?; echo 'acc12b39a9d931f970c40bbeda3fbab1527d228597cde7296dd60547ac05ed65  '"$f" | sha256sum -c - || { echo "$h: SHA-256 校验失败，已停止" >&2; exit 1; }; bash "$f" 1.23.24)
```

脚本验证发行清单签名与摘要后补齐缺失依赖（`iproute2`、`nftables`、`conntrack`、`strongswan-swanctl`，必要时安装 `charon-systemd` 并启动 strongSwan）并注册服务等待接入。如需安装后接入或使用加速源，请在 Center 或在线文档生成对应命令；依赖异常见[依赖安装排查](https://olorz996.github.io/netpop/operations/troubleshooting.html#dependencies)。

> 旧 Center 脚本对应：1.6.1–1.23.18 用 `install-v5.sh`；1.2.0–1.5.0 用 `install-v3.sh`；1.1.2–1.1.3 用 `install-v2.sh`；1.1.1 用 `install.sh`；1.0.0–1.1.0 用 `install-agent.sh`。

## Agent 状态、重置和卸载

在 VPS 的 root 交互终端执行（需 Agent 1.5.0+；确认词 `reset`、`purge` 不回显）：

| 目的 | 命令 | 结果 |
| --- | --- | --- |
| 查看当前连接 | `netpop-agent status` | 只读显示版本、服务状态、节点、Center 地址/指纹与心跳（详查用 `netpop-agent doctor`） |
| 重新接入 | `netpop-agent reset` | 输入 `reset` 确认，撤收受管网络并归档旧身份与数据，重启回到待接入 |
| 卸载保留身份 | `netpop-agent uninstall` | 撤收网络后输入 `uninstall`，保留数据库和凭据 |
| 卸载清除数据 | `netpop-agent uninstall --purge` | 输入 `purge` 确认，撤收网络并永久删除程序、服务与当前数据 |

更换节点或 Center 时可在原主机执行新接入命令（触发 `reset` 确认）；仅修改地址或拨号方向请使用 `netpop-agent reconfigure-plan` / `reconfigure` 保留原身份。重置归档目录为 `/etc/netpop/reset-<随机值>` 与 `/var/lib/netpop/reset-<同值>`（含私钥，限 root）。操作不会撤销原 Center 内的身份，需另行在 Center 核对并解除配对。

## 下载与本机升级

- **下载偏好**：Center 默认直连 GitHub。可在「系统设置 → 版本更新 → 全局下载偏好」开启「自动加速」（可选并排序 `gh-proxy.org`、`ghfast.top`、`ghproxy.net`、`gh-proxy.com`）与「网络失败时回退 GitHub」，点击「保存下载偏好」。加速源仅用于公开文件，签名或摘要不符立即停止。
- **下载诊断**：在「运维中心 → 网络诊断 → 下载来源诊断」测试 Center 与在线节点的选定来源（默认核对 Raw 的 `release.pub`，可选 Release 测试固定 v1.5.0 `manifest.json` 验签，Center 直连官方时可测 GitHub API）。
- **本机升级命令**（root 交互终端，先备份并保留救援控制台）：

```sh
netpop-agent upgrade --check
netpop-agent upgrade --version 1.23.24 --check
netpop-agent upgrade --ghfast --fallback
```

多源示例：`netpop-agent upgrade --check --accelerate --sources ghproxy.net,ghfast.top --fallback`。旧 Agent 无本机升级命令时，在 Center「节点 → 添加节点」展开「环境检查与单独安装」复制原地升级命令，或将上述 v6 命令末尾的 `1.23.24)` 改为 `1.23.24 --upgrade)`（不与 `--connect` 同用）。

## 地址与端口

`NETPOP_HOST` 不含协议或路径；省略端口表示 HTTPS 443。默认映射为 Web `0.0.0.0:8443:8443` 和控制 `0.0.0.0:9445:9445`。

| 场景 | `NETPOP_HOST` | 端口映射 |
| --- | --- | --- |
| 本机 / 内网直连 | `10.8.0.1:8443` | 保持默认 |
| 反向代理 HTTPS 443 | `netpop.example.com` | 保持默认，防火墙限制回源 |
| 自定义端口直连 | `panel.example.com:10443` | `"0.0.0.0:10443:8443"` |

域名与内网 IP 共用时，可在 `services.center.environment` 增加 `NETPOP_WEB_IP: "192.168.1.10"`。多层反向代理须原样透传 `Sec-Fetch-Site`、`Origin` 与外部 `Host`，末层 HTTPS 回源须校验证书与 SNI。修改后执行 `docker compose up -d`。

### Agent 直连 IP

管理页经 CDN/WAF 时，在 `.env` 设置 `NETPOP_CONTROL_HOST=192.0.2.42`（裸 IPv4/IPv6，固定端口 9445），执行 `docker compose config -q && docker compose up -d --force-recreate center`。已有节点不会自动改址，需在节点本机用 `netpop-agent reconfigure -config FILE -restart` 逐台迁移 `peer` 字段。

## .env 示例

保留模板顶部原始占位表达式，在同目录创建权限 `0600` 的 `.env` 并填写两个 32 位以上随机十六进制密码：

```dotenv
MYSQL_ROOT_PASSWORD=
MYSQL_PASSWORD=
# NETPOP_HOST=192.168.1.10:8443
# NETPOP_CONTROL_HOST=192.0.2.42
# NETPOP_DATA_DIR=/srv/netpop-data
```

## Center 环境变量

常规安装只需模板默认设置。以下是发行版 Compose 模板支持从宿主机传入的全部变量：

| 变量 | 必填 | 默认值 | 用途和取值示例 |
| --- | --- | --- | --- |
| `MYSQL_ROOT_PASSWORD` | 是 | 无 | MySQL 管理员密码（仅数据库容器） |
| `MYSQL_PASSWORD` | 是 | 无 | MySQL `netpop` 用户与 Center 连接密码 |
| `NETPOP_HOST` | 否 | `localhost:8443` | Web 管理地址（省略端口表示 HTTPS 443） |
| `NETPOP_CONTROL_HOST` | 否 | 沿用 `NETPOP_HOST` 主机名 | Agent 直连控制地址（裸 IPv4/IPv6，端口 9445） |
| `NETPOP_DATA_DIR` | 否 | `./data` | 宿主持久化目录（含 `center` 与 `mysql`） |
| `NETPOP_VERSION` | 否 | `1.23.24` | Center 镜像标签（不含 `v`） |
| `NETPOP_MYSQL_IMAGE` | 否 | `mysql:8.4` | MySQL 镜像名与标签 |

<details>
<summary>可选设置、容器内部及直接启动变量</summary>

在 `services.center.environment` 手动添加的可选行：`NETPOP_WEB_IP: "192.168.1.10"`（内置 Web 证书额外 IP）、`NETPOP_HEALTH_FILE: "/data/tls/web/health.json"`（入口检测配置，权限 `0640` 且 ≤ 64 KiB）。

内部/直启变量（勿仅写入 `.env`）：`MYSQL_DATABASE`、`MYSQL_USER`、`MYSQL_ROOT_HOST`、`NETPOP_CONTAINER`、`NETPOP_MYSQL_ADDR`、`NETPOP_MYSQL_USER`、`NETPOP_MYSQL_PASSWORD`、`NETPOP_MYSQL_PASSWORD_FILE`、`NETPOP_WEB_SETUP_MODE`、`NETPOP_SUPERVISED_WEB`、`NETPOP_UID`（默认 1000，Web 独立 1001）、`NETPOP_GID`（默认 1000）、`NETPOP_BACKUP_STATUS_DIR`、`NETPOP_RELEASE_PUBLIC_KEY`。

</details>

## 证书管理

「系统设置 → 安全与证书」显示 CA 到期日并支持下载 Web 公共 CA。内置 Web 证书自动续期热加载；Web 与控制 CA 独立，损坏时恢复可信备份。Agent 证书剩余超过 120 天时自动预存下一期，离线跨期后重连自动切换。

**使用自有站点证书**：挂载 `- ./external:/external:ro`（含 `cert.pem`、`key.pem` 及可选 `ca.pem`），私钥权限 `0600`，仅授权 Web 用户（默认 UID `1001`、`GID 1000`；当 `NETPOP_UID=1001` 时 Web UID 为 `1002`）。证书须覆盖 `NETPOP_HOST` 主机名及直连 IP，修改后执行 `docker compose up -d`。

## 更新版本

**从 1.0.0 至 1.23.20 升级到 1.23.24**：先[备份并验证恢复](#备份和恢复)，再按 **Center → 单台 Agent → 其余 Agent** 顺序更新。保留原目录、项目名、密码、`NETPOP_DATA_DIR`、证书与 Agent 数据，无需清库或重新配对。

Center 启动时将 MySQL 增量迁移至 schema 16。升级前已提交的任务仍可查看，旧版仅在内存保存的自动续步选项需要重新确认。回退时用旧版程序将升级前的备份恢复到独立空库。

曾仅在内存中启用 IPv4 转发的托管节点，升级后可运行 `netpop-agent authorize-network -personal`，核对并确认持久配置，使转发设置跨整机重启保留。

Center 启动时将 **MySQL schema 7 至 14 增量升级到 15**（新增 `node_events` 与 `gateway_probes` 表；从 schema 7 或 8 升级时一并补齐下载设置表）。Agent 沿用 SQLite 23 和原管理协议。使用新文本 PSK（`NP-` 前缀）的节点不可直接回退至 1.17.0 或更早的 Agent。

在 `.env` 设置 `NETPOP_VERSION=1.23.24`（使用覆盖文件时更新 `NETPOP_CENTER_IMAGE`）并执行：

```sh
docker compose exec center /netpop-center backup preflight &&
docker compose pull center &&
docker compose up -d center &&
docker compose ps
```

刷新浏览器核对版本与旧节点心跳，再打开「节点 → 详情 → 版本更新」逐台升级 Agent。回退时须用原版程序将升级前备份恢复到独立空库。

## 备份和恢复

1. 在「系统设置 → 备份与恢复」于浏览器生成并下载恢复私钥（离线保存），提交公钥后在部署主机执行页面给出的 `backup trust` 命令。
2. 立即备份并下载加密归档（上限 64 MiB；超限请停机备份完整数据目录），另行保管 `compose.yaml`、`.env`、外部证书与 Agent 数据。
3. 隔离恢复时使用原版 Center、独立项目名与全新空目录，阻断到生产节点的连接：
   ```sh
   docker compose up -d --wait mysql &&
   docker compose run --rm --no-deps -T -v /绝对路径/备份:/archive:ro -v /绝对路径/recovery.pem:/key:ro center backup restore -confirm-new
   ```

## 离线配对

1. VPS 执行 `netpop-agent setup -node pop-a`，将 `/etc/netpop/agent.csr` 安全传至 Center 主机 `./data/center/exchange/pop-a.csr`（私钥留在 VPS）。
2. Center 执行 `docker compose exec center /netpop-center pair pop-a pop-a.example.net`。
3. 将生成的 `./data/center/exchange/pop-a.pair` 传至 VPS `/root/pop-a.pair`，填入经核对的 `spki:` 指纹并执行：
   ```sh
   netpop-agent setup -node pop-a -pair-dir /root/pop-a.pair -peer-pin "${PIN:?}" -listen 0.0.0.0:9443 -network -install
   ```
4. 在「节点 → 详情 → 管理连接」选择「Center 主动连接 Agent」，填写证书对应的 HTTPS 地址与端口并等待心跳。

## 启动排查

- 执行 `docker compose ps -a`、`docker compose logs --tail 80 mysql`、`docker compose logs --tail 30 center`（勿公开凭据）。
- 已有 MySQL 数据时改 `.env` 不会重设库内密码；确认空间、权限与端口映射（Web 8443、控制 9445）。
- VPS 侧执行 `systemctl status netpop-agent` 与 `journalctl -u netpop-agent -n 80 --no-pager`。
