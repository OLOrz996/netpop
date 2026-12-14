# NetPoP

用一台或多台 Debian VPS 的公网地址发布内网 TCP / UDP 服务。Center 提供管理页面，VPS 上的 Agent 负责隧道和转发，业务流量不经过 Center。

## 快速部署

使用 [1.0.0-rc.4 预发布版](https://github.com/OLOrz996/netpop/releases/tag/v1.0.0-rc.4) 镜像全新安装。准备一台装有 Docker Compose v2 的 Linux 主机。只需一个文件，启动 Center 和 MySQL 两个容器。

### 1. 下载或复制模板

在源码仓库外新建空目录，直接[下载 compose.yaml](https://raw.githubusercontent.com/OLOrz996/netpop/main/compose.yaml) 保存到该目录。也可以展开下方模板，整段复制并保存为 `compose.yaml`。无需另建 `.env` 或运行安装脚本。

<details>
<summary><strong>展开完整 compose.yaml</strong></summary>

```yaml
# 本机安装只改前两项密码。分别用不同的随机十六进制字符串替换双引号内的整段内容，保留 & 后的名称。
# 远程访问网页时，将 NETPOP_WEB_HOST 改为服务器地址，例如 192.168.1.10。
# 远程 Agent 接入时，同时设置 NETPOP_CONTROL_HOST 和 NETPOP_CONTROL_ORIGIN，例如 192.168.1.10 和 https://192.168.1.10:9445。
# 也可保持此文件原样，在同目录 .env 中设置两项密码和可选的 NETPOP_HOST。
x-netpop:
  MYSQL_ROOT_PASSWORD: &mysql_root_password "${MYSQL_ROOT_PASSWORD:?Set MYSQL_ROOT_PASSWORD in compose.yaml or .env}"
  MYSQL_PASSWORD: &mysql_password "${MYSQL_PASSWORD:?Set MYSQL_PASSWORD in compose.yaml or .env}"
  NETPOP_WEB_HOST: &web_host "${NETPOP_WEB_HOST:-${NETPOP_HOST:-localhost}}"
  NETPOP_CONTROL_HOST: &control_host "${NETPOP_CONTROL_HOST:-${NETPOP_HOST:-localhost}}"
  NETPOP_CONTROL_ORIGIN: &control_origin "${NETPOP_CONTROL_ORIGIN:-https://${NETPOP_CONTROL_HOST:-${NETPOP_HOST:-localhost}}:${NETPOP_CONTROL_PORT:-9445}}"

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
    image: olorz/netpop-center:${NETPOP_VERSION:-1.0.0-rc.4}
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
      NETPOP_MYSQL_ADDR: mysql:3306
      NETPOP_MYSQL_USER: netpop
      NETPOP_MYSQL_PASSWORD: *mysql_password
      NETPOP_WEB_HOST: *web_host
      NETPOP_WEB_PORT: "${NETPOP_WEB_PORT:-8443}"
      NETPOP_WEB_ORIGIN: "${NETPOP_WEB_ORIGIN:-}"
      NETPOP_WEB_SETUP_MODE: ephemeral
      NETPOP_HEALTH_FILE: "${NETPOP_HEALTH_FILE:-}"
      NETPOP_CONTROL_HOST: *control_host
      NETPOP_CONTROL_BIND: "${NETPOP_CONTROL_BIND:-0.0.0.0}"
      NETPOP_CONTROL_ORIGIN: *control_origin
    volumes:
      - /etc/ssl/certs:/etc/ssl/certs:ro
      - "${NETPOP_DATA_DIR:-./data}/center:/data"
    ports:
      - "${NETPOP_WEB_BIND:-0.0.0.0}:${NETPOP_WEB_PORT:-8443}:8443"
      - "${NETPOP_CONTROL_BIND:-0.0.0.0}:${NETPOP_CONTROL_PORT:-9445}:9445"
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
| 用其他设备打开网页 | 将 `NETPOP_WEB_HOST` 改为服务器的实际 IP 或域名，如 `192.168.1.10` |
| 接入远程 Agent | 同时填写 `NETPOP_CONTROL_HOST` 和 `NETPOP_CONTROL_ORIGIN`，例如 `center.example.net` 和 `https://center.example.net:9445`，地址须能从 VPS 访问 |

只在本机查看页面时，仅改两个密码。请限制文件读取权限，勿提交密码或分享部署配置。**8443 和 9445 默认监听所有 IPv4 网卡**，启动前用防火墙限制可信来源。Web 可置于 WAF 后并禁止绕过。

<details>
<summary>用 .env 配置密码和访问地址（可选）</summary>

如果已直接修改模板，可跳过此项。使用 `.env` 时，保留模板原文，在 `compose.yaml` 同目录新建 `.env`，复制以下内容。前两行的等号后分别填入不同的随机密码，留空会阻止启动。

```dotenv
MYSQL_ROOT_PASSWORD=
MYSQL_PASSWORD=
NETPOP_HOST=localhost
```

如果网页和 Agent 共用一个地址，将 `localhost` 改为两者都能访问的服务器 IP 或域名。只写主机名，不带协议和端口。请限制 `.env` 的读取权限。分开设置地址、修改端口或更改数据目录，见 [Center 环境变量](DEPLOY.md#center-环境变量)和[更多 .env 示例](DEPLOY.md#env-示例)。

</details>

### 3. 启动并登录

在 `compose.yaml` 所在目录运行以下命令。

```sh
docker compose up -d
docker compose logs -f center
```

打开日志中最新的一次性初始化链接，核对站点证书 SHA-256 指纹，在 5 分钟内设置管理员密码。按 Ctrl+C 退出日志查看，服务继续运行。请勿分享链接或日志。

**Portainer 或群晖用户**可参考[图形界面部署](DEPLOY.md#图形界面部署)。先确认宿主机数据路径，避免相对目录指向临时位置。尚未在这些环境实测。

主分支下载文件与上方模板一致。RC.4 原版 `SHA256SUMS` 只适用于未修改的原始文件，详见[模板与校验](DEPLOY.md#模板与校验)。

## 接入第一台 VPS

在「节点管理 → 添加节点」选择「配置接入」，生成命令。建议使用[分步接入](DEPLOY.md#接入-center)，在目标 VPS 的 root 终端执行不含凭据的命令，按提示单独输入短时配对凭据，避免写入历史记录。

也可[只安装 Agent 并注册服务](DEPLOY.md#安装-agent)，稍后再连接。看到心跳只代表管理连接正常。

[备份和恢复](DEPLOY.md#备份和恢复) · [更新版本](DEPLOY.md#更新版本) · [启动排查](DEPLOY.md#启动排查)

## 发布内网服务前

请按向导手动配置 FortiGate，并验证真实客户端 IP、访问策略和回包路径。真实公网、FortiGate 多入口和故障恢复仍须实机验证。

![Center 运行概览，使用界面测试样例数据](assets/overview.png)

[完整部署指南](DEPLOY.md) · [Docker Hub](https://hub.docker.com/r/olorz/netpop-center)

主分支提供文档与安装文件，发行页提供 Agent、签名清单和 SHA256SUMS。
