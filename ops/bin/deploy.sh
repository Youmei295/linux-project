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
UNIT_DEST="${UNIT_DEST:-/etc/systemd/system}"
SERVICE_UNIT="${UNIT_DEST}/${SERVICE}.service"
NGINX_VHOSTS=(app.conf status.conf)

# Bộ công cụ ops và unit timer được cài cùng deploy để timer backup/health
# không còn trỏ tới file không tồn tại trên VM mới.
# menu.sh/deploy.sh vẫn chạy từ checkout repo vì cần app/web source; chỉ cài
# các tool runtime mà service/timer gọi trực tiếp.
OPS_SRC="${OPS_SRC:-${REPO_ROOT}/ops}"
OPS_LIB_DEST="${OPS_LIB_DEST:-/usr/local/lib/notes}"
OPS_BIN_DEST="${OPS_BIN_DEST:-/usr/local/bin}"
OPS_DATA_DEST="${OPS_DATA_DEST:-/opt/notes-ops}"
OPS_CONF_DEST="${OPS_CONF_DEST:-/etc/notes-ops}"
OPS_TIMERS=(notes-backup.timer notes-health.timer)
OPS_TARGETS=(
  "${OPS_LIB_DEST}/common.sh"
  "${OPS_BIN_DEST}/notes-healthcheck"
  "${OPS_BIN_DEST}/notes-rotate-logs"
  "${OPS_BIN_DEST}/notes-notify"
  "${OPS_DATA_DEST}/backup/backup.sh"
  "${OPS_DATA_DEST}/backup/restore.sh"
  "${OPS_DATA_DEST}/backup/rsync-offsite.sh"
  "${OPS_CONF_DEST}/backup.conf"
  "${OPS_CONF_DEST}/services.conf"
  "${OPS_CONF_DEST}/thresholds.conf"
  "${UNIT_DEST}/notes-backup.service"
  "${UNIT_DEST}/notes-backup.timer"
  "${UNIT_DEST}/notes-health.service"
  "${UNIT_DEST}/notes-health.timer"
)

dry_run=false
run_smoke=false
DEPLOY_BACKUP=""
OPS_BACKUP=""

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
  OPS_SRC, OPS_LIB_DEST, OPS_BIN_DEST, OPS_DATA_DEST, OPS_CONF_DEST, UNIT_DEST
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
[[ -d "$OPS_SRC" ]] || die "Không thấy OPS_SRC: $OPS_SRC"
for ops_source in \
  "$OPS_SRC/lib/common.sh" \
  "$OPS_SRC/bin/healthcheck.sh" \
  "$OPS_SRC/bin/rotate-logs.sh" \
  "$OPS_SRC/bin/notify.sh" \
  "$OPS_SRC/backup/backup.sh" \
  "$OPS_SRC/backup/restore.sh" \
  "$OPS_SRC/backup/rsync-offsite.sh" \
  "$OPS_SRC/conf/backup.conf" \
  "$OPS_SRC/conf/services.conf" \
  "$OPS_SRC/conf/thresholds.conf" \
  "$OPS_SRC/systemd/notes-backup.service" \
  "$OPS_SRC/systemd/notes-backup.timer" \
  "$OPS_SRC/systemd/notes-health.service" \
  "$OPS_SRC/systemd/notes-health.timer"; do
  [[ -s "$ops_source" ]] || die "Thiếu hoặc rỗng file ops nguồn: $ops_source"
done

print_plan() {
  cat <<EOF
Kế hoạch deploy v0:
  App:     $APP_SRC -> $APP_DEST
  Env:     $APP_ENV_FILE (giữ nguyên, không ghi đè)
  Unit:    $UNIT_SRC -> $SERVICE_UNIT
  Nginx:   $WEB_SRC -> $WEB_DEST
  Static:  $STATIC_SRC -> $STATIC_DEST
  Ops:     $OPS_SRC -> $OPS_DATA_DEST, $OPS_BIN_DEST, $OPS_CONF_DEST, $UNIT_DEST
  Timers:  ${OPS_TIMERS[*]}
  Service: $SERVICE
  Health:  $HEALTH_URL
  Smoke:   $run_smoke
  Dry-run: $dry_run
EOF
}

backup_ops_state() {
  local target rel timer
  OPS_BACKUP="${DEPLOY_BACKUP}/ops"
  install -d -m 0700 "$OPS_BACKUP"

  for target in "${OPS_TARGETS[@]}"; do
    rel="${target#/}"
    install -d "$OPS_BACKUP/$(dirname -- "$rel")"
    if [[ -e "$target" || -L "$target" ]]; then
      cp -a -- "$target" "$OPS_BACKUP/$rel"
    else
      : > "$OPS_BACKUP/$rel.absent"
    fi
  done

  install -d "$OPS_BACKUP/timers"
  for timer in "${OPS_TIMERS[@]}"; do
    systemctl is-enabled "$timer" > "$OPS_BACKUP/timers/$timer.enabled" 2>/dev/null || true
    systemctl is-active "$timer" > "$OPS_BACKUP/timers/$timer.active" 2>/dev/null || true
  done
}

restore_ops_state() {
  [[ -n "$OPS_BACKUP" && -d "$OPS_BACKUP" ]] || return 0

  local target rel timer enabled active
  for target in "${OPS_TARGETS[@]}"; do
    rel="${target#/}"
    if [[ -e "$OPS_BACKUP/$rel" || -L "$OPS_BACKUP/$rel" ]]; then
      install -d "$(dirname -- "$target")"
      cp -a -- "$OPS_BACKUP/$rel" "$target"
    elif [[ -f "$OPS_BACKUP/$rel.absent" ]]; then
      rm -f -- "$target"
    fi
  done

  for timer in "${OPS_TIMERS[@]}"; do
    enabled="$(cat "$OPS_BACKUP/timers/$timer.enabled" 2>/dev/null || true)"
    active="$(cat "$OPS_BACKUP/timers/$timer.active" 2>/dev/null || true)"
    systemctl stop "$timer" >/dev/null 2>&1 || true
    systemctl disable "$timer" >/dev/null 2>&1 || true
    if [[ "$enabled" == "enabled" ]]; then
      systemctl enable "$timer" >/dev/null 2>&1 || true
    fi
    if [[ "$active" == "active" ]]; then
      systemctl start "$timer" >/dev/null 2>&1 || true
    fi
  done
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

  backup_ops_state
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

  restore_ops_state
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
  # Repo có thể được checkout với umask 0027 (file 0640 admin:admin).
  # Nginx worker (www-data) phải đọc được nội dung tĩnh sau khi deploy.
  chown -R root:www-data "$STATIC_DEST" || return 1
  find "$STATIC_DEST" -type d -exec chmod 0755 {} + || return 1
  find "$STATIC_DEST" -type f -exec chmod 0644 {} + || return 1
}

install_unit() {
  install -m 0644 "$UNIT_SRC" "$SERVICE_UNIT" || return 1
  systemctl daemon-reload || return 1
  systemctl enable "$SERVICE" || return 1
}

install_ops() {
  install -d -o root -g root -m 0755 \
    "$OPS_LIB_DEST" "$OPS_BIN_DEST" "$OPS_DATA_DEST/backup" || return 1
  install -d -o root -g root -m 0750 "$OPS_CONF_DEST" || return 1

  install -o root -g root -m 0644 \
    "$OPS_SRC/lib/common.sh" "$OPS_LIB_DEST/common.sh" || return 1
  install -o root -g root -m 0755 \
    "$OPS_SRC/bin/healthcheck.sh" "$OPS_BIN_DEST/notes-healthcheck" || return 1
  install -o root -g root -m 0755 \
    "$OPS_SRC/bin/rotate-logs.sh" "$OPS_BIN_DEST/notes-rotate-logs" || return 1
  install -o root -g root -m 0755 \
    "$OPS_SRC/bin/notify.sh" "$OPS_BIN_DEST/notes-notify" || return 1

  install -o root -g root -m 0755 \
    "$OPS_SRC/backup/backup.sh" "$OPS_DATA_DEST/backup/backup.sh" || return 1
  install -o root -g root -m 0755 \
    "$OPS_SRC/backup/restore.sh" "$OPS_DATA_DEST/backup/restore.sh" || return 1
  install -o root -g root -m 0755 \
    "$OPS_SRC/backup/rsync-offsite.sh" "$OPS_DATA_DEST/backup/rsync-offsite.sh" || return 1

  install -o root -g root -m 0640 \
    "$OPS_SRC/conf/backup.conf" "$OPS_CONF_DEST/backup.conf" || return 1
  install -o root -g root -m 0640 \
    "$OPS_SRC/conf/services.conf" "$OPS_CONF_DEST/services.conf" || return 1
  install -o root -g root -m 0640 \
    "$OPS_SRC/conf/thresholds.conf" "$OPS_CONF_DEST/thresholds.conf" || return 1

  install -o root -g root -m 0644 \
    "$OPS_SRC/systemd/notes-backup.service" "$UNIT_DEST/notes-backup.service" || return 1
  install -o root -g root -m 0644 \
    "$OPS_SRC/systemd/notes-backup.timer" "$UNIT_DEST/notes-backup.timer" || return 1
  install -o root -g root -m 0644 \
    "$OPS_SRC/systemd/notes-health.service" "$UNIT_DEST/notes-health.service" || return 1
  install -o root -g root -m 0644 \
    "$OPS_SRC/systemd/notes-health.timer" "$UNIT_DEST/notes-health.timer" || return 1

  systemctl daemon-reload || return 1
  systemctl enable --now "${OPS_TIMERS[@]}" || return 1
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

  if ! install_ops; then
    rollback
    die "Cài ops và systemd timer thất bại"
  fi

  info "Deploy v0 thành công"
}

print_plan
if "$dry_run"; then
  info "Dry-run: không thay đổi file/dịch vụ"
  exit 0
fi

deploy
