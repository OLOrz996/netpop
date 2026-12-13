# NetPoP

[下载 v1.0.0-rc.3](https://github.com/OLOrz996/netpop/releases/tag/v1.0.0-rc.3) · [Docker Hub](https://hub.docker.com/r/olorz/netpop-center) · [Center 部署指南](https://github.com/OLOrz996/netpop/blob/HEAD/DEPLOY.md)

NetPoP 通过 Debian VPS 的公网地址发布内网 TCP / UDP 服务。每台 VPS 运行一个 Agent，独立连接站点的 FortiGate。应用继续监听内网地址，入站只做目标地址转换，设计目标是让 FortiGate 和服务端看到真实客户端 IP。

```text
公网客户端 → PoP（DNAT）→ IKEv2/IPsec → FortiGate → 内网服务
```

Center 统一管理节点、隧道和服务发布，业务流量不经过 Center。一个内网服务可以选择多个公网入口。

> **1.0.0-rc.3 是候选版，供全新安装和部署验证。** 请使用同版 Center 与 Agent 和独立空数据库。RC.2 使用 Docker 命名卷，本版不自动迁移。已有安装请保留原模板和数据路径。真实公网接入、FortiGate 单入口与多入口回程、故障关闭和主机重启恢复仍待实机验收。

## 本版重点

- 在同一页面管理服务的多个公网入口，按节点查看部署、预检和验证进度。
- 管理通道自动续签控制证书，过期或丢失密钥的 Agent 需要重新配对。
- Center 可触发单节点或批量升级，Agent 从官方 GitHub Releases 下载并独立验签。
- 可配置入口检测和告警，在 Center 主机加密备份数据库并演练还原。

## 只用 Docker Compose 启动

准备 Linux amd64 或 arm64、Docker 和 Compose v2。下载并核对[同版附件](https://github.com/OLOrz996/netpop/releases/tag/v1.0.0-rc.3)里的 **`compose.quick.yaml`**，另存为全新目录中的 `compose.yaml`。默认使用 `olorz/netpop-center:1.0.0-rc.3` 与 MySQL 8.4。首次启动只创建 `center` 和 `mysql` 两个容器。初始化由 Center 自动完成。两种安装方式都默认使用部署目录下的 `./data`。需要自定义时，首次启动前在同目录的 `.env` 中写入 `NETPOP_DATA_DIR=/srv/netpop-data`，使用独立空目录。远程访问或在线注册前请按[部署指南](DEPLOY.md)设置地址。

```sh
docker compose up -d
docker compose logs center
```

启动后，Center 日志会显示管理地址和站点证书 SHA-256 指纹。若管理员密码尚未设置，还会显示一份 **5 分钟有效** 的一次性凭据。请限制日志访问，避免转发凭据。打开管理地址（默认 [https://localhost:8443](https://localhost:8443)）。浏览器提示证书不受信任时，须先在证书详情中核对站点指纹、地址与有效期。确认一致且浏览器允许继续时，再输入凭据并立即设置管理员密码。指纹不符时停止访问。

尚未设密时，每次启动 Center 都会生成新凭据。过期时执行 `docker compose restart center`，再用 `docker compose logs center` 查看最新凭据。设密后不再签发，旧日志仍可能保留失效凭据原文。默认仅监听本机。请备份部署配置和完整数据目录，首次启动后不要直接改动目录设置。浏览器不允许继续时请参阅[可选信任设置](DEPLOY.md#可选的浏览器信任设置)。

## 接入 PoP

在 Center 添加节点，选择连接方向。注册端可达时，复制页面上的安装命令，在 Debian VPS 的 root 终端运行，按提示单独粘贴一次性配对凭据。若注册端不可达，使用[离线配对](DEPLOY.md#离线配对)。首次主机变更由本人核对计划并确认。

按节点指引手动配置 FortiGate。使用受限来源探测，确认内网服务看到真实客户端 IP、回包经过原隧道和原 PoP，再启用服务。

![Center 运行概览，使用界面测试样例数据](overview.png)

截图中的节点、版本号和地址均为样例，实际版本以同版发行附件为准。

此仓库提供发行说明与构建物。请下载 Release 附件，GitHub 自动生成的源码归档只包含公开仓库文件。
