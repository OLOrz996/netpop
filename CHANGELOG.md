# NetPoP 更新记录

## 1.0.0-rc.4

本候选版面向全新安装。升级前请保留原部署和完整备份，不要直接复用旧版数据库。安装与恢复方法见[部署指南](DEPLOY.md)。

- Center 与 MySQL 通过一份 Compose 文件部署。管理页和 Agent 通道分别默认监听所有 IPv4 地址的 TCP 8443 和 9445，部署前请通过防火墙限制来源。管理页保留 HTTPS 与登录验证。
- Agent 可以先单独安装，在准备好节点后通过接入命令或本地配置连接 Center。在线注册和双向认证管理共用 TCP 9445。
- Center 可以自动续签内置 Web 证书，管理页面支持加密备份与校验。恢复需另行保管私钥并使用新的空实例。
- [公开仓库](https://github.com/OLOrz996/netpop)提供部署文件、安装脚本与发行公钥。发行附件包括两种 Linux 架构的 Agent、包含两项独立签名的 `manifest.json` 和 `SHA256SUMS`。

本地与隔离测试不代表实际公网及 FortiGate 多入口回程已通过验收。

## 1.0.0-rc.3

Center 与 MySQL 采用双容器部署。使用此版本时请查阅[同版发行说明及附件](https://github.com/OLOrz996/netpop/releases/tag/v1.0.0-rc.3)。
