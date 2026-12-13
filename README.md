# NetPoP

用一台或多台 Debian VPS 的公网地址发布内网 TCP / UDP 服务。Center 提供管理页面，VPS 上的 Agent 负责隧道和转发，业务流量不经过 Center。

## 快速部署

下文适用于 [1.0.0-rc.4 预发布版](https://github.com/OLOrz996/netpop/releases/tag/v1.0.0-rc.4) 的全新安装。请等官方主分支、发行附件和镜像均更新至同版后再使用。

1. 在装有 Docker Compose v2 的 Linux 主机上新建空目录。下载 [compose.yaml](https://raw.githubusercontent.com/OLOrz996/netpop/main/compose.yaml)，按[部署指南](DEPLOY.md#安装-center)核对摘要。
2. 在同一目录创建仅自己可读的 `.env`，替换两个独立随机密码和服务器实际 IP 或域名。远程访问地址须与证书匹配，VPS 也应能访问该地址。

```dotenv
MYSQL_ROOT_PASSWORD=替换为随机密码
MYSQL_PASSWORD=替换为另一个随机密码
NETPOP_HOST=192.168.1.10
```

3. **管理页 8443 和 Agent 端口 9445 默认监听所有 IPv4 网卡**。启动前用防火墙限制可信来源。管理页可置于 WAF 后并禁止绕过。然后执行以下命令。

```sh
docker compose up -d
docker compose logs -f center
```

4. 打开日志中最新的一次性初始化链接，核对站点证书 SHA-256 指纹，在 5 分钟内设置管理员密码。按 Ctrl+C 退出日志查看，服务继续运行。请勿分享链接或日志。

## 接入第一台 VPS

在「节点管理 → 添加节点」选择「配置接入」，生成命令。已装 Agent 可直接复制接入命令，新 VPS 可选择安装并接入。命令仅限目标 VPS 的 root 交互式 Bash，包含短时凭据，可能保留在历史记录中。共享终端请使用[分步接入](DEPLOY.md#接入-center)。

也可[只安装 Agent 并注册服务](DEPLOY.md#安装-agent)，稍后再连接。看到心跳只代表管理连接正常。

[备份和恢复](DEPLOY.md#备份和恢复) · [更新版本](DEPLOY.md#更新版本) · [启动排查](DEPLOY.md#启动排查)

## 发布内网服务前

请按向导手动配置 FortiGate，并验证真实客户端 IP、访问策略和回包路径。真实公网、FortiGate 多入口和故障恢复仍须实机验证。

![Center 运行概览，使用界面测试样例数据](assets/overview.png)

[完整部署指南](DEPLOY.md) · [Docker Hub](https://hub.docker.com/r/olorz/netpop-center)

主分支提供文档与安装文件，发行页提供 Agent、签名清单和 SHA256SUMS。
