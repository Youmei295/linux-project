#!/usr/bin/env bash
# Deploy app + Nginx config an toàn.
# B2: hỗ trợ --dry-run. B3 dùng bản thật + rollback.
#
# Dùng: sudo ./deploy.sh [--dry-run] [--help]

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "${SCRIPT_DIR}/../.." && pwd)"
COMMON_LIB="${COMMON_LIB:-${SCRIPT_DIR}/../lib/common.sh}"
# shellcheck source=/dev/null
source "${COMMON_LIB}"
setup_traps

APP_SRC="${APP_SRC:-${REPO_ROOT}/app}"
WEB_SRC="${WEB_SRC:-${REPO_ROOT}/web/nginx}"
STATIC_SRC="${STATIC_SRC:-${REPO_ROOT}/web/static/status}"
APP_DEST="${APP_DEST:-/opt/notes-app/current}"
WEB_DEST="${WEB_DEST:-/etc/nginx}"
STATIC_DEST="${STATIC_DEST:-/var/www/status}"
SERVICE="${SERVICE:-notes-app}"
HEALTH_URL="${HEALTH_URL:-http://127.0.0.1:8000/healthz}"
BACKUP_ROOT="${BACKUP_ROOT:-/var/backups/notes/deploy}"

dry_run=false
DEPLOY_BACKUP=""

usage() {
  cat <<'EOF'
Deploy Notes app + Nginx config

Dùng:
  deploy.sh --dry-run    Chỉ kiểm tra và in kế hoạch
  deploy.sh              Deploy thật, tự rollback nếu lỗi
  deploy.sh --help       Trợ giúp

Biến môi trường:
  APP_SRC, WEB_SRC, STATIC_SRC
  APP_DEST, WEB_DEST, STATIC_DEST
  SERVICE, HEALTH_URL, BACKUP_ROOT
EOF
}

while (($#)); do
  case "$1" in
    --dry-run) dry_run=true; shift ;;
    -h|--help) usage; exit 0 ;;
    *) die "Tham số không hợp lệ: $1 (xem --help)" ;;
  esac
done

[[ -d "$APP_SRC" ]] || die "Không thấy APP_SRC: $APP_SRC"
[[ -d "$WEB_SRC" ]] || die "Không thấy WEB_SRC: $WEB_SRC"
[[ -d "$STATIC_SRC" ]] || die "Không thấy STATIC_SRC: $STATIC_SRC"

print_plan() {
  cat <<EOF
Kế hoạch deploy:
  App:     $APP_SRC -> $APP_DEST
  Nginx:   $WEB_SRC -> $WEB_DEST
  Static:  $STATIC_SRC -> $STATIC_DEST
  Service: $SERVICE
  Health:  $HEALTH_URL
  Dry-run: $dry_run
EOF
}

backup_current() {
  local stamp
  stamp="$(date +%Y%m%d-%H%M%S)"
  DEPLOY_BACKUP="${BACKUP_ROOT}/${stamp}"
  install -d -m 0750 "$DEPLOY_BACKUP"

  if [[ -d "$APP_DEST" ]]; then
    cp -a -- "$APP_DEST" "$DEPLOY_BACKUP/app"
  fi
  if [[ -d "$WEB_DEST/sites-available" ]]; then
    cp -a -- "$WEB_DEST/sites-available" "$DEPLOY_BACKUP/nginx-sites"
  fi
  if [[ -f "$WEB_DEST/nginx.conf" ]]; then
    cp -a -- "$WEB_DEST/nginx.conf" "$DEPLOY_BACKUP/nginx.conf"
  fi
  if [[ -d "$STATIC_DEST" ]]; then
    cp -a -- "$STATIC_DEST" "$DEPLOY_BACKUP/static"
  fi
  info "Backup hiện tại: $DEPLOY_BACKUP"
}

rollback() {
  warn "Deploy lỗi, bắt đầu rollback từ $DEPLOY_BACKUP"
  [[ -n "$DEPLOY_BACKUP" && -d "$DEPLOY_BACKUP" ]] || die "Không có backup để rollback"

  if [[ -d "$DEPLOY_BACKUP/app" ]]; then
    install -d "$APP_DEST"
    rsync -a --delete "$DEPLOY_BACKUP/app/" "$APP_DEST/"
  fi

  if [[ -d "$DEPLOY_BACKUP/nginx-sites" ]]; then
    install -d "$WEB_DEST/sites-available"
    rsync -a --delete "$DEPLOY_BACKUP/nginx-sites/" "$WEB_DEST/sites-available/"
  fi

  if [[ -f "$DEPLOY_BACKUP/nginx.conf" ]]; then
    install -m 0644 "$DEPLOY_BACKUP/nginx.conf" "$WEB_DEST/nginx.conf"
  fi

  if [[ -d "$DEPLOY_BACKUP/static" ]]; then
    install -d "$STATIC_DEST"
    rsync -a --delete "$DEPLOY_BACKUP/static/" "$STATIC_DEST/"
  fi

  nginx -t || die "Rollback tạo cấu hình Nginx lỗi"
  systemctl reload nginx || true
  systemctl restart "$SERVICE" || true
  warn "Rollback hoàn tất"
}

deploy() {
  require_root
  require_cmd rsync
  require_cmd nginx
  require_cmd systemctl
  require_cmd curl

  [[ -s "$WEB_SRC/nginx.conf" ]] \
    || die "WEB_SRC/nginx.conf rỗng; cần cấu hình M2 trước khi deploy thật"

  backup_current

  if ! install -d -o app -g app "$APP_DEST" 2>/dev/null; then
    install -d "$APP_DEST"
  fi
  rsync -a --delete \
    --exclude '.git' \
    --exclude 'node_modules' \
    --exclude '__pycache__' \
    --exclude '.venv' \
    "$APP_SRC/" "$APP_DEST/"

  if id app >/dev/null 2>&1; then
    chown -R app:app "$APP_DEST"
  fi

  install -d "$WEB_DEST/sites-available" "$WEB_DEST/snippets"
  install -m 0644 "$WEB_SRC/nginx.conf" "$WEB_DEST/nginx.conf"
  rsync -a --delete "$WEB_SRC/sites-available/" "$WEB_DEST/sites-available/"
  rsync -a --delete "$WEB_SRC/snippets/" "$WEB_DEST/snippets/"

  install -d "$STATIC_DEST"
  rsync -a --delete "$STATIC_SRC/" "$STATIC_DEST/"

  if ! nginx -t; then
    rollback
    die "nginx -t thất bại sau deploy"
  fi

  systemctl daemon-reload
  if ! systemctl reload nginx; then
    rollback
    die "Reload Nginx thất bại"
  fi
  if ! systemctl restart "$SERVICE"; then
    rollback
    die "Restart $SERVICE thất bại"
  fi

  if ! curl -fsS --max-time 5 "$HEALTH_URL" >/dev/null; then
    rollback
    die "Health-check thất bại: $HEALTH_URL"
  fi

  info "Deploy thành công"
}

print_plan
if "$dry_run"; then
  info "Dry-run: không thay đổi file/dịch vụ"
  exit 0
fi

deploy
