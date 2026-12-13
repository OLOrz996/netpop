# NetPoP

[下载 v0.10.0](https://github.com/OLOrz996/netpop/releases/tag/v0.10.0) · [Docker Hub](https://hub.docker.com/r/olorz/netpop-center) · [Center 部署指南](https://github.com/OLOrz996/netpop/blob/HEAD/DEPLOY.md)

NetPoP 通过 Debian VPS 的公网地址发布内网 TCP / UDP 服务。每台 VPS 运行一个 Agent，独立连接站点的 FortiGate。应用继续监听内网地址，FortiGate 和服务端可以按真实客户端 IP 识别访问来源。

```text
公网客户端 → PoP（DNAT）→ IKEv2/IPsec → FortiGate → 内网服务
```

Center 统一管理节点、隧道和服务发布，业务流量不经过 Center。一个内网服务可以选择多个公网入口。

> **预发布版，供部署验证。** 正式放行前请核实真实源地址和每个入口的回程。真实双 PoP 回程与重启恢复仍待实机验收。

## 部署 Center

1. 准备 Linux amd64 或 arm64 主机、Docker Compose v2 和 OpenSSL。
2. 从[预发布附件](https://github.com/OLOrz996/netpop/releases/tag/v0.10.0)下载 `compose.yaml`、`DEPLOY.md` 和 `SHA256SUMS`，逐项核对下载文件。需要远程升级时一并下载 `agent-releases.tar.gz`。
3. 按同版本 `DEPLOY.md` 创建数据库凭据和 TLS 证书，再启动 Compose。Web 和 control 共用 `olorz/netpop-center:0.10.0`，数据保存在 MySQL 8.4。
4. 初始化管理员密码，使用 `admin` 登录。默认地址为 [https://localhost:8443](https://localhost:8443)。

## 接入公网入口

在 Debian VPS 下载对应架构的 `netpop-agent-linux-amd64` 或 `netpop-agent-linux-arm64`，校验后先运行 `init-plan` 检查主机。按照部署指南签发节点证书，再在 Center 设置管理连接。Center 位于 NAT 后时可主动连接 PoP。

在接入向导中选择站点和隧道，按节点指引手动配置 FortiGate。勾选要发布的服务后，先用受限来源进行探测，确认内网服务看到真实客户端 IP，回包经过原隧道和原 PoP。

![Center 全节点概览，使用界面测试样例数据](overview.png)

此仓库提供发行说明与构建物。请下载 Release 附件，GitHub 自动生成的源码归档只包含公开仓库文件。
