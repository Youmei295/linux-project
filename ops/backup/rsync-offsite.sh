#!/usr/bin/env bash
# Đồng bộ bản sao lưu sang VM2 (lab-bak) qua SSH, kiểm tra checksum và dọn retention trên VM2.
# Phụ trách: M4 (CSDL & sao lưu)
# Dùng: sudo ./rsync-offsite.sh [--file PATH] [--dry-run] [--help]

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
OPS_DIR="$(cd -- "${SCRIPT_DIR}/.." && pwd)"
COMMON_LIB="${COMMON_LIB:-${OPS_DIR}/lib/common.sh}"
# Dự phòng cho bố cục cài đặt của docs/deploy-manifest.md (từng script nằm riêng trong /usr/local/bin/notes-*).
[[ -r "${COMMON_LIB}" ]] || COMMON_LIB="/usr/local/lib/notes/common.sh"
CONF_FILE="${CONF_FILE:-${OPS_DIR}/conf/backup.conf}"
[[ -r "${CONF_FILE}" ]] || CONF_FILE="/etc/notes-ops/backup.conf"
export LOG_TAG="notes-rsync"

if [[ ! -r "${COMMON_LIB}" ]]; then
  echo "Không tìm thấy thư viện chung: ${COMMON_LIB}" >&2
  exit 1
fi

# shellcheck source=/dev/null
source "${COMMON_LIB}"
setup_traps

# Giá trị mặc định (sẽ bị ghi đè nếu có trong backup.conf)
BACKUP_DIR="/var/backups/notes"
REMOTE_USER="backup"
REMOTE_HOST="192.168.56.11"
REMOTE_PORT=2222
REMOTE_DIR="/srv/backups/notes"
REMOTE_RETENTION_DAYS=14
SSH_KEY="/root/.ssh/notes_backup_ed25519"
SSH_KNOWN_HOSTS="/root/.ssh/known_hosts_backup"

if [[ -r "${CONF_FILE}" ]]; then
  # shellcheck source=/dev/null
  source "${CONF_FILE}"
fi

TARGET_FILE=""
DRY_RUN=0

usage() {
  cat <<'EOF'
Đồng bộ bản backup từ lab-svc sang lab-bak qua SSH (cổng 2222).

Cách dùng:
  rsync-offsite.sh [tùy chọn]

Tùy chọn:
  -f, --file PATH   Chỉ đẩy và kiểm tra một file .tar.gz cụ thể (kèm file .sha256)
  -d, --dry-run     Chạy thử rsync (--dry-run), không thay đổi dữ liệu trên VM2
  -h, --help        Hiển thị trợ giúp này
EOF
}

parse_args() {
  local args=()
  while (($#)); do
    case "$1" in
      --help) args+=("-h") ;;
      --dry-run) args+=("-d") ;;
      --file)
        (($# >= 2)) || die "Thiếu đường dẫn sau $1"
        args+=("-f" "$2")
        shift
        ;;
      --file=*) args+=("-f" "${1#*=}") ;;
      --)
        shift
        args+=("--" "$@")
        break
        ;;
      --*) die "Tham số không hợp lệ: $1 (xem --help)" ;;
      *) args+=("$1") ;;
    esac
    shift
  done

  if ((${#args[@]} > 0)); then
    set -- "${args[@]}"
  else
    set --
  fi

  local opt
  OPTIND=1
  while getopts ":f:dh" opt; do
    case "${opt}" in
      f) TARGET_FILE="${OPTARG}" ;;
      d) DRY_RUN=1 ;;
      h)
        usage
        exit 0
        ;;
      :) die "Tùy chọn -${OPTARG} cần giá trị (xem --help)" ;;
      \?) die "Tham số không hợp lệ: -${OPTARG} (xem --help)" ;;
    esac
  done
  shift $((OPTIND - 1))
  (($# == 0)) || die "Tham số dư không hợp lệ: $* (xem --help)"
}

parse_args "$@"

require_root
require_cmd rsync
require_cmd ssh

[[ -r "${SSH_KEY}" ]] || die "Không đọc được SSH key backup: ${SSH_KEY}"
[[ -r "${SSH_KNOWN_HOSTS}" ]] || die "Không thấy known_hosts backup: ${SSH_KNOWN_HOSTS}"

ssh_cmd="ssh -i ${SSH_KEY} -p ${REMOTE_PORT} -o BatchMode=yes -o StrictHostKeyChecking=yes -o UserKnownHostsFile=${SSH_KNOWN_HOSTS}"
ssh_opts=(-i "${SSH_KEY}" -p "${REMOTE_PORT}" -o BatchMode=yes -o StrictHostKeyChecking=yes -o "UserKnownHostsFile=${SSH_KNOWN_HOSTS}")
remote_target="${REMOTE_USER}@${REMOTE_HOST}"

files_to_sync=()
if [[ -n "${TARGET_FILE}" ]]; then
  [[ -f "${TARGET_FILE}" ]] || die "Không thấy file backup: ${TARGET_FILE}"
  [[ -f "${TARGET_FILE}.sha256" ]] || die "Thiếu file checksum: ${TARGET_FILE}.sha256"
  files_to_sync+=("${TARGET_FILE}" "${TARGET_FILE}.sha256")
else
  if [[ -d "${BACKUP_DIR}" ]]; then
    shopt -s nullglob
    files_to_sync=("${BACKUP_DIR}"/notes-*.tar.gz "${BACKUP_DIR}"/notes-*.tar.gz.sha256)
    shopt -u nullglob
  fi
  if ((${#files_to_sync[@]} == 0)); then
    if ((DRY_RUN == 1)); then
      info "[DRY-RUN] Chưa có bản backup nào trong ${BACKUP_DIR}; chỉ kiểm tra SSH và quyền ghi ${REMOTE_DIR} trên VM2"
      if ! ssh "${ssh_opts[@]}" "${remote_target}" bash -s -- "${REMOTE_DIR}" <<'REMOTE'; then
set -euo pipefail
test -d "$1" && test -w "$1"
REMOTE
        die "[DRY-RUN] Không SSH được hoặc không ghi được ${REMOTE_DIR} trên VM2"
      fi
      info "[DRY-RUN] Đường truyền SSH và quyền ghi ${REMOTE_DIR} trên VM2 OK"
      exit 0
    fi
    [[ -d "${BACKUP_DIR}" ]] || die "Không thấy thư mục backup: ${BACKUP_DIR}"
    die "Không có file notes-*.tar.gz nào trong ${BACKUP_DIR}"
  fi
fi

rsync_flags=(-az --partial-dir=.rsync-partial --chmod=F640)
if ((DRY_RUN == 1)); then
  rsync_flags+=(--dry-run --itemize-changes)
  info "[DRY-RUN] Chạy thử đồng bộ ${#files_to_sync[@]} file sang ${remote_target}:${REMOTE_DIR}"
else
  info "Đang đồng bộ ${#files_to_sync[@]} file sang ${remote_target}:${REMOTE_DIR}..."
fi

rsync "${rsync_flags[@]}" -e "${ssh_cmd}" "${files_to_sync[@]}" "${remote_target}:${REMOTE_DIR}/"

if ((DRY_RUN == 1)); then
  info "[DRY-RUN] Bỏ qua bước kiểm tra checksum và retention trên VM2"
  exit 0
fi

verify_name=""
if [[ -n "${TARGET_FILE}" ]]; then
  verify_name="$(basename -- "${TARGET_FILE}")"
else
  latest_local="$(find "${BACKUP_DIR}" -maxdepth 1 -type f -name 'notes-*.tar.gz' -print | sort -r | head -n 1 || true)"
  [[ -n "${latest_local}" ]] && verify_name="$(basename -- "${latest_local}")"
fi

info "Xác minh checksum trên VM2 (${REMOTE_HOST}) và áp dụng retention ${REMOTE_RETENTION_DAYS} ngày..."
ssh "${ssh_opts[@]}" "${remote_target}" bash -s -- "${REMOTE_DIR}" "${verify_name}" "${REMOTE_RETENTION_DAYS}" <<'REMOTE'
set -euo pipefail
remote_dir="$1"
verify_file="$2"
retention_days="$3"
retention_min=$((retention_days * 1440))

cd "${remote_dir}"
if [[ -n "${verify_file}" ]]; then
  sha256sum -c "${verify_file}.sha256"
fi

latest_remote="$(find "${remote_dir}" -maxdepth 1 -type f -name 'notes-*.tar.gz' -print | sort -r | head -n 1 || true)"
while IFS= read -r -d '' old_archive; do
  if [[ "${old_archive}" == "${latest_remote}" ]]; then
    continue
  fi
  rm -f -- "${old_archive}" "${old_archive}.sha256"
  printf 'Đã xóa bản cũ trên VM2: %s\n' "${old_archive}"
done < <(find "${remote_dir}" -maxdepth 1 -type f -name 'notes-*.tar.gz' -mmin +"${retention_min}" -print0)
REMOTE

info "Hoàn tất đồng bộ offsite sang ${REMOTE_HOST}:${REMOTE_DIR}"
