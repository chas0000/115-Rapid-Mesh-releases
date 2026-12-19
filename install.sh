#!/usr/bin/env bash
# 115 Rapid Mesh 一键安装 / 升级 / 卸载脚本
#
#   curl -fsSL https://raw.githubusercontent.com/<owner>/115-Rapid-Mesh-releases/main/install.sh | sudo bash
#   sudo bash install.sh [--version v0.1.0] [--port 8080] [--password 密码] [--local 本地tar.gz]
#   sudo bash install.sh --uninstall [--purge]
set -euo pipefail

# 这两个占位符由 scripts/build-release.sh 在打包时替换为实际的 release 仓库与
# 签名公钥；也可用环境变量 RAPID_MESH_RELEASE_REPO 覆盖仓库。
REPO="${RAPID_MESH_RELEASE_REPO:-chas0000/115-Rapid-Mesh-releases}"
LATEST_MANIFEST_URL="https://github.com/${REPO}/releases/latest/download/manifest.json"
PUBKEY_PEM='-----BEGIN PUBLIC KEY-----
MCowBQYDK2VwAyEAPYDR3Gqr/7/kkC6LGz5ZKLcGYAhDnXNsvTTOCvu74BY=
-----END PUBLIC KEY-----'

SERVICE="rapid-mesh"
SERVICE_USER="rapid-mesh"
BIN_DIR="/opt/rapid-mesh"
BIN="${BIN_DIR}/rapid-mesh"
CONF_DIR="/etc/rapid-mesh"
CONF="${CONF_DIR}/config.yaml"
ENV_FILE="${CONF_DIR}/rapid-mesh.env"
DATA_DIR="/var/lib/rapid-mesh"
UNIT="/etc/systemd/system/${SERVICE}.service"

PORT="8080"
LISTEN=""
VERSION=""
LOCAL_TARBALL=""
PASSWORD=""
USERNAME=""
UNINSTALL=0
PURGE=0
YES=0

die() { echo "错误: $*" >&2; exit 1; }
info() { echo "==> $*"; }
warn() { echo "警告: $*" >&2; }

usage() {
  cat <<'EOF'
115 Rapid Mesh 一键安装脚本

用法:
  sudo bash install.sh                      安装最新版本（systemd 服务）
  sudo bash install.sh --version v0.1.0     安装指定版本
  sudo bash install.sh --port 18080         指定监听端口（默认 8080）
  sudo bash install.sh --password 'xxx'     指定管理员初始密码（默认随机生成）
  sudo bash install.sh --local file.tar.gz  使用本地安装包（离线 / 自编译）
  sudo bash install.sh --uninstall          卸载服务与二进制（保留配置和数据）
  sudo bash install.sh --uninstall --purge  连同配置、数据、系统用户一并删除（需 --yes 或交互确认）
  sudo bash install.sh --password '新密码'  已有安装时：重置管理员密码（不影响数据）
  sudo bash install.sh --username 新用户名  设置/修改管理员登录用户名（不影响数据）

安装目录: /opt/rapid-mesh   配置: /etc/rapid-mesh   数据: /var/lib/rapid-mesh
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --version) VERSION="${2:-}"; shift 2 ;;
    --local) LOCAL_TARBALL="${2:-}"; shift 2 ;;
    --port) PORT="${2:-}"; shift 2 ;;
    --listen) LISTEN="${2:-}"; shift 2 ;;
    --password) PASSWORD="${2:-}"; shift 2 ;;
    --username) USERNAME="${2:-}"; shift 2 ;;
    --uninstall) UNINSTALL=1; shift ;;
    --purge) PURGE=1; shift ;;
    --yes) YES=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) die "未知参数: $1（--help 查看用法）" ;;
  esac
done

[[ $EUID -eq 0 ]] || die "请使用 root 运行（sudo bash install.sh）"
command -v systemctl >/dev/null 2>&1 || die "需要 systemd"
if [[ "$REPO" == __* || "$PUBKEY_PEM" == __* ]]; then
  die "这是未渲染的模板脚本，请使用 release 仓库 main 分支的 install.sh，或用 scripts/build-release.sh 生成发布包"
fi

if [[ $UNINSTALL -eq 1 ]]; then
  if [[ $PURGE -eq 1 && $YES -eq 0 ]]; then
    if [[ -t 0 ]]; then
      read -r -p "输入 PURGE 确认删除配置与数据（不可恢复）: " ans
      [[ "$ans" == "PURGE" ]] || die "已取消"
    else
      die "--purge 会删除配置与数据，非交互运行请显式加 --yes"
    fi
  fi
  info "停止并移除 ${SERVICE}"
  systemctl disable --now "$SERVICE" 2>/dev/null || true
  rm -f "$UNIT"
  systemctl daemon-reload 2>/dev/null || true
  rm -rf "$BIN_DIR"
  if [[ $PURGE -eq 1 ]]; then
    rm -rf "$DATA_DIR" "$CONF_DIR"
    userdel "$SERVICE_USER" 2>/dev/null || true
    info "已卸载并清除二进制、配置、数据与系统用户"
  else
    info "已卸载二进制与服务；配置(${CONF_DIR})与数据(${DATA_DIR})已保留（--purge 可一并删除）"
  fi
  exit 0
fi

ensure_cmd() {
  local cmd="$1" pkg="${2:-$1}"
  command -v "$cmd" >/dev/null 2>&1 && return 0
  info "安装依赖 $pkg"
  if command -v apt-get >/dev/null 2>&1; then
    DEBIAN_FRONTEND=noninteractive apt-get update -qq
    DEBIAN_FRONTEND=noninteractive apt-get install -y -qq "$pkg"
  elif command -v dnf >/dev/null 2>&1; then
    dnf install -y -q "$pkg"
  elif command -v yum >/dev/null 2>&1; then
    yum install -y -q "$pkg"
  elif command -v apk >/dev/null 2>&1; then
    apk add --no-cache "$pkg"
  else
    die "缺少 $cmd 且无法自动安装"
  fi
}
ensure_cmd curl curl
ensure_cmd tar tar
ensure_cmd sha256sum coreutils
ensure_cmd python3 python3
ensure_cmd openssl openssl

case "$(uname -m)" in
  x86_64|amd64) ARCH="amd64" ;;
  aarch64|arm64) ARCH="arm64" ;;
  *) die "不支持的架构: $(uname -m)" ;;
esac
ASSET_KEY="linux/${ARCH}"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

if [[ -n "$LOCAL_TARBALL" ]]; then
  [[ -f "$LOCAL_TARBALL" ]] || die "本地安装包不存在: $LOCAL_TARBALL"
  TARBALL="$LOCAL_TARBALL"
  VERSION="${VERSION:-local}"
else
  if [[ -n "$VERSION" ]]; then
    MANIFEST_URL="https://github.com/${REPO}/releases/download/${VERSION}/manifest.json"
  else
    MANIFEST_URL="$LATEST_MANIFEST_URL"
  fi
  info "获取更新清单 ${MANIFEST_URL}"
  curl -fsSL --retry 3 --connect-timeout 15 "$MANIFEST_URL" -o "$TMP/manifest.json" || die "下载更新清单失败"
  curl -fsSL --retry 3 --connect-timeout 15 "$MANIFEST_URL.sig" -o "$TMP/manifest.json.sig" || die "下载清单签名失败"
  if openssl version 2>/dev/null | grep -qE 'OpenSSL (3|4)\.'; then
    printf '%s\n' "$PUBKEY_PEM" > "$TMP/pub.pem"
    base64 -d "$TMP/manifest.json.sig" > "$TMP/manifest.sig.bin" 2>/dev/null || die "签名文件解码失败"
    openssl pkeyutl -verify -pubin -inkey "$TMP/pub.pem" -rawin \
      -in "$TMP/manifest.json" -sigfile "$TMP/manifest.sig.bin" >/dev/null 2>&1 \
      || die "更新清单 Ed25519 签名校验失败"
    info "清单签名校验通过"
  else
    warn "openssl 版本低于 3，跳过签名校验（仅校验 SHA-256）"
  fi
  eval "$(python3 - "$TMP/manifest.json" "$ASSET_KEY" <<'PY'
import json, shlex, sys
m = json.load(open(sys.argv[1]))
a = m.get("assets", {}).get(sys.argv[2])
if not a:
    raise SystemExit("manifest has no asset for " + sys.argv[2])
print("LATEST_VERSION=" + shlex.quote(m["version"]))
print("ASSET_URL=" + shlex.quote(a["url"]))
print("ASSET_SHA=" + shlex.quote(a["sha256"]))
PY
)"
  VERSION="$LATEST_VERSION"
  TARBALL="$TMP/rapid-mesh_${VERSION}_linux_${ARCH}.tar.gz"
  info "下载 rapid-mesh ${VERSION} (${ASSET_KEY})"
  curl -fsSL --retry 3 --connect-timeout 15 -o "$TARBALL" "$ASSET_URL" || die "下载安装包失败"
  echo "${ASSET_SHA}  ${TARBALL}" | sha256sum -c - >/dev/null || die "安装包 SHA-256 校验失败"
  info "安装包 SHA-256 校验通过"
fi

mkdir -p "$TMP/extract"
tar -xzf "$TARBALL" -C "$TMP/extract" rapid-mesh || die "解压安装包失败"
[[ -f "$TMP/extract/rapid-mesh" ]] || die "安装包内缺少 rapid-mesh 可执行文件"

info "停止旧服务（若存在）"
systemctl stop "$SERVICE" 2>/dev/null || true

# 升级/重装前自动备份数据（服务已停止，文件一致）；--purge 也不会删除此目录
BACKUP_ROOT="/var/backups/rapid-mesh"
if [[ -f "${DATA_DIR}/rapidmesh.db" ]]; then
  BK="${BACKUP_ROOT}/pre-install-$(date +%Y%m%d-%H%M%S)"
  install -d -m 0700 "$BK"
  for f in rapidmesh.db rapidmesh.db-wal rapidmesh.db-shm master.key jwt.key; do
    [[ -f "${DATA_DIR}/${f}" ]] && cp -a "${DATA_DIR}/${f}" "${BK}/"
  done
  ls -1dt "${BACKUP_ROOT}"/pre-install-* 2>/dev/null | tail -n +6 | xargs -r rm -rf
  info "升级前已备份数据到 ${BK}（保留最近 5 份）"
fi

id -u "$SERVICE_USER" >/dev/null 2>&1 \
  || useradd --system --no-create-home --home-dir "$DATA_DIR" --shell /usr/sbin/nologin "$SERVICE_USER"
install -d -m 0750 -o "$SERVICE_USER" -g "$SERVICE_USER" "$BIN_DIR" "$DATA_DIR"
install -d -m 0750 -o root -g "$SERVICE_USER" "$CONF_DIR"

install -m 0755 -o "$SERVICE_USER" -g "$SERVICE_USER" "$TMP/extract/rapid-mesh" "${BIN}.new"
mv -f "${BIN}.new" "$BIN"

if [[ ! -f "$CONF" ]]; then
  [[ -n "$LISTEN" ]] || LISTEN=":${PORT}"
  cat > "$CONF" <<EOF
listen: "${LISTEN}"
data_dir: "${DATA_DIR}"
update:
  enabled: true
  auto_apply: false
  check_interval_hours: 12
  source_url: "${LATEST_MANIFEST_URL}"
EOF
  chown root:"$SERVICE_USER" "$CONF"
  chmod 0640 "$CONF"
  info "已生成配置 ${CONF}"
else
  info "保留已有配置 ${CONF}"
  CONF_PORT="$(sed -n 's/^[[:space:]]*listen:[[:space:]]*"\{0,1\}[^:"]*:\([0-9]\+\).*/\1/p' "$CONF" | head -1)"
  [[ -n "$CONF_PORT" ]] && PORT="$CONF_PORT"
fi

CUR_PW=""
CUR_USER=""
if [[ -f "$ENV_FILE" ]]; then
  CUR_PW="$(sed -n 's/^RAPIDMESH_ADMIN_PASSWORD=//p' "$ENV_FILE" | head -1)"
  CUR_USER="$(sed -n 's/^RAPIDMESH_ADMIN_USERNAME=//p' "$ENV_FILE" | head -1)"
fi
NEW_PASSWORD=""
PASSWORD_UPDATED=0
USERNAME_UPDATED=0
if [[ ! -f "$ENV_FILE" ]]; then
  if [[ -z "$PASSWORD" ]]; then
    PASSWORD="$(openssl rand -base64 24 | tr -dc 'A-Za-z0-9' | cut -c1-18)"
  fi
  NEW_PASSWORD="$PASSWORD"
  info "已生成管理员初始密码并写入 ${ENV_FILE}（0600）"
else
  if [[ -n "$PASSWORD" ]]; then
    PASSWORD_UPDATED=1
  else
    PASSWORD="$CUR_PW"
  fi
  if [[ -n "$USERNAME" ]]; then
    USERNAME_UPDATED=1
  else
    USERNAME="$CUR_USER"
  fi
fi
{
  printf 'RAPIDMESH_ADMIN_PASSWORD=%s\n' "$PASSWORD"
  if [[ -n "$USERNAME" ]]; then
    printf 'RAPIDMESH_ADMIN_USERNAME=%s\n' "$USERNAME"
  fi
} > "$ENV_FILE"
chmod 0600 "$ENV_FILE"

if [[ "$PASSWORD_UPDATED" -eq 1 || "$USERNAME_UPDATED" -eq 1 ]]; then
  info "更新管理员账号（不影响数据）"
  RESET_ARGS=(-config "$CONF")
  if [[ "$USERNAME_UPDATED" -eq 1 ]]; then
    RESET_ARGS+=(-reset-username "$USERNAME")
  fi
  if [[ "$PASSWORD_UPDATED" -eq 1 ]]; then
    RESET_ARGS+=(-reset-password "$PASSWORD")
  fi
  if command -v runuser >/dev/null 2>&1; then
    runuser -u "$SERVICE_USER" -- "${BIN}" "${RESET_ARGS[@]}" >/dev/null \
      || die "更新管理员账号失败（用户名最多 64 字符，密码至少 8 位）"
  else
    su -s /bin/sh "$SERVICE_USER" -c "$(printf '%q ' "${BIN}" "${RESET_ARGS[@]}")" >/dev/null \
      || die "更新管理员账号失败（用户名最多 64 字符，密码至少 8 位）"
  fi
fi

cat > "$UNIT" <<EOF
[Unit]
Description=115 Rapid Mesh (federated 115 rapid-transfer service)
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
User=${SERVICE_USER}
Group=${SERVICE_USER}
WorkingDirectory=${DATA_DIR}
ExecStart=${BIN} -config ${CONF}
EnvironmentFile=-${ENV_FILE}
Restart=on-failure
RestartSec=3
NoNewPrivileges=true
ProtectSystem=strict
ProtectHome=true
PrivateTmp=true
ReadWritePaths=${BIN_DIR} ${DATA_DIR}

[Install]
WantedBy=multi-user.target
EOF
chmod 0644 "$UNIT"
systemctl daemon-reload
systemctl enable "$SERVICE" >/dev/null 2>&1 || true
systemctl restart "$SERVICE"

info "等待服务就绪"
HEALTH=""
for _ in $(seq 1 30); do
  if HEALTH="$(curl -fsS "http://127.0.0.1:${PORT}/healthz" 2>/dev/null)"; then
    break
  fi
  HEALTH=""
  sleep 0.5
done
if [[ -z "$HEALTH" ]]; then
  echo "--- systemctl status ---" >&2
  systemctl status "$SERVICE" --no-pager -l >&2 || true
  echo "--- journalctl (last 30) ---" >&2
  journalctl -u "$SERVICE" -n 30 --no-pager >&2 || true
  die "服务启动失败"
fi

VER="$(python3 -c 'import json,sys; print(json.load(sys.stdin).get("version",""))' <<<"$HEALTH")"
LAN_IP="$(hostname -I 2>/dev/null | awk '{print $1}')"

echo
echo "115 Rapid Mesh ${VER} 安装完成"
echo "  访问地址: http://${LAN_IP:-127.0.0.1}:${PORT}/"
echo "  管理员:   ${USERNAME:-admin}"
if [[ -n "$NEW_PASSWORD" ]]; then
  echo "  初始密码: ${NEW_PASSWORD}"
  echo "            （仅首次显示，同时保存在 ${ENV_FILE}）"
elif [[ "$PASSWORD_UPDATED" -eq 1 ]]; then
  echo "  管理员密码: 已重置为本次 --password 指定的密码"
else
  echo "  初始密码: 沿用已有（${ENV_FILE}，首次安装时生成）"
fi
echo "  数据保留: 重装/升级不会清空 ${DATA_DIR}；升级前自动备份到 ${BACKUP_ROOT}/"
echo "  二进制:   ${BIN}"
echo "  配置:     ${CONF}"
echo "  数据:     ${DATA_DIR}"
echo "  服务:     systemctl status|restart|stop ${SERVICE}"
echo "  日志:     journalctl -u ${SERVICE} -f"
echo "  在线更新: 默认只检查并在界面提示；在 ${CONF} 设置 update.auto_apply: true 可自动安装"
