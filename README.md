# NetPoP

用 Debian VPS 的公网地址发布内网 TCP / UDP 服务。Center 统一管理多个站点，Agent 在每台 VPS 上维护 IPsec 隧道和转发规则。业务流量不经过 Center。

**[使用文档](https://olorz996.github.io/netpop/)** · [部署指南](DEPLOY.md) · [1.23.17 正式版](https://github.com/OLOrz996/netpop/releases/tag/v1.23.17) · [更新记录](CHANGELOG.md)

1.23.17 将「节点遥测与入口检测」迁入节点详情页签（进入自动加载），移除概览顶栏重复的发布按钮，固定节点表时间戳宽度防抖动，并修正运维批量任务状态与归档逻辑。选定站点后，依次配置节点、隧道与服务即可将内网 TCP / UDP 目标发布到一台或多台 VPS。

## 快速部署

准备 Linux 主机和 Docker Compose v2。默认开放 Web 端口 8443 和节点端口 9445，先用防火墙限制访问来源。

1. 在空目录保存 [1.23.17 版 compose.yaml](https://olorz996.github.io/netpop/versions/1.23.17/compose.yaml)，也可以复制下方模板，其中包含 Center 和 MySQL 两个服务。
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
    image: olorz/netpop-center:${NETPOP_VERSION:-1.23.17}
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

Agent 默认向 [ipify](https://www.ipify.org/) 查询公网出口。若要禁止外部探测，请先[单独安装 Agent](DEPLOY.md#安装-agent)，在接入或升级前将 `/etc/netpop/public-ipv4-mode` 写为 `local` 或 `off`。

1. 在「站点范围 → 管理全部站点」创建或选用站点。
2. 在「节点」添加 VPS（填写名称与唯一节点 ID，如 `HK-01`），在目标 VPS 的 root 终端执行安装命令，**等终端提示后再粘贴接入码回车**（不回显，此步授权 Center 托管本机网络）。
3. 看到「管理连接已建立」后，在「隧道与网关」点击「新增网关」，填写 [FortiGate 网关](https://olorz996.github.io/netpop/guide/gateway.html#networks)及可发布内网网段与出接口（最多 32 段）。
4. 逐台点击「配置隧道 → FortiGate 指南」，按 [FortiOS 7.4.8 中文表单](https://olorz996.github.io/netpop/guide/fortigate.html#web)手工配置对端，再点「部署与验证」确认握手和选择器。

## 发布到一个或多个公网入口

新版托管节点可在固定网段内[在线更新服务](https://olorz996.github.io/netpop/guide/service.html#switch)，无需登录 VPS。

1. 在「服务与入口」点击「发布服务」，填写内网目标、协议、端口和允许来源（建议先仅允许测试客户端），勾选已验证节点；按需在「单独设置」覆盖单台端口或来源。
2. 核对影响后点「保存并部署」。
3. 按[发布和验证步骤](DEPLOY.md#发布和验证)逐台确认发布（默认自主验证无需限时探测，也保留严格验证路径）。

[独立安装 Agent](DEPLOY.md#安装-agent) · [Agent 直连 IP](DEPLOY.md#agent-直连-ip) · [手动配置 FortiGate](https://olorz996.github.io/netpop/guide/fortigate.html#ike) · [发布服务](https://olorz996.github.io/netpop/guide/service.html#publish)

![Center 站点概览与端到端链路拓扑，使用界面测试样例数据](assets/overview.png)

上图使用模拟数据。转发授权与入口检测结果分开显示；心跳、握手或单个端口通过均不能证明所有入口可达。

## 已有部署

从 1.0.0 至 1.23.15 正式版升级时，[先备份](DEPLOY.md#备份和恢复)，再[升级 Center](DEPLOY.md#更新版本) 并刷新浏览器，确认旧节点心跳后按需逐台更新 Agent。保留原配置、身份、数据和授权，无需重新配对。

[故障排查](https://olorz996.github.io/netpop/operations/troubleshooting.html) · [Docker Hub](https://hub.docker.com/r/olorz/netpop-center)
