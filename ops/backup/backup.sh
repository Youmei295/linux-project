#!/usr/bin/env bash
# Sao lưu CSDL PostgreSQL + cấu hình/nội dung web, tạo checksum, xoay retention và đẩy sang VM2.
# Phụ trách: M4 (CSDL & sao lưu)
# Dùng: sudo ./backup.sh [--db] [--web] [--no-rsync] [--dry-run] [--help]

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
OPS_DIR="$(cd -- "${SCRIPT_DIR}/.." && pwd)"
COMMON_LIB="${COMMON_LIB:-${OPS_DIR}/lib/common.sh}"
# Dự phòng cho bố cục cài đặt của docs/deploy-manifest.md (từng script nằm riêng trong /usr/local/bin/notes-*).
[[ -r "${COMMON_LIB}" ]] || COMMON_LIB="/usr/local/lib/notes/common.sh"
CONF_FILE="${CONF_FILE:-${OPS_DIR}/conf/backup.conf}"
[[ -r "${CONF_FILE}" ]] || CONF_FILE="/etc/notes-ops/backup.conf"
RSYNC_SCRIPT="${SCRIPT_DIR}/rsync-offsite.sh"
[[ -x "${RSYNC_SCRIPT}" ]] || RSYNC_SCRIPT="/usr/local/bin/notes-rsync-offsite"
export LOG_TAG="notes-backup"

if [[ ! -r "${COMMON_LIB}" ]]; then
  echo "Không tìm thấy thư viện chung: ${COMMON_LIB}" >&2
  exit 1
fi

# shellcheck source=/dev/null
source "${COMMON_LIB}"
setup_traps

# Thư mục tạm chứa dữ liệu trước khi đóng gói; luôn được dọn khi script kết thúc (kể cả khi lỗi).
STAGE_DIR=""

finish() {
  local rc=$?
  if [[ -n "${STAGE_DIR}" && -d "${STAGE_DIR}" ]]; then
    rm -rf -- "${STAGE_DIR}"
  fi
  if ((rc != 0)); then
    error "Kết thúc lỗi (rc=${rc})"
  else
    info "Kết thúc thành công"
  fi
}
trap finish EXIT

BACKUP_DIR="/var/backups/notes"
RETENTION_DAYS=7
MIN_FREE_MB=512
LOCK_FILE="/run/lock/notes-backup.lock"
DB_NAME="notesdb"
DB_SYS_USER="postgres"
WEB_ARCHIVE_PATHS=("etc/nginx" "var/www/status")

if [[ -r "${CONF_FILE}" ]]; then
  # shellcheck source=/dev/null
  source "${CONF_FILE}"
fi

DO_DB=0
DO_WEB=0
DO_RSYNC=1
DRY_RUN=0
EXPLICIT_PARTS=0

usage() {
  cat <<'EOF'
Sao lưu hệ thống Notes App (PostgreSQL + Web + rsync sang VM2).

Cách dùng:
  backup.sh [tùy chọn]
  (Không truyền --db/--web: mặc định sao lưu cả DB và web rồi rsync sang VM2.)

Tùy chọn:
  -D, --db         Chỉ sao lưu cơ sở dữ liệu PostgreSQL
  -W, --web        Chỉ sao lưu cấu hình và nội dung web
  -N, --no-rsync   Chỉ lưu tại chỗ, không đẩy sang lab-bak
  -d, --dry-run    Kiểm tra điều kiện (đĩa, SSH/rsync) và in kế hoạch, không tạo file backup
  -h, --help       Hiển thị trợ giúp này

Mã thoát: 0 = thành công; 1 = lỗi (xem log: journalctl -u notes-backup.service).
EOF
}

parse_args() {
  local args=()
  while (($#)); do
    case "$1" in
      --help) args+=("-h") ;;
      --dry-run) args+=("-d") ;;
      --db) args+=("-D") ;;
      --web) args+=("-W") ;;
      --no-rsync) args+=("-N") ;;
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
  while getopts ":DWNdh" opt; do
    case "${opt}" in
      D)
        DO_DB=1
        EXPLICIT_PARTS=1
        ;;
      W)
        DO_WEB=1
        EXPLICIT_PARTS=1
        ;;
      N) DO_RSYNC=0 ;;
      d) DRY_RUN=1 ;;
      h)
        usage
        exit 0
        ;;
      \?) die "Tham số không hợp lệ: -${OPTARG} (xem --help)" ;;
    esac
  done
  shift $((OPTIND - 1))
  (($# == 0)) || die "Tham số dư không hợp lệ: $* (xem --help)"

  if ((EXPLICIT_PARTS == 0)); then
    DO_DB=1
    DO_WEB=1
  fi
}

# Chạy lệnh PostgreSQL từ /tmp để tránh cảnh báo "could not change directory" khi gọi thủ công từ /home/admin.
run_as_db_user() {
  (cd /tmp && runuser -u "${DB_SYS_USER}" -- "$@")
}

check_disk_space() {
  local check_dir="${BACKUP_DIR}"
  while [[ ! -d "${check_dir}" ]]; do
    check_dir="$(dirname -- "${check_dir}")"
  done
  local avail_mb
  avail_mb="$(df -Pm "${check_dir}" | awk 'NR==2 {print $4}')"
  if ((avail_mb < MIN_FREE_MB)); then
    die "Không đủ dung lượng đĩa tại ${check_dir}: còn ${avail_mb} MiB, yêu cầu >= ${MIN_FREE_MB} MiB"
  fi
  info "Dung lượng trống tại ${check_dir}: ${avail_mb} MiB (đạt ngưỡng >= ${MIN_FREE_MB} MiB)"
}

# Xóa bản cũ hơn RETENTION_DAYS x 24 giờ (tính theo mtime), luôn giữ lại bản mới nhất.
apply_retention() {
  local latest_file
  latest_file="$(find "${BACKUP_DIR}" -maxdepth 1 -type f -name 'notes-*.tar.gz' -print | sort -r | head -n 1 || true)"

  local removed=0
  local old_file
  while IFS= read -r -d '' old_file; do
    if [[ "${old_file}" == "${latest_file}" ]]; then
      warn "Giữ lại bản mới nhất dù quá ${RETENTION_DAYS} ngày: ${old_file}"
      continue
    fi
    rm -f -- "${old_file}" "${old_file}.sha256"
    info "Retention: đã xóa bản cũ ${old_file}"
    removed=$((removed + 1))
  done < <(find "${BACKUP_DIR}" -maxdepth 1 -type f -name 'notes-*.tar.gz' -mmin +"$((RETENTION_DAYS * 1440))" -print0)

  info "Retention hoàn tất: đã xóa ${removed} bản cũ hơn ${RETENTION_DAYS} ngày"
}

run_backup() {
  local ts archive_name archive_path
  ts="$(date +%Y%m%d-%H%M%S)"
  archive_name="notes-${ts}.tar.gz"
  archive_path="${BACKUP_DIR}/${archive_name}"

  check_disk_space

  if ((DRY_RUN == 1)); then
    info "[DRY-RUN] Kế hoạch backup: file=${archive_path}, db=${DO_DB}, web=${DO_WEB}, rsync=${DO_RSYNC}, retention=${RETENTION_DAYS}d"
    if ((DO_RSYNC == 1)); then
      [[ -x "${RSYNC_SCRIPT}" ]] || die "[DRY-RUN] Không thấy script thực thi ${RSYNC_SCRIPT}"
      bash "${RSYNC_SCRIPT}" --dry-run \
        || die "[DRY-RUN] Kiểm tra rsync sang VM2 thất bại (SSH/key/known_hosts/dung lượng?)"
    fi
    return 0
  fi

  install -d -o root -g root -m 0750 "${BACKUP_DIR}"
  STAGE_DIR="$(mktemp -d "${BACKUP_DIR}/.staging.XXXXXXXX")"

  local note_rows="N/A"
  if ((DO_DB == 1)); then
    require_cmd pg_dump
    require_cmd runuser
    mkdir -p "${STAGE_DIR}/db"
    info "Đang dump PostgreSQL (${DB_NAME}) bằng pg_dump -Fc..."
    run_as_db_user pg_dump -Fc "${DB_NAME}" > "${STAGE_DIR}/db/${DB_NAME}.dump" \
      || die "pg_dump thất bại cho database ${DB_NAME}"
    [[ -s "${STAGE_DIR}/db/${DB_NAME}.dump" ]] || die "File dump rỗng: ${DB_NAME}.dump"
    note_rows="$(run_as_db_user psql -At -d "${DB_NAME}" -c 'SELECT count(*) FROM notes;' 2>/dev/null || echo 'unknown')"
    info "Dump DB xong (số dòng bảng notes: ${note_rows})"
  fi

  if ((DO_WEB == 1)); then
    mkdir -p "${STAGE_DIR}/web"
    local existing_web=()
    local rel_path
    for rel_path in "${WEB_ARCHIVE_PATHS[@]}"; do
      if [[ -e "/${rel_path}" ]]; then
        existing_web+=("${rel_path}")
      else
        warn "Bỏ qua đường dẫn web không tồn tại: /${rel_path}"
      fi
    done
    if ((${#existing_web[@]} > 0)); then
      info "Đang nén dữ liệu web: ${existing_web[*]}..."
      tar -czf "${STAGE_DIR}/web/web-files.tar.gz" -C / "${existing_web[@]}" \
        || die "Nén dữ liệu web thất bại"
    else
      warn "Không có đường dẫn web nào tồn tại để sao lưu"
    fi
  fi

  {
    printf 'timestamp=%s\n' "$(date -Is)"
    printf 'hostname=%s\n' "$(hostname -f 2>/dev/null || hostname)"
    printf 'archive=%s\n' "${archive_name}"
    printf 'include_db=%s\n' "${DO_DB}"
    printf 'include_web=%s\n' "${DO_WEB}"
    printf 'db_name=%s\n' "${DB_NAME}"
    printf 'notes_row_count=%s\n' "${note_rows}"
    printf '\n[sha256_inner]\n'
    (cd "${STAGE_DIR}" && find . -type f ! -name 'MANIFEST.txt' -print0 | sort -z | xargs -0 -r sha256sum)
  } > "${STAGE_DIR}/MANIFEST.txt"

  info "Đang đóng gói ${archive_path}..."
  if ! tar -czf "${archive_path}" -C "${STAGE_DIR}" .; then
    rm -f -- "${archive_path}"
    die "Đóng gói ${archive_path} thất bại"
  fi
  chmod 0640 "${archive_path}"
  rm -rf -- "${STAGE_DIR}"
  STAGE_DIR=""

  (
    cd "${BACKUP_DIR}"
    sha256sum "${archive_name}" > "${archive_name}.sha256"
    chmod 0640 "${archive_name}.sha256"
  )
  info "Đã tạo checksum: ${archive_path}.sha256"

  apply_retention

  if ((DO_RSYNC == 1)); then
    [[ -x "${RSYNC_SCRIPT}" ]] || die "Không thấy script thực thi ${RSYNC_SCRIPT}; không đẩy được sang VM2"
    bash "${RSYNC_SCRIPT}" --file "${archive_path}"
  fi

  info "Sao lưu hoàn tất: ${archive_path}"
}

parse_args "$@"
require_root
require_cmd tar
require_cmd sha256sum
require_cmd df

with_lock "${LOCK_FILE}" run_backup
