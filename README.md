# 115 Rapid Mesh Releases

Public release artifacts, signed update manifest and one-click installer for **115 Rapid Mesh**.

## 一键安装 / 升级

```bash
curl -fsSL https://raw.githubusercontent.com/chas0000/115-Rapid-Mesh-releases/main/install.sh | sudo bash
```

带参数运行示例（指定端口、管理员账号密码并固定版本）：

```bash
curl -fsSL https://raw.githubusercontent.com/chas0000/115-Rapid-Mesh-releases/main/install.sh | sudo bash -s -- --port 8080 --username ops --password 'YourStrongPassword' --version v0.1.7
```

### install.sh 参数

| 参数 | 说明 |
|---|---|
| `--version vX.Y.Z` | 安装指定版本，缺省为最新 release |
| `--local <tar.gz>` | 使用本地安装包离线安装（`--version` 仅作标签） |
| `--port <端口>` | 监听端口，默认 `8080`（首次安装写入配置） |
| `--listen <地址>` | 监听地址，如 `127.0.0.1:8080`（优先于 `--port`） |
| `--password '<密码>'` | 首次安装：设置管理员初始密码（缺省随机生成）；已有安装：重置管理员密码（不动数据，至少 8 位） |
| `--username <用户名>` | 首次安装：设置管理员用户名；已有安装：修改登录用户名（不动数据，最多 64 字符） |
| `--uninstall` | 卸载服务与二进制，保留配置与数据 |
| `--purge` | 配合 `--uninstall` 删除配置、数据与系统用户；需交互输入 `PURGE` 或加 `--yes` |
| `--yes` | 非交互确认 `--purge` |
| `-h`, `--help` | 显示帮助 |

安装位置：二进制 `/opt/rapid-mesh/rapid-mesh`、配置 `/etc/rapid-mesh/config.yaml`、环境变量文件 `/etc/rapid-mesh/rapid-mesh.env`（0600）、数据 `/var/lib/rapid-mesh`、systemd 服务 `rapid-mesh.service`。

重装/升级只替换二进制，不会清空数据；升级前自动备份到 `/var/backups/rapid-mesh/pre-install-<时间>/`（保留最近 5 份）。

## 命令行参数（rapid-mesh）

| 参数 | 说明 |
|---|---|
| `-config <path>` | 配置文件路径，默认 `config.yaml` |
| `-listen <addr>` | 临时覆盖配置里的 `listen` |
| `-version` | 打印版本、commit、构建时间后退出 |
| `-reset-password '<密码>'` | 重置管理员密码（至少 8 位）后退出，不动其他数据 |
| `-reset-username <用户名>` | 修改管理员登录用户名（最多 64 字符）后退出，不动其他数据 |

`-reset-username` 与 `-reset-password` 可同时传入：

```bash
sudo runuser -u rapid-mesh -- /opt/rapid-mesh/rapid-mesh -config /etc/rapid-mesh/config.yaml -reset-username ops -reset-password 'NewStrongPass'
sudo systemctl restart rapid-mesh
```

## 配置文件（config.yaml）

配置优先级：默认值 < `config.yaml` < 环境变量。systemd 安装默认配置文件：

```yaml
listen: ":8080"
data_dir: "/var/lib/rapid-mesh"
update:
  enabled: true
  auto_apply: false
  check_interval_hours: 12
  source_url: "https://github.com/chas0000/115-Rapid-Mesh-releases/releases/latest/download/manifest.json"
```

### 基础

| 字段 | 默认值 | 说明 |
|---|---|---|
| `listen` | `":8080"` | HTTP 监听地址 |
| `data_dir` | `"./data"`（安装脚本写入 `/var/lib/rapid-mesh`） | 数据目录（SQLite、master.key、jwt.key、备份） |
| `master_key` | 空 | 32 字节或 64 位 hex 主密钥；空则自动生成 `<data_dir>/master.key`（0600） |

### admin

| 字段 | 默认值 | 说明 |
|---|---|---|
| `admin.username` | `"admin"` | 管理员用户名（首次初始化 / 种子用；改已有用户名用 `-reset-username`） |
| `admin.cookie_secure` | `false` | `true` 时会话 Cookie 仅 HTTPS 发送 |
| `admin.trust_proxy` | `false` | 信任反向代理的 X-Forwarded-For（默认关闭，防止登录限流被绕过） |
| `admin.jwt_secret` | 空 | JWT 签名密钥；空则自动生成 `<data_dir>/jwt.key` |
| `admin.cookie_prefix` | 空 | Cookie 前缀；空则按监听端口生成 `rm_<port>`，同机多实例隔离 |

### driver（115 授权）

| 字段 | 默认值 | 说明 |
|---|---|---|
| `driver.default` | `"legacy"` | 新建授权默认适配器：`legacy` 或 `openapi` |
| `driver.legacy.login_app` | `"tv"` | 扫码终端：`tv` / `web` / `android` / `ios` / `alipaymini` / `wechatmini` / `qandroid` |
| `driver.legacy.user_agent` | 空 | 自定义 UA（空用默认） |
| `driver.legacy.proxy` | 空 | legacy 请求代理，如 `http://127.0.0.1:7890` |
| `driver.openapi.client_id` | 空 | 开放平台 AppID |
| `driver.openapi.client_secret` | 空 | 开放平台 AppSecret |
| `driver.openapi.redirect_uri` | 空 | OAuth 回调地址 |
| `driver.openapi.auth_mode` | `"pkce"` | 授权模式 |
| `driver.openapi.api_base` | `"https://proapi.115.com"` | OpenAPI 地址 |
| `driver.openapi.auth_base` | `"https://passportapi.115.com"` | 授权地址 |
| `driver.openapi.qr_base` | `"https://qrcodeapi.115.com"` | 扫码地址 |

### federation（联邦）

| 字段 | 默认值 | 说明 |
|---|---|---|
| `federation.base_url` | 空（示例 `https://mesh.example.com`） | 本节点对外可访问地址 |
| `federation.time_window_seconds` | `60` | 联邦签名时间窗（秒） |
| `federation.max_range_bytes` | `1048576` | 单次区间哈希最大字节数（1 MiB） |
| `federation.max_sync_page` | `1000` | 同步分页上限（1–5000） |
| `federation.request_timeout_seconds` | `20` | 联邦请求超时（秒） |

### rate（流控 / 夜间窗）

| 字段 | 默认值 | 说明 |
|---|---|---|
| `rate.read_qps` | `2` | 全局读 QPS（列目录 / 搜索 / 路径解析），≤0 回落 1 |
| `rate.write_qps` | `1` | 全局写 QPS（秒传写入），≤0 回落 1 |
| `rate.burst` | `4` | 突发桶大小，≤0 回落 2 |
| `rate.hourly_write_cap` | `200` | 每小时写入上限 |
| `rate.night_start` | `"01:00"` | 静默时间窗开始 |
| `rate.night_end` | `"07:00"` | 静默时间窗结束 |
| `rate.jitter` | `0.2` | 请求抖动系数（0–1） |

### scan（扫描）

| 字段 | 默认值 | 说明 |
|---|---|---|
| `scan.concurrency` | `2` | 目录遍历并发（1–8，仍受全局读 QPS 约束） |
| `scan.write_batch_size` | `500` | 每事务写入行数 |

### web

| 字段 | 默认值 | 说明 |
|---|---|---|
| `web.title` | `"115 Rapid Mesh"` | 页面标题 |

### update（在线更新）

| 字段 | 默认值 | 说明 |
|---|---|---|
| `update.enabled` | `true` | 是否启用更新检查（未配置 `source_url` 时实际不启用） |
| `update.source_url` | 发布构建注入 | 签名清单地址（`.../releases/latest/download/manifest.json`）；上游默认空 |
| `update.public_key` | 发布构建注入 | Ed25519 签名公钥（base64）；上游默认空，可在此覆盖 |
| `update.auto_apply` | `false` | `false` 仅界面提示；`true` 自动下载、校验、备份、替换并重启 |
| `update.check_interval_hours` | `12` | 检查间隔小时（1–168） |
| `update.allow_prerelease` | `false` | 是否接受预发布版本 |
| `update.backup_keep` | `5` | 更新前数据库备份保留份数（1–50） |
| `update.idle_wait_seconds` | `120` | 更新前等待运行中任务结束的最长秒数（0–3600） |

## 环境变量

| 环境变量 | 说明 |
|---|---|
| `RAPIDMESH_LISTEN` | 覆盖 `listen` |
| `RAPIDMESH_DATA_DIR` | 覆盖 `data_dir` |
| `RAPIDMESH_MASTER_KEY` | 覆盖 `master_key` |
| `RAPIDMESH_ADMIN_USERNAME` | 覆盖 `admin.username`（首次种子 / 安装脚本写入） |
| `RAPIDMESH_ADMIN_PASSWORD` | 仅在还没有管理员时用于创建初始管理员；安装脚本写入 `rapid-mesh.env` |
| `RAPIDMESH_JWT_SECRET` | 覆盖 `admin.jwt_secret` |
| `RAPIDMESH_COOKIE_PREFIX` | 覆盖 `admin.cookie_prefix` |
| `RAPIDMESH_COOKIE_SECURE` | `1` / `true` 开启 Cookie 仅 HTTPS |
| `RAPIDMESH_DRIVER_DEFAULT` | `legacy` 或 `openapi` |
| `RAPIDMESH_OPENAPI_CLIENT_ID` / `RAPIDMESH_OPENAPI_CLIENT_SECRET` | OpenAPI 凭据 |
| `RAPIDMESH_FEDERATION_BASE_URL` | 覆盖 `federation.base_url` |
| `RAPIDMESH_ALLOW_PRIVATE_PEERS` | `1` 时允许局域网 / 回环地址作为 Peer（测试用） |
| `RAPIDMESH_FED_DEBUG` | `1` 时联邦错误响应附带调试信息 |
| `RAPIDMESH_UPDATE_ENABLED` | `1` / `true` 开启更新检查 |
| `RAPIDMESH_UPDATE_AUTO_APPLY` | `1` / `true` 开启自动更新 |
| `RAPIDMESH_UPDATE_SOURCE_URL` | 覆盖 `update.source_url` |
| `RAPIDMESH_UPDATE_CHECK_INTERVAL_HOURS` | 覆盖检查间隔（小时） |

## Web 端热生效设置（无需重启）

Web 管理端「系统与流控」保存后立即生效并持久化在数据库 settings 表：

- 全局流控：读 QPS、写 QPS、Burst、每小时写入上限、夜间时间窗起止、抖动系数
- 自动化：自动扫描开关与间隔（1–1440 分钟）、自动探活开关与间隔（30–86400 秒）
- 节点身份：本节点名称（最多 40 字符）
- 跨网中转（115Relay）：启用开关、中转地址、节点 ID、节点密钥；支持一键注册 / 粘贴连接串
- 版本与在线更新：立即检查更新、立即更新到新版本（需 `update.source_url` 已配置）

## 仓库内容

- `install.sh`：一键安装脚本（本仓库 main 分支根目录，源码副本在主仓库 `scripts/install.sh`）
- `manifest.json` / `manifest.json.sig`：Ed25519 签名的更新清单（Releases 附件，程序 `update.source_url` 读取）
- `rapid-mesh_<version>_linux_{amd64,arm64}.tar.gz`：静态二进制 + `install.sh` + `config.example.yaml`
- `SHA256SUMS`：发布产物校验和

签名私钥不在本仓库中；程序内嵌公钥，更新前同时校验清单签名与安装包 SHA-256。
