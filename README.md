# NetPoP

用 Debian VPS 的公网地址发布内网 TCP / UDP 服务。Center 统一管理多个站点，Agent 在每台 VPS 上维护 IPsec 隧道和转发规则。业务流量不经过 Center。

**[使用文档](https://olorz996.github.io/netpop/)** · [部署指南](DEPLOY.md) · [1.10.0 正式版](https://github.com/OLOrz996/netpop/releases/tag/v1.10.0) · [更新记录](CHANGELOG.md)

## 快速部署

准备 Linux 主机和 Docker Compose v2。默认开放 Web 端口 8443 和节点端口 9445，先用防火墙限制访问来源。

1. 在空目录保存 [1.10.0 版 compose.yaml](https://olorz996.github.io/netpop/versions/1.10.0/compose.yaml)，也可以复制下方模板，其中包含 Center 和 MySQL 两个服务。
2. 修改顶部 `x-netpop` 的三项设置，保留双引号和 `&` 后的名称，替换引号内完整的 `${...}`。也可保留模板，使用同目录的 [.env 示例](DEPLOY.md#env-示例)。

| 设置 | 填写内容 |
| --- | --- |
| `MYSQL_ROOT_PASSWORD`、`MYSQL_PASSWORD` | 用密码管理器分别生成两个不同的随机十六进制密码，各至少 32 位 |
| `NETPOP_HOST` | 直连填 `192.168.1.10:8443` 这样的地址，使用 HTTPS 443 的反向代理填域名 |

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
    image: olorz/netpop-center:${NETPOP_VERSION:-1.10.0}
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

3. 在部署目录运行以下命令。

```sh
docker compose up -d
docker compose logs -f center
```

核对访问地址和站点证书，打开日志里的 Web 一次性初始化链接，5 分钟内设置管理员密码。按 Ctrl+C 退出日志查看。请勿分享链接或日志。

## 接入第一台 VPS

1. 在 Center 创建站点，配置 [FortiGate 网关](https://olorz996.github.io/netpop/guide/gateway.html#gateway)。已有站点时直接选择它。
2. 打开「节点 → 添加节点」，填写名称和全局唯一的节点 ID，生成接入命令。在目标 VPS 的 root 交互终端中进入可信空目录，执行「复制安装并接入命令」的内容。
3. 等终端提示后再粘贴接入码并按回车。**这一步授权 Center 持续管理本机网络。** 接入码不回显，切勿当作命令执行。首次安装自动准备系统依赖，已有 Agent 会复用。

[独立安装 Agent](DEPLOY.md#安装-agent) · [Agent 直连 IP](DEPLOY.md#agent-直连-ip) · [手动配置 FortiGate](https://olorz996.github.io/netpop/guide/fortigate.html#ike) · [发布服务](https://olorz996.github.io/netpop/guide/service.html#publish)

![Center 站点运行概览，使用界面测试样例数据](assets/overview.png)

心跳仅表示管理连接状态。发布前请验证真实客户端 IP、来源策略、回包路径和断隧道保护。真实公网和 FortiGate 多入口仍需实机验收。

## 已有部署

从 1.0.0 至 1.8.0 正式版升级时，[先备份](DEPLOY.md#备份和恢复)，[升级 Center](DEPLOY.md#更新版本) 后再逐台更新 Agent。保留原配置、身份和数据。原未分配节点在「所有站点」整理，升级不会自动扩大授权。候选版迁移请先阅读部署指南。

[故障排查](https://olorz996.github.io/netpop/operations/troubleshooting.html) · [Docker Hub](https://hub.docker.com/r/olorz/netpop-center)
