#!/usr/bin/env bash
# Xoay vòng log: copy + truncate, nén, giữ N thế hệ, xóa cũ hơn.
# Dùng: rotate-logs.sh -f /var/log/notes-app.log [-n 7] [--dry-run]

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
OPS_DIR="$(cd -- "${SCRIPT_DIR}/.." && pwd)"
COMMON_LIB="${COMMON_LIB:-${OPS_DIR}/lib/common.sh}"
if [[ ! -r "${COMMON_LIB}" ]]; then
  COMMON_LIB="/usr/local/lib/notes/common.sh"
fi
export LOG_TAG="notes-rotate"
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

keep="${LOG_RETENTION:-7}"
if [[ -r "${CONF_DIR}/thresholds.conf" ]]; then
  # shellcheck source=/dev/null
  source "${CONF_DIR}/thresholds.conf"
  keep="${LOG_RETENTION:-${keep}}"
fi

log_file=""
dry_run=0

usage() {
  cat <<'EOF'
Xoay vòng log Notes

Dùng:
  rotate-logs.sh -f /var/log/notes-app.log [-n 7] [--dry-run]
  rotate-logs.sh --help

Tùy chọn:
  -f, --file      File log cần xoay (bắt buộc)
  -n, --keep      Số thế hệ giữ lại (mặc định LOG_RETENTION)
  -d, --dry-run   Chỉ in kế hoạch
  -h, --help      Trợ giúp
EOF
}

args=()
for arg in "$@"; do
  case "${arg}" in
    --help) args+=("-h") ;;
    --dry-run) args+=("-d") ;;
    --file) args+=("-f") ;;
    --keep) args+=("-n") ;;
    *) args+=("${arg}") ;;
  esac
done
if (( ${#args[@]} > 0 )); then set -- "${args[@]}"; else set --; fi

while getopts ":f:n:dh" opt; do
  case "${opt}" in
    f) log_file="${OPTARG}" ;;
    n) keep="${OPTARG}" ;;
    d) dry_run=1 ;;
    h) usage; exit 0 ;;
    :) die "Tùy chọn -${OPTARG} cần giá trị" ;;
    \?) die "Tùy chọn không hợp lệ: -${OPTARG}" ;;
  esac
done
shift $((OPTIND - 1))

if [[ $# -gt 0 ]]; then
  die "Tham số dư: $*"
fi
[[ -n "${log_file}" ]] || die "Thiếu -f/--file"
[[ -f "${log_file}" ]] || die "Không thấy file log: ${log_file}"
if [[ ! "${keep}" =~ ^[0-9]+$ ]] || (( keep <= 0 )); then
  die "Số thế hệ không hợp lệ: ${keep}"
fi

require_cmd cp
require_cmd gzip
require_cmd find

dir="$(dirname -- "${log_file}")"
base="$(basename -- "${log_file}")"
timestamp="$(date +%Y%m%d-%H%M%S)"
rotated="${log_file}.${timestamp}"

if (( dry_run == 1 )); then
  info "Dry-run: sẽ xoay ${log_file} -> ${rotated}.gz, giữ ${keep} thế hệ"
  exit 0
fi

cp -p -- "${log_file}" "${rotated}"
: > "${log_file}"
gzip -f -- "${rotated}"
info "Đã xoay ${log_file} -> ${rotated}.gz"

mapfile -t old < <(
  find "${dir}" -maxdepth 1 -type f -name "${base}.*.gz" -printf '%T@ %p\n' \
    | sort -rn \
    | awk -v keep="${keep}" 'NR > keep { sub(/^[^ ]+ /, ""); print }'
)

if (( ${#old[@]} > 0 )); then
  rm -f -- "${old[@]}"
  info "Đã xóa ${#old[@]} thế hệ cũ, giữ ${keep}"
else
  info "Không có thế hệ cũ cần xóa"
fi
