#!/usr/bin/env bash
# Menu CLI điều phối bộ công cụ vận hành.
# Dùng: ./menu.sh [command] [args...]
# Không tham số: mở menu tương tác.

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
COMMON_LIB="${COMMON_LIB:-${SCRIPT_DIR}/../lib/common.sh}"

if [[ ! -r "${COMMON_LIB}" ]]; then
  COMMON_LIB="/usr/local/lib/notes/common.sh"
fi
if [[ ! -r "${COMMON_LIB}" ]]; then
  echo "Không tìm thấy common.sh. Đặt COMMON_LIB hoặc deploy vào /usr/local/lib/notes/." >&2
  exit 1
fi

# shellcheck source=/dev/null
source "${COMMON_LIB}"
setup_traps

usage() {
  cat <<'EOF'
Notes ops menu

Dùng:
  menu.sh                 Mở menu tương tác
  menu.sh <command> ...   Chạy trực tiếp

Command:
  deploy                  Triển khai app/web (có rollback)
  backup                  Sao lưu DB + web + rsync
  restore -f <file>       Phục hồi từ bản backup
  healthcheck             Kiểm tra CPU/RAM/disk/port/service
  rotate-log -f <file>    Xoay vòng log
  help                    Hiển thị trợ giúp

Ví dụ:
  menu.sh deploy --dry-run
  menu.sh healthcheck
  menu.sh restore -f /var/backups/notes/notes-20261120-020000.tar.gz
EOF
}

run_tool() {
  local label="$1"
  local tool="$2"
  shift 2

  if [[ ! -e "${tool}" ]]; then
    warn "Chưa cài: ${label} (${tool})"
    return 1
  fi
  if [[ ! -x "${tool}" ]]; then
    warn "Không thực thi được ${label}: thiếu quyền +x (${tool})"
    return 1
  fi

  info "Chạy ${label}..."
  if ! "${tool}" "$@"; then
    warn "${label} thất bại"
    return 1
  fi
}

dispatch() {
  local action="$1"
  shift || true

  case "${action}" in
    deploy | 1)
      run_tool "deploy" "${SCRIPT_DIR}/deploy.sh" "$@"
      ;;
    backup | 2)
      run_tool "backup" "${SCRIPT_DIR}/../backup/backup.sh" "$@"
      ;;
    restore | 3)
      run_tool "restore" "${SCRIPT_DIR}/../backup/restore.sh" "$@"
      ;;
    healthcheck | 4)
      run_tool "healthcheck" "${SCRIPT_DIR}/healthcheck.sh" "$@"
      ;;
    rotate-log | 5)
      run_tool "rotate-log" "${SCRIPT_DIR}/rotate-logs.sh" "$@"
      ;;
    help | -h | --help)
      usage
      ;;
    *)
      warn "Lệnh không hợp lệ: ${action}"
      usage >&2
      return 1
      ;;
  esac
}

show_menu() {
  cat <<'EOF'

===== Notes Ops Menu =====
1) Deploy
2) Backup
3) Restore
4) Health-check
5) Rotate log
0) Thoát
==========================
EOF
}

if [[ $# -gt 0 ]]; then
  dispatch "$@" || exit $?
  exit 0
fi

while true; do
  show_menu
  if ! read -r -p "Chọn: " choice; then
    info "Không có input, thoát"
    break
  fi

  case "${choice}" in
    0 | q | quit | exit)
      info "Thoát menu"
      break
      ;;
    1 | deploy)
      dispatch deploy || true
      ;;
    2 | backup)
      dispatch backup || true
      ;;
    3 | restore)
      restore_file=""
      read -r -p "File backup (Enter = bản mới nhất): " restore_file || true
      if [[ -n "${restore_file}" ]]; then
        dispatch restore -f "${restore_file}" || true
      else
        dispatch restore --latest || true
      fi
      ;;
    4 | healthcheck)
      dispatch healthcheck || true
      ;;
    5 | rotate-log)
      rotate_file=""
      read -r -p "File log cần xoay: " rotate_file || true
      if [[ -z "${rotate_file}" ]]; then
        warn "Chưa nhập file log"
      else
        dispatch rotate-log -f "${rotate_file}" || true
      fi
      ;;
    help | -h | --help)
      usage
      ;;
    *)
      warn "Lựa chọn không hợp lệ: ${choice}"
      ;;
  esac
done
