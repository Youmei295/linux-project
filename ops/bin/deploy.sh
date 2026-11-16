#!/usr/bin/env bash
# Deploy app + Nginx config cho bản v0.
# B3: deploy thật, kiểm tra Nginx/service/health, rollback nếu lỗi.
#
# Dùng: sudo ./deploy.sh [--dry-run] [--smoke] [--help]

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
UNIT_SRC="${UNIT_SRC:-${REPO_ROOT}/app/systemd/notes-app.service}"
APP_DEST="${APP_DEST:-/opt/notes-app/current}"
APP_ENV_FILE="${APP_ENV_FILE:-/etc/notes-app/app.env}"
WEB_DEST="${WEB_DEST:-/etc/nginx}"
STATIC_DEST="${STATIC_DEST:-/var/www/status}"
SERVICE="${SERVICE:-notes-app}"
HEALTH_URL="${HEALTH_URL:-http://127.0.0.1:8000/healthz}"
BACKUP_ROOT="${BACKUP_ROOT:-/var/backups/notes/deploy}"
SERVICE_UNIT="/etc/systemd/system/${SERVICE}.service"
NGINX_VHOSTS=(app.conf status.conf)

dry_run=false
run_smoke=false
DEPLOY_BACKUP=""

usage() {
  cat <<'EOF'
Deploy Notes app + Nginx config bản v0

Dùng:
  deploy.sh --dry-run    Chỉ kiểm tra và in kế hoạch
  deploy.sh              Deploy thật, tự rollback nếu lỗi
  deploy.sh --smoke      Deploy rồi chạy tests/smoke.sh
  deploy.sh --help       Trợ giúp

Biến môi trường:
  APP_SRC, WEB_SRC, STATIC_SRC, UNIT_SRC
  APP_DEST, APP_ENV_FILE, WEB_DEST, STATIC_DEST
  SERVICE, HEALTH_URL, BACKUP_ROOT
EOF
}

while (($#)); do
  case "$1" in
    --dry-run) dry_run=true; shift ;;
    --smoke) run_smoke=true; shift ;;
    -h|--help) usage; exit 0 ;;
    *) die "Tham số không hợp lệ: $1 (xem --help)" ;;
  esac
done

[[ -d "$APP_SRC" ]] || die "Không thấy APP_SRC: $APP_SRC"
[[ -d "$WEB_SRC" ]] || die "Không thấy WEB_SRC: $WEB_SRC"
[[ -d "$STATIC_SRC" ]] || die "Không thấy STATIC_SRC: $STATIC_SRC"
[[ -s "$WEB_SRC/nginx.conf" ]] \
  || die "WEB_SRC/nginx.conf rỗng; cần cấu hình M2 trước khi deploy"
[[ -s "$UNIT_SRC" ]] \
  || die "UNIT_SRC rỗng hoặc không tồn tại: $UNIT_SRC"

print_plan() {
  cat <<EOF
Kế hoạch deploy v0:
  App:     $APP_SRC -> $APP_DEST
  Env:     $APP_ENV_FILE (giữ nguyên, không ghi đè)
  Unit:    $UNIT_SRC -> $SERVICE_UNIT
  Nginx:   $WEB_SRC -> $WEB_DEST
  Static:  $STATIC_SRC -> $STATIC_DEST
  Service: $SERVICE
  Health:  $HEALTH_URL
  Smoke:   $run_smoke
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
  else
    : > "$DEPLOY_BACKUP/app.absent"
  fi
  if [[ -d "$WEB_DEST/sites-available" ]]; then
    cp -a -- "$WEB_DEST/sites-available" "$DEPLOY_BACKUP/nginx-sites"
  fi
  if [[ -d "$WEB_DEST/sites-enabled" ]]; then
    cp -a -- "$WEB_DEST/sites-enabled" "$DEPLOY_BACKUP/nginx-enabled"
  fi
  if [[ -d "$WEB_DEST/snippets" ]]; then
    cp -a -- "$WEB_DEST/snippets" "$DEPLOY_BACKUP/nginx-snippets"
  fi
  if [[ -f "$WEB_DEST/nginx.conf" ]]; then
    cp -a -- "$WEB_DEST/nginx.conf" "$DEPLOY_BACKUP/nginx.conf"
  fi
  if [[ -d "$STATIC_DEST" ]]; then
    cp -a -- "$STATIC_DEST" "$DEPLOY_BACKUP/static"
  fi
  if [[ -f "$SERVICE_UNIT" ]]; then
    cp -a -- "$SERVICE_UNIT" "$DEPLOY_BACKUP/notes-app.service"
  else
    : > "$DEPLOY_BACKUP/unit.absent"
  fi
  info "Backup hiện tại: $DEPLOY_BACKUP"
}

restore_dir() {
  local src="$1"
  local dest="$2"
  install -d "$dest"
  rsync -a --delete "$src/" "$dest/"
}

rollback() {
  warn "Deploy lỗi, bắt đầu rollback từ $DEPLOY_BACKUP"
  [[ -n "$DEPLOY_BACKUP" && -d "$DEPLOY_BACKUP" ]] || die "Không có backup để rollback"

  if [[ -d "$DEPLOY_BACKUP/app" ]]; then
    restore_dir "$DEPLOY_BACKUP/app" "$APP_DEST"
  elif [[ -f "$DEPLOY_BACKUP/app.absent" ]]; then
    rm -rf -- "$APP_DEST"
  fi

  if [[ -d "$DEPLOY_BACKUP/nginx-sites" ]]; then
    restore_dir "$DEPLOY_BACKUP/nginx-sites" "$WEB_DEST/sites-available"
  fi
  if [[ -d "$DEPLOY_BACKUP/nginx-enabled" ]]; then
    restore_dir "$DEPLOY_BACKUP/nginx-enabled" "$WEB_DEST/sites-enabled"
  fi
  if [[ -d "$DEPLOY_BACKUP/nginx-snippets" ]]; then
    restore_dir "$DEPLOY_BACKUP/nginx-snippets" "$WEB_DEST/snippets"
  fi
  if [[ -f "$DEPLOY_BACKUP/nginx.conf" ]]; then
    install -m 0644 "$DEPLOY_BACKUP/nginx.conf" "$WEB_DEST/nginx.conf"
  fi
  if [[ -d "$DEPLOY_BACKUP/static" ]]; then
    restore_dir "$DEPLOY_BACKUP/static" "$STATIC_DEST"
  fi
  if [[ -f "$DEPLOY_BACKUP/notes-app.service" ]]; then
    install -m 0644 "$DEPLOY_BACKUP/notes-app.service" "$SERVICE_UNIT"
  elif [[ -f "$DEPLOY_BACKUP/unit.absent" ]]; then
    rm -f -- "$SERVICE_UNIT"
  fi

  systemctl daemon-reload || true
  nginx -t || die "Rollback tạo cấu hình Nginx lỗi"
  systemctl reload nginx || true
  systemctl restart "$SERVICE" || true
  warn "Rollback hoàn tất"
}

install_app() {
  id app >/dev/null 2>&1 || die "User app chưa tồn tại; cần M3 tạo user trước"
  install -d -o app -g app -m 0755 "$APP_DEST" || return 1

  rsync -a --delete \
    --exclude '.git' \
    --exclude 'node_modules' \
    --exclude '__pycache__' \
    --exclude '.venv' \
    "$APP_SRC/" "$APP_DEST/" || return 1
  chown -R app:app "$APP_DEST" || return 1

  if [[ -f "$APP_DEST/package.json" && -f "$APP_DEST/package-lock.json" ]]; then
    require_cmd npm
    require_cmd runuser
    rm -rf -- "$APP_DEST/node_modules"
    if ! runuser -u app -- env HOME="$APP_DEST" npm --prefix "$APP_DEST" ci --omit=dev; then
      warn "npm ci thất bại"
      return 1
    fi
    chown -R app:app "$APP_DEST/node_modules" 2>/dev/null || true
  else
    warn "Không thấy package.json/package-lock.json; bỏ qua npm ci"
  fi
}

install_web() {
  install -d "$WEB_DEST/sites-available" "$WEB_DEST/sites-enabled" "$WEB_DEST/snippets" || return 1
  install -m 0644 "$WEB_SRC/nginx.conf" "$WEB_DEST/nginx.conf" || return 1
  rsync -a --delete "$WEB_SRC/sites-available/" "$WEB_DEST/sites-available/" || return 1
  rsync -a --delete "$WEB_SRC/snippets/" "$WEB_DEST/snippets/" || return 1

  rm -f -- "$WEB_DEST/sites-enabled/default" || return 1
  for vhost in "${NGINX_VHOSTS[@]}"; do
    ln -sfn "$WEB_DEST/sites-available/$vhost" "$WEB_DEST/sites-enabled/$vhost" || return 1
  done

  install -d "$STATIC_DEST" || return 1
  rsync -a --delete "$STATIC_SRC/" "$STATIC_DEST/" || return 1
}

install_unit() {
  install -m 0644 "$UNIT_SRC" "$SERVICE_UNIT" || return 1
  systemctl daemon-reload || return 1
  systemctl enable "$SERVICE" || return 1
}

health_check() {
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    if curl -fsS --max-time 5 "$HEALTH_URL" >/dev/null; then
      return 0
    fi
    sleep 1
  done
  return 1
}

run_smoke_test() {
  local smoke="${REPO_ROOT}/tests/smoke.sh"
  [[ -s "$smoke" ]] || die "tests/smoke.sh rỗng"
  bash "$smoke"
}

deploy() {
  require_root
  require_cmd rsync
  require_cmd nginx
  require_cmd systemctl
  require_cmd curl

  [[ -r "$APP_ENV_FILE" ]] \
    || die "Không thấy $APP_ENV_FILE; M3 phải tạo EnvironmentFile trước"
  id app >/dev/null 2>&1 || die "User app chưa tồn tại; cần M3 tạo user trước"

  backup_current
  if ! install_app; then
    rollback
    die "Cài app thất bại"
  fi
  if ! install_web; then
    rollback
    die "Cài web config thất bại"
  fi
  if ! install_unit; then
    rollback
    die "Cài systemd unit thất bại"
  fi

  if ! nginx -t; then
    rollback
    die "nginx -t thất bại sau deploy"
  fi

  if ! systemctl restart "$SERVICE"; then
    rollback
    die "Restart $SERVICE thất bại"
  fi

  if ! systemctl reload nginx; then
    rollback
    die "Reload Nginx thất bại"
  fi

  if ! health_check; then
    rollback
    die "Health-check thất bại: $HEALTH_URL"
  fi

  if "$run_smoke"; then
    if ! run_smoke_test; then
      rollback
      die "Smoke test thất bại sau deploy"
    fi
  fi

  info "Deploy v0 thành công"
}

print_plan
if "$dry_run"; then
  info "Dry-run: không thay đổi file/dịch vụ"
  exit 0
fi

deploy
