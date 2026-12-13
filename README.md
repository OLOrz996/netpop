# NetPoP

[下载 v1.0.0-rc.1](https://github.com/OLOrz996/netpop/releases/tag/v1.0.0-rc.1) · [Docker Hub](https://hub.docker.com/r/olorz/netpop-center) · [Center 部署指南](https://github.com/OLOrz996/netpop/blob/HEAD/DEPLOY.md)

NetPoP 通过 Debian VPS 的公网地址发布内网 TCP / UDP 服务。每台 VPS 运行一个 Agent，独立连接站点的 FortiGate。应用继续监听内网地址，入站只做目标地址转换，设计目标是让 FortiGate 和服务端看到真实客户端 IP。

```text
公网客户端 → PoP（DNAT）→ IKEv2/IPsec → FortiGate → 内网服务
```

Center 统一管理节点、隧道和服务发布，业务流量不经过 Center。一个内网服务可以选择多个公网入口。

> **1.0.0-rc.1 是候选版，供全新安装和部署验证。** 请使用同版 Center 与 Agent 和独立空数据库。本版不提供旧库迁移。真实公网接入、FortiGate 单入口与多入口回程、故障关闭和主机重启恢复仍待实机验收。

## 本版重点

- 在同一页面管理服务的多个公网入口，按节点查看部署、预检和验证进度。
- 管理通道自动续签控制证书，过期或丢失密钥的 Agent 需要重新配对。
- Center 可触发单节点或批量升级，Agent 从官方 GitHub Releases 下载并独立验签。
- 可配置入口检测和告警，在 Center 主机加密备份数据库并演练还原。

## 部署 Center

1. 准备 Linux amd64 或 arm64 主机、Docker Compose v2 和 OpenSSL。
2. 从[预发布附件](https://github.com/OLOrz996/netpop/releases/tag/v1.0.0-rc.1)下载 `compose.yaml`、`install.sh`、`pair.sh`、`backup.sh`、`DEPLOY.md` 和 `SHA256SUMS`。按同版指南核对校验清单和文件。
3. 使用本次下载的同版本 `DEPLOY.md` 初始化数据库凭据、Web 证书和控制身份，再启动 Compose。Web 和 control 共用 `olorz/netpop-center:1.0.0-rc.1`，数据保存在 MySQL 8.4。
4. 初始化管理员密码，使用 `admin` 登录。默认地址为 [https://localhost:8443](https://localhost:8443)。

## 接入公网入口

在 Debian VPS 下载对应架构的 `netpop-agent-linux-amd64` 或 `netpop-agent-linux-arm64`，校验后先运行 `init-plan` 检查主机。按同版 `DEPLOY.md` 用 `setup` 和 `pair.sh` 完成配对，在节点核对本机变更计划并确认安装，再在 Center 设置管理连接。Center 位于 NAT 后时可主动连接 PoP。

在接入向导中选择站点和隧道，按节点指引手动配置 FortiGate。勾选要发布的服务后，先用受限来源进行探测，确认内网服务看到真实客户端 IP，回包经过原隧道和原 PoP。

![Center 运行概览，使用界面测试样例数据](overview.png)

截图中的节点、版本号和地址均为样例，实际版本以同版发行附件为准。

此仓库提供发行说明与构建物。请下载 Release 附件，GitHub 自动生成的源码归档只包含公开仓库文件。
