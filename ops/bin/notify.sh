#!/usr/bin/env bash
# Gửi cảnh báo qua msmtp/mail; fallback ghi file log.
# Dùng: notify.sh -s "Subject" -m "Message" [-t email]
#
# Không chứa secret: cấu hình SMTP nằm trong /etc/msmtprc hoặc ~/.msmtprc.

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
OPS_DIR="$(cd -- "${SCRIPT_DIR}/.." && pwd)"
COMMON_LIB="${COMMON_LIB:-${OPS_DIR}/lib/common.sh}"
if [[ ! -r "${COMMON_LIB}" ]]; then
  COMMON_LIB="/usr/local/lib/notes/common.sh"
fi
export LOG_TAG="notes-notify"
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

fallback_file="${ALERT_FALLBACK_FILE:-/var/log/notes-alerts.log}"
if [[ ! -w "$(dirname -- "${fallback_file}")" ]]; then
  fallback_file="${TMPDIR:-/tmp}/notes-alerts.log"
fi

if [[ -r "${CONF_DIR}/thresholds.conf" ]]; then
  # shellcheck source=/dev/null
  source "${CONF_DIR}/thresholds.conf"
fi

to="${ALERT_EMAIL:-root@localhost}"
subject="Notes alert"
message=""

usage() {
  cat <<'EOF'
Gửi cảnh báo Notes

Dùng:
  notify.sh -s "Subject" -m "Message" [-t email]
  notify.sh --help

Tùy chọn:
  -s, --subject   Tiêu đề
  -m, --message   Nội dung
  -t, --to        Email nhận (mặc định ALERT_EMAIL)
  -h, --help      Trợ giúp

Kênh:
  1. msmtp
  2. mail
  3. fallback ghi file ALERT_FALLBACK_FILE
EOF
}

args=()
for arg in "$@"; do
  case "${arg}" in
    --help) args+=("-h") ;;
    --subject) args+=("-s") ;;
    --message) args+=("-m") ;;
    --to) args+=("-t") ;;
    *) args+=("${arg}") ;;
  esac
done
if (( ${#args[@]} > 0 )); then
  set -- "${args[@]}"
else
  set --
fi

while getopts ":s:m:t:h" opt; do
  case "${opt}" in
    s) subject="${OPTARG}" ;;
    m) message="${OPTARG}" ;;
    t) to="${OPTARG}" ;;
    h) usage; exit 0 ;;
    :) die "Tùy chọn -${OPTARG} cần giá trị" ;;
    \?) die "Tùy chọn không hợp lệ: -${OPTARG}" ;;
  esac
done
shift $((OPTIND - 1))

if [[ $# -gt 0 ]]; then
  die "Tham số dư: $*"
fi
[[ -n "${subject}" ]] || die "Thiếu tiêu đề (-s)"
[[ -n "${message}" ]] || die "Thiếu nội dung (-m)"

body="$(printf 'To: %s\nSubject: %s\n\n%s\n' "${to}" "${subject}" "${message}")"

if command -v msmtp >/dev/null 2>&1; then
  if printf '%s' "${body}" | msmtp "${to}"; then
    info "Đã gửi cảnh báo qua msmtp tới ${to}"
    exit 0
  fi
  warn "msmtp thất bại; thử mail"
fi

if command -v mail >/dev/null 2>&1; then
  if printf '%s\n' "${message}" | mail -s "${subject}" "${to}"; then
    info "Đã gửi cảnh báo qua mail tới ${to}"
    exit 0
  fi
  warn "mail thất bại; dùng fallback log"
fi

mkdir -p -- "$(dirname -- "${fallback_file}")"
printf '%s [%s] %s: %s\n' "$(date -Is)" "${to}" "${subject}" "${message}" \
  >> "${fallback_file}"
warn "Không gửi được email; đã ghi cảnh báo vào ${fallback_file}"
