#!/usr/bin/env bash
# Health-check hệ thống: CPU load, RAM, disk, service, port.
# B2: bản skeleton có thể chạy; B5 sẽ nối cảnh báo đầy đủ.
#
# Dùng: ./healthcheck.sh [--help]

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
OPS_DIR="$(cd -- "${SCRIPT_DIR}/.." && pwd)"
COMMON_LIB="${COMMON_LIB:-${OPS_DIR}/lib/common.sh}"
export LOG_TAG="notes-healthcheck"
# shellcheck source=/dev/null
source "${COMMON_LIB}"
setup_traps

SERVICES=(nginx notes-app postgresql)
PORTS=(80 443 8000 5432)
DISK_THRESHOLD=80
RAM_THRESHOLD=85
LOAD_THRESHOLD=2.0
ALERT_EMAIL="root@localhost"
NOTIFY_CMD="${NOTIFY_CMD:-${SCRIPT_DIR}/notify.sh}"

if [[ -r "${OPS_DIR}/conf/services.conf" ]]; then
  # shellcheck source=/dev/null
  source "${OPS_DIR}/conf/services.conf"
fi
if [[ -r "${OPS_DIR}/conf/thresholds.conf" ]]; then
  # shellcheck source=/dev/null
  source "${OPS_DIR}/conf/thresholds.conf"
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
EOF
}

while (($#)); do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    *) die "Tham số không hợp lệ: $1 (xem --help)" ;;
  esac
done

require_cmd awk
require_cmd df
require_cmd systemctl
require_cmd ss

fail() {
  failures=$((failures + 1))
  error "FAIL: $*"
}

check_load() {
  local load
  load="$(awk '{print $1}' /proc/loadavg)"
  if awk -v load="${load}" -v limit="${LOAD_THRESHOLD}" \
    'BEGIN { exit !(load > limit) }'; then
    fail "load ${load} > ${LOAD_THRESHOLD}"
  else
    info "OK load=${load} (limit ${LOAD_THRESHOLD})"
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

check_load
check_ram
check_disk

for service in "${SERVICES[@]}"; do
  check_service "${service}"
done
for port in "${PORTS[@]}"; do
  check_port "${port}"
done

if (( failures > 0 )); then
  message="Health-check thất bại: ${failures} mục. Xem log ${LOG_FILE}."
  warn "${message}"
  if [[ -s "${NOTIFY_CMD}" ]]; then
    "${NOTIFY_CMD}" -s "[Notes] Health-check failed" -m "${message}" \
      || warn "Không gửi được cảnh báo qua ${NOTIFY_CMD}"
  else
    warn "notify.sh chưa implement; cảnh báo mới ghi log (${ALERT_EMAIL})"
  fi
  exit 1
fi

info "Health-check OK"
