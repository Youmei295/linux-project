#!/usr/bin/env bash
# Health-check hệ thống: CPU load, RAM, disk, service, port.
# B2: bản skeleton có thể chạy; B5 sẽ nối cảnh báo đầy đủ.
#
# Dùng: ./healthcheck.sh [--help]

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
OPS_DIR="$(cd -- "${SCRIPT_DIR}/.." && pwd)"
COMMON_LIB="${COMMON_LIB:-${OPS_DIR}/lib/common.sh}"
if [[ ! -r "${COMMON_LIB}" ]]; then
  COMMON_LIB="/usr/local/lib/notes/common.sh"
fi
export LOG_TAG="notes-healthcheck"
# shellcheck source=/dev/null
source "${COMMON_LIB}"
setup_traps

CONF_DIR="${NOTES_OPS_CONF_DIR:-}"
if [[ -z "${CONF_DIR}" ]]; then
  if [[ -d "${OPS_DIR}/conf" ]]; then
    CONF_DIR="${OPS_DIR}/conf"
  else
    CONF_DIR="/etc/notes-ops"
  fi
fi

SERVICES=(nginx notes-app postgresql)
PORTS=(80 443 8000 5432)
DB_HOST="${DB_HOST:-127.0.0.1}"
DB_PORT="${DB_PORT:-5432}"
DISK_THRESHOLD=80
RAM_THRESHOLD=85
LOAD_THRESHOLD=2.0
ALERT_EMAIL="root@localhost"
ALERT_COOLDOWN_SECONDS=900
ALERT_ON_FAILURE=1
NOTIFY_CMD="${NOTIFY_CMD:-${SCRIPT_DIR}/notify.sh}"
if [[ ! -s "${NOTIFY_CMD}" && -s "${SCRIPT_DIR}/notes-notify" ]]; then
  NOTIFY_CMD="${SCRIPT_DIR}/notes-notify"
fi
ALERT_STATE_FILE="${ALERT_STATE_FILE:-/var/lib/notes-lab/health.last}"

if [[ -r "${CONF_DIR}/services.conf" ]]; then
  # shellcheck source=/dev/null
  source "${CONF_DIR}/services.conf"
fi
if [[ -r "${CONF_DIR}/thresholds.conf" ]]; then
  # shellcheck source=/dev/null
  source "${CONF_DIR}/thresholds.conf"
fi

failures=0

usage() {
  cat <<'EOF'
Health-check Notes system

Dùng:
  healthcheck.sh          Kiểm tra và trả mã lỗi nếu có bất thường
  healthcheck.sh --help   Trợ giúp

Kiểm tra:
  - load average so với LOAD_THRESHOLD
  - RAM đã dùng so với RAM_THRESHOLD
  - dung lượng / so với DISK_THRESHOLD
  - service trong SERVICES
  - port trong PORTS
  - PostgreSQL nếu có pg_isready

Tùy chọn:
  -n, --no-alert   Không gửi cảnh báo, chỉ ghi log
  -h, --help       Trợ giúp
EOF
}

args=()
for arg in "$@"; do
  case "$arg" in
    --help) args+=("-h") ;;
    --no-alert) args+=("-n") ;;
    *) args+=("$arg") ;;
  esac
done
if (( ${#args[@]} > 0 )); then set -- "${args[@]}"; else set --; fi

while getopts ":hn" opt; do
  case "$opt" in
    n) ALERT_ON_FAILURE=0 ;;
    h) usage; exit 0 ;;
    :) die "Tùy chọn -${OPTARG} cần giá trị" ;;
    \?) die "Tùy chọn không hợp lệ: -${OPTARG}" ;;
  esac
done
shift $((OPTIND - 1))
if [[ $# -gt 0 ]]; then die "Tham số dư: $*"; fi

require_cmd awk
require_cmd df
require_cmd systemctl
require_cmd ss

fail() {
  failures=$((failures + 1))
  error "FAIL: $*"
}

check_load() {
  local current
  current="$(awk '{print $1}' /proc/loadavg)"
  if awk -v current="${current}" -v limit="${LOAD_THRESHOLD}" \
    'BEGIN { exit !(current > limit) }'; then
    fail "load ${current} > ${LOAD_THRESHOLD}"
  else
    info "OK load=${current} (limit ${LOAD_THRESHOLD})"
  fi
}

check_ram() {
  local used
  used="$(awk '
    /MemTotal:/ { total=$2 }
    /MemAvailable:/ { available=$2 }
    END {
      if (total > 0) printf "%.0f", (total - available) * 100 / total
      else print 0
    }
  ' /proc/meminfo)"
  if (( used > RAM_THRESHOLD )); then
    fail "RAM ${used}% > ${RAM_THRESHOLD}%"
  else
    info "OK RAM=${used}% (limit ${RAM_THRESHOLD}%)"
  fi
}

check_disk() {
  local used
  used="$(df -P / | awk 'NR == 2 { gsub("%", "", $5); print $5 }')"
  if [[ ! "${used}" =~ ^[0-9]+$ ]]; then
    fail "không đọc được dung lượng /"
    return
  fi
  if (( used > DISK_THRESHOLD )); then
    fail "disk / ${used}% > ${DISK_THRESHOLD}%"
  else
    info "OK disk=/ ${used}% (limit ${DISK_THRESHOLD}%)"
  fi
}

check_service() {
  local service="$1"
  if systemctl is-active --quiet "${service}"; then
    info "OK service=${service}"
  else
    fail "service=${service} không active"
  fi
}

check_port() {
  local port="$1"
  if ss -ltnH | awk -v port=":${port}" '$4 ~ port "$" { found=1 } END { exit !found }'; then
    info "OK port=${port} listening"
  else
    fail "port=${port} không listening"
  fi
}

check_db() {
  if ! command -v pg_isready >/dev/null 2>&1; then
    warn "pg_isready không có; bỏ qua kiểm tra DB trực tiếp"
    return
  fi
  if pg_isready -h "${DB_HOST}" -p "${DB_PORT}" >/dev/null 2>&1; then
    info "OK PostgreSQL ${DB_HOST}:${DB_PORT}"
  else
    fail "PostgreSQL ${DB_HOST}:${DB_PORT} không sẵn sàng"
  fi
}

check_load
check_ram
check_disk

for service in "${SERVICES[@]}"; do
  check_service "${service}"
done
for port in "${PORTS[@]}"; do
  check_port "${port}"
done
check_db

if (( failures > 0 )); then
  message="Health-check thất bại: ${failures} mục. Xem log ${LOG_FILE}."
  warn "${message}"

  should_alert=1
  now="$(date +%s)"
  if [[ -f "${ALERT_STATE_FILE}" ]]; then
    last_alert="$(cat "${ALERT_STATE_FILE}" 2>/dev/null || echo 0)"
    if [[ "${last_alert}" =~ ^[0-9]+$ ]] && (( now - last_alert < ALERT_COOLDOWN_SECONDS )); then
      should_alert=0
      warn "Bỏ qua cảnh báo: còn trong cooldown ${ALERT_COOLDOWN_SECONDS}s"
    fi
  fi

  if (( ALERT_ON_FAILURE == 1 && should_alert == 1 )); then
    if [[ -s "${NOTIFY_CMD}" ]]; then
      if "${NOTIFY_CMD}" -s "[Notes] Health-check failed" -m "${message}" -t "${ALERT_EMAIL}"; then
        mkdir -p -- "$(dirname -- "${ALERT_STATE_FILE}")" 2>/dev/null || true
        printf '%s\n' "${now}" > "${ALERT_STATE_FILE}" 2>/dev/null || true
      else
        warn "Không gửi được cảnh báo qua ${NOTIFY_CMD}"
      fi
    else
      warn "notify.sh chưa implement; cảnh báo mới ghi log (${ALERT_EMAIL})"
    fi
  fi
  exit 1
fi

info "Health-check OK"
