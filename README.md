# 115 Rapid Mesh Releases

Public release artifacts, signed update manifest and one-click installer for **115 Rapid Mesh**.

## 一键安装 / 升级

```bash
curl -fsSL https://raw.githubusercontent.com/chas0000/115-Rapid-Mesh-releases/main/install.sh | sudo bash
```

带参数运行示例（指定端口、管理员初始密码并固定版本）：

```bash
curl -fsSL https://raw.githubusercontent.com/chas0000/115-Rapid-Mesh-releases/main/install.sh | sudo bash -s -- --port 8080 --password 'YourStrongPassword' --version v0.1.2
```

常用参数：

- `--port 8080` 监听端口
- `--password '强密码'` 管理员初始密码（缺省随机生成）
- `--version v0.1.2` 安装指定版本
- `--local rapid-mesh_v0.1.2_linux_amd64.tar.gz` 离线安装
- `--uninstall` / `--uninstall --purge` 卸载（`--purge` 同时删除配置与数据）

安装位置：`/opt/rapid-mesh`、`/etc/rapid-mesh/config.yaml`、`/var/lib/rapid-mesh`，systemd 服务 `rapid-mesh.service`。

## 仓库内容

- `install.sh`：一键安装脚本（本仓库 main 分支根目录，源码副本在主仓库 `scripts/install.sh`）
- `manifest.json` / `manifest.json.sig`：Ed25519 签名的更新清单（Releases 附件，程序 `update.source_url` 读取）
- `rapid-mesh_<version>_linux_{amd64,arm64}.tar.gz`：静态二进制 + `install.sh` + `config.example.yaml`
- `SHA256SUMS`：发布产物校验和

签名私钥不在本仓库中；程序内嵌公钥，更新前同时校验清单签名与安装包 SHA-256。
