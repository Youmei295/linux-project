#!/usr/bin/env bash
# Thư viện dùng chung cho bộ công cụ ops.
# Được source bởi các script trong ops/bin và ops/backup.
#
# Cung cấp:
#   - set -euo pipefail
#   - log/info/warn/error/die
#   - trap ERR/EXIT
#   - require_root, require_cmd, confirm, with_lock

set -euo pipefail

: "${LOG_TAG:=notes-ops}"
LOG_FILE="${LOG_FILE:-/var/log/notes-ops.log}"

# Nếu không ghi được /var/log (chạy thử local), fallback sang /tmp.
if ! mkdir -p -- "$(dirname -- "${LOG_FILE}")" 2>/dev/null \
  || [[ ! -w "$(dirname -- "${LOG_FILE}")" ]]; then
  LOG_FILE="${TMPDIR:-/tmp}/notes-ops.log"
fi

log() {
  local level="${1:-INFO}"
  shift || true
  local ts
  ts="$(date -Is)"
  printf '%s [%s] [%s] %s\n' "${ts}" "${LOG_TAG}" "${level}" "$*" \
    | tee -a "${LOG_FILE}" >&2
}

info() { log INFO "$@"; }
warn() { log WARN "$@"; }
error() { log ERROR "$@"; }

die() {
  error "$*"
  exit 1
}

on_error() {
  local rc="${1:-1}"
  local file="${2:-unknown}"
  local line="${3:-0}"
  error "Thất bại (rc=${rc}) tại ${file}:${line}"
}

on_exit() {
  local rc=$?
  if (( rc != 0 )); then
    error "Kết thúc lỗi (rc=${rc})"
  else
    info "Kết thúc thành công"
  fi
}

setup_traps() {
  trap 'on_error "$?" "${BASH_SOURCE[0]}" "${LINENO}"' ERR
  trap 'on_exit' EXIT
}

require_root() {
  if (( EUID != 0 )); then
    die "Cần chạy bằng root/sudo"
  fi
}

require_cmd() {
  local cmd="$1"
  if ! command -v "${cmd}" >/dev/null 2>&1; then
    die "Thiếu lệnh: ${cmd}"
  fi
}

confirm() {
  local prompt="${1:-Tiếp tục?} [y/N] "
  local answer=""
  read -r -p "${prompt}" answer
  [[ "${answer}" =~ ^[Yy]$ ]]
}

with_lock() {
  local lock_file="$1"
  shift

  require_cmd flock
  mkdir -p -- "$(dirname -- "${lock_file}")"
  exec 9>"${lock_file}"
  if ! flock -n 9; then
    die "Không lấy được lock: ${lock_file}"
  fi
  "$@"
}
