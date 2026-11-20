#!/usr/bin/env bash
# Smoke test E2E B4: HTTPS, 2 vhost, redirect, app GET/POST, DB, service, port.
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
created_title=""
tmpdir=""

usage() {
  cat <<'EOF'
Smoke test E2E Notes system

Dùng:
  smoke.sh          Chạy kiểm tra
  smoke.sh --help   Trợ giúp

Biến môi trường:
  APP_HOST, STATUS_HOST, BASE_URL, HTTP_URL

Kiểm tra:
  - app.lab /healthz qua HTTPS
  - status.lab / qua HTTPS
  - HTTP redirect 301 -> HTTPS cho cả 2 host
  - GET /api/notes
  - POST /api/notes rồi GET lại để xác nhận ghi DB
  - service active
  - port listening
  - pg_isready nếu có
EOF
}

while (($#)); do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    *) die "Tham số không hợp lệ: $1 (xem --help)" ;;
  esac
done

require_cmd curl
require_cmd python3
require_cmd ss
require_cmd systemctl

tmpdir="$(mktemp -d "${TMPDIR:-/tmp}/notes-smoke.XXXXXX")"

cleanup() {
  local rc=$?
  rm -rf -- "$tmpdir"
  if (( rc != 0 )); then
    error "Smoke test kết thúc lỗi (rc=${rc})"
  else
    info "Smoke test kết thúc"
  fi
}
trap cleanup EXIT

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
  local host="$1"
  local code
  if ! code="$(curl -k -sS -o /dev/null -w '%{http_code}' --max-time 5 \
    -H "Host: ${host}" "${HTTP_URL}/")"; then
    fail "không đọc được HTTP status của ${host}"
    return
  fi
  if [[ "${code}" == "301" ]]; then
    info "OK redirect ${host} HTTP 301"
  else
    fail "redirect ${host}: nhận ${code}, mong đợi 301"
  fi
}

check_api_get() {
  local body="${tmpdir}/get.json"
  if ! request "${APP_HOST}" "/api/notes" > "${body}"; then
    fail "GET /api/notes không phản hồi"
    return
  fi
  if python3 -c 'import json,sys; data=json.load(open(sys.argv[1])); assert isinstance(data,list)' "${body}"; then
    info "OK GET /api/notes trả JSON array"
  else
    fail "GET /api/notes không trả JSON array"
  fi
}

check_api_post() {
  local body="${tmpdir}/post.json"
  local code
  created_title="M5 smoke $(date +%s)-$$"

  if ! code="$(curl -k -sS -o "${body}" -w '%{http_code}' --max-time 5 \
    -H "Host: ${APP_HOST}" \
    -H 'Content-Type: application/json' \
    -X POST \
    -d "{\"title\":\"${created_title}\",\"body\":\"smoke test B4\"}" \
    "${BASE_URL}/api/notes")"; then
    fail "POST /api/notes không phản hồi"
    created_title=""
    return
  fi

  if [[ "${code}" != "201" ]]; then
    fail "POST /api/notes trả ${code}, mong đợi 201"
    created_title=""
    return
  fi

  if python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); assert d["message"]=="Note created"; assert d["data"]["title"]==sys.argv[2]' "${body}" "${created_title}"; then
    info "OK POST /api/notes ghi DB"
  else
    fail "POST /api/notes trả JSON không đúng"
    created_title=""
  fi
}

check_api_persisted() {
  local body="${tmpdir}/get-after-post.json"
  [[ -n "${created_title}" ]] || return 0
  if ! request "${APP_HOST}" "/api/notes" > "${body}"; then
    fail "GET /api/notes sau POST không phản hồi"
    return
  fi
  if python3 -c 'import json,sys; data=json.load(open(sys.argv[1])); assert any(n.get("title")==sys.argv[2] for n in data)' "${body}" "${created_title}"; then
    info "OK dữ liệu POST đọc lại được từ DB"
  else
    fail "Không thấy dữ liệu vừa POST trong GET /api/notes"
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
  if pg_isready -h 127.0.0.1 -p 5432 >/dev/null 2>&1; then
    info "OK PostgreSQL 127.0.0.1:5432"
  else
    fail "PostgreSQL 127.0.0.1:5432 không sẵn sàng"
  fi
}

check_app_health
check_status_page
check_redirect "${APP_HOST}"
check_redirect "${STATUS_HOST}"
check_api_get
check_api_post
check_api_persisted

for service in "${SERVICES[@]}"; do
  check_service "${service}"
done
for port in "${PORTS[@]}"; do
  check_port "${port}"
done
check_db

if (( failures > 0 )); then
  error "Smoke test thất bại: ${failures} mục"
  exit 1
fi

info "Smoke test E2E OK"
