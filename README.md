# NetPoP

用一台或多台 Debian VPS 的公网地址发布内网 TCP / UDP 服务。Center 提供管理页面，VPS 上的 Agent 负责隧道和转发，业务流量不经过 Center。

## 快速部署

[1.2.0 正式版](https://github.com/OLOrz996/netpop/releases/tag/v1.2.0) 支持从 1.0.0 至 1.1.3 的正式版 [原地升级](DEPLOY.md#更新版本)。备份后先升级 Center，再逐台更新 Agent，无需重新配对。候选版请备份后使用新目录和空数据库安装。

准备一台装有 Docker Compose v2 的 Linux 主机。只需一个文件，启动 Center 和 MySQL 两个容器。

### 1. 复制模板

在源码仓库外新建空目录，展开下方模板，整段复制并保存为 `compose.yaml`。无需另建 `.env` 或运行安装脚本。

<details>
<summary><strong>展开完整 compose.yaml</strong></summary>

```yaml
# 替换双引号内的整段内容，保留 & 后的名称。也可不改模板，在同目录 .env 中设置同名变量。
# 前两项分别填不同的随机十六进制密码。第三项填对外域名或 IP，省略端口表示 HTTPS 443。
# 例如使用反向代理填 center.example.com，直连默认映射填 192.168.1.10:8443。
# 更改 Web 宿主端口时同步修改 NETPOP_HOST 和 ports，例如 center.example.com:10443 和 "0.0.0.0:10443:8443"。
x-netpop:
  MYSQL_ROOT_PASSWORD: &mysql_root_password "${MYSQL_ROOT_PASSWORD:?required}"
  MYSQL_PASSWORD: &mysql_password "${MYSQL_PASSWORD:?required}"
  NETPOP_HOST: &host "${NETPOP_HOST:-localhost:8443}"

name: netpop-center

services:
  mysql:
    image: "${NETPOP_MYSQL_IMAGE:-mysql:8.4}"
    restart: unless-stopped
    environment:
      MYSQL_DATABASE: netpop
      MYSQL_USER: netpop
      MYSQL_PASSWORD: *mysql_password
      MYSQL_ROOT_PASSWORD: *mysql_root_password
      MYSQL_ROOT_HOST: localhost
    volumes:
      - "${NETPOP_DATA_DIR:-./data}/mysql:/var/lib/mysql"
    networks: [database]
    healthcheck:
      test: ["CMD-SHELL", "MYSQL_PWD=$$MYSQL_PASSWORD mysql --protocol=TCP -h127.0.0.1 -unetpop netpop -Nse 'SELECT 1'"]
      interval: 5s
      timeout: 3s
      start_period: 40s
      retries: 20

  center:
    image: olorz/netpop-center:${NETPOP_VERSION:-1.2.0}
    pull_policy: missing
    restart: unless-stopped
    user: "0:0"
    read_only: true
    cap_drop: [ALL]
    cap_add: [SETUID, SETGID, KILL, CHOWN, DAC_OVERRIDE, FOWNER, SETPCAP]
    security_opt: ["no-new-privileges:true"]
    depends_on:
      mysql:
        condition: service_healthy
    networks: [default, database]
    logging:
      driver: local
      options: {max-size: "1m", max-file: "1", compress: "false"}
    environment:
      NETPOP_MYSQL_PASSWORD: *mysql_password
      NETPOP_HOST: *host
      NETPOP_CONTROL_HOST: "${NETPOP_CONTROL_HOST:-}"
    volumes:
      - /etc/ssl/certs:/etc/ssl/certs:ro
      - "${NETPOP_DATA_DIR:-./data}/center:/data"
    ports:
      - "0.0.0.0:8443:8443"
      - "0.0.0.0:9445:9445"
    healthcheck:
      test: ["CMD", "/netpop-center", "healthcheck"]
      interval: 15s
      timeout: 5s
      start_period: 30s
      retries: 3

networks:
  database:
    internal: true
```

</details>

### 2. 修改顶部设置

在 `x-netpop` 中**保留 `&` 开头的名称和双引号，只替换引号内整个 `${...}`**。

| 使用场景 | 修改哪些值 |
| --- | --- |
| 所有人 | 将 `MYSQL_ROOT_PASSWORD` 和 `MYSQL_PASSWORD` 分别改为两个不同的随机密码。建议用密码管理器各生成 32 位以上随机字母数字，避免 `$` 被当成变量 |
| 直连服务器的 8443 端口 | 将 `NETPOP_HOST` 改为 `192.168.1.10:8443` 这样的 IP 或域名加端口 |
| 反向代理提供 HTTPS 443 | 将 `NETPOP_HOST` 改为外部域名，如 `netpop.example.com`，生成 `https://netpop.example.com` |
| 管理页走域名，Agent 直连 IP | 可在 `.env` 设置 `NETPOP_CONTROL_HOST=192.0.2.42`，换成节点可达的实际 IP。1.1.2 及更早版本不支持此项 |

只在本机查看页面时，仅改两个密码。请限制文件读取权限，勿提交密码或分享部署配置。**8443 和 9445 默认监听所有 IPv4 网卡**，启动前用防火墙限制可信来源。

**只填域名或 IP 时，生成的链接使用 HTTPS 443。** `NETPOP_HOST` 不改变监听端口。直连其他端口时，请同时修改 Docker 映射。反向代理可逐层转发到 Center 的 HTTPS 8443，Agent 单独访问 9445。详见[端口映射与代理设置](DEPLOY.md#地址与端口)。

<details>
<summary>用 .env 配置密码和访问地址（可选）</summary>

如果已直接修改模板，可跳过此项。使用 `.env` 时，保留模板原文，在 `compose.yaml` 同目录新建 `.env`，复制以下内容。前两行的等号后分别填入不同的随机密码，留空会阻止启动。

```dotenv
MYSQL_ROOT_PASSWORD=
MYSQL_PASSWORD=
NETPOP_HOST=localhost:8443
# NETPOP_CONTROL_HOST=192.0.2.42
```

远程访问时，按上表设置 `NETPOP_HOST`。Agent 默认使用同一主机的 9445 端口。需要独立地址时，见[Agent 直连 IP](DEPLOY.md#agent-直连-ip)。请限制 `.env` 的读取权限。修改端口或更改数据目录，见 [Center 环境变量](DEPLOY.md#center-环境变量)和[更多 .env 示例](DEPLOY.md#env-示例)。

</details>

### 3. 启动并登录

在 `compose.yaml` 所在目录运行以下命令。

```sh
docker compose up -d
docker compose logs -f center
```

找到最新一组由等号分隔的启动信息。复制「Web 一次性初始化链接」下一行的完整网址。直连时核对日志中的站点证书 SHA-256 指纹，经代理访问时核对外层站点证书。请在 5 分钟内设置管理员密码。按 Ctrl+C 退出日志查看，服务继续运行。请勿分享链接或日志。

只用内网 IP 时，可设置 `NETPOP_HOST=192.168.1.10:8443`，无需域名。若已为证书[额外配置内网 IP](DEPLOY.md#地址与端口)，可在自己的浏览器地址栏将链接开头换成实际可达的内网地址，例如 `https://192.168.1.10:8443`，完整保留后面的 `/#setup=…`。设密后重启不再生成初始化链接。

**Portainer 或群晖用户**可参考[图形界面部署](DEPLOY.md#图形界面部署)。先确认宿主机数据路径，避免相对目录指向临时位置。尚未在这些环境实测。

不同版本的模板和校验清单不能混用，详见[模板与校验](DEPLOY.md#模板与校验)。

## 接入第一台 VPS

默认从 GitHub 下载 Agent。下载较慢时，可在 Center 勾选「使用 GHFast 加速下载」。经第三方下载时，命令会先核对脚本摘要。接入码仍在本机终端提示后输入。

在「节点管理 → 添加节点」填写名称，点击「生成接入命令」。在 VPS 的 root 交互终端中进入可信空目录，按[接入指南](DEPLOY.md#接入-center)执行安装命令，等提示出现后再粘贴接入码。已有 Agent 时复用。首次安装自动补齐依赖，必要时启动 strongSwan。新节点在隐藏提示中粘贴接入码并回车，即表示同意该 Center 持续托管本机网络，不再另行询问。请仅使用可信 Center 生成的接入码。

也可[只安装 Agent 并注册服务](DEPLOY.md#安装-agent)，稍后再连接。

[备份和恢复](DEPLOY.md#备份和恢复) · [更新版本](DEPLOY.md#更新版本) · [启动排查](DEPLOY.md#启动排查)

## 发布内网服务前

请按向导手动配置 FortiGate，并验证真实客户端 IP、访问策略和回包路径。真实公网、FortiGate 多入口和故障恢复仍须实机验证。

![Center 运行概览，使用界面测试样例数据](assets/overview.png)

[完整部署指南](DEPLOY.md) · [Docker Hub](https://hub.docker.com/r/olorz/netpop-center)

主分支提供文档与安装文件，发行页提供 Agent、签名清单和 SHA256SUMS。
