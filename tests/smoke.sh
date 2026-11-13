#!/usr/bin/env bash
# Smoke test E2E: 2 virtual host, HTTPS, redirect, service, port.
# B2: skeleton có thể chạy; B4 sẽ dùng làm gate E2E.
#
# Dùng: ./smoke.sh [--help]

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "${SCRIPT_DIR}/.." && pwd)"
COMMON_LIB="${COMMON_LIB:-${REPO_ROOT}/ops/lib/common.sh}"
export LOG_TAG="notes-smoke"
# shellcheck source=/dev/null
source "${COMMON_LIB}"
setup_traps

APP_HOST="${APP_HOST:-app.lab}"
STATUS_HOST="${STATUS_HOST:-status.lab}"
BASE_URL="${BASE_URL:-https://127.0.0.1}"
HTTP_URL="${HTTP_URL:-http://127.0.0.1}"

SERVICES=(nginx notes-app postgresql)
PORTS=(80 443 8000 5432)

if [[ -r "${REPO_ROOT}/ops/conf/services.conf" ]]; then
  # shellcheck source=/dev/null
  source "${REPO_ROOT}/ops/conf/services.conf"
fi

failures=0

usage() {
  cat <<'EOF'
Smoke test Notes system

Dùng:
  smoke.sh          Chạy kiểm tra
  smoke.sh --help   Trợ giúp

Biến môi trường:
  APP_HOST, STATUS_HOST, BASE_URL, HTTP_URL

Kiểm tra:
  - app.lab /healthz qua HTTPS
  - status.lab / qua HTTPS
  - HTTP redirect 301 -> HTTPS
  - service active
  - port listening
EOF
}

while (($#)); do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    *) die "Tham số không hợp lệ: $1 (xem --help)" ;;
  esac
done

require_cmd curl
require_cmd ss
require_cmd systemctl

fail() {
  failures=$((failures + 1))
  error "FAIL: $*"
}

request() {
  local host="$1"
  local path="$2"
  curl -kfsS --max-time 5 -H "Host: ${host}" "${BASE_URL}${path}"
}

check_app_health() {
  if request "${APP_HOST}" "/healthz" >/dev/null; then
    info "OK ${APP_HOST}/healthz"
  else
    fail "${APP_HOST}/healthz không phản hồi"
  fi
}

check_status_page() {
  if request "${STATUS_HOST}" "/" >/dev/null; then
    info "OK ${STATUS_HOST}/"
  else
    fail "${STATUS_HOST}/ không phản hồi"
  fi
}

check_redirect() {
  local code
  if ! code="$(curl -k -sS -o /dev/null -w '%{http_code}' --max-time 5 \
    -H "Host: ${APP_HOST}" "${HTTP_URL}/")"; then
    fail "không đọc được HTTP status của ${APP_HOST}"
    return
  fi
  if [[ "${code}" == "301" ]]; then
    info "OK redirect ${APP_HOST} HTTP 301"
  else
    fail "redirect ${APP_HOST}: nhận ${code}, mong đợi 301"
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

check_app_health
check_status_page
check_redirect

for service in "${SERVICES[@]}"; do
  check_service "${service}"
done
for port in "${PORTS[@]}"; do
  check_port "${port}"
done

if (( failures > 0 )); then
  error "Smoke test thất bại: ${failures} mục"
  exit 1
fi

info "Smoke test OK"
