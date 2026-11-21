#!/usr/bin/env bash
# Khôi phục CSDL PostgreSQL và/hoặc nội dung web từ gói backup .tar.gz.
# Phụ trách: M4 (CSDL & sao lưu)
# Dùng: sudo ./restore.sh (-f PATH | --latest) [--test-db DB] [--db-only | --web-only] [--yes] [--dry-run] [--help]

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
OPS_DIR="$(cd -- "${SCRIPT_DIR}/.." && pwd)"
COMMON_LIB="${COMMON_LIB:-${OPS_DIR}/lib/common.sh}"
# Dự phòng cho bố cục cài đặt của docs/deploy-manifest.md (từng script nằm riêng trong /usr/local/bin/notes-*).
[[ -r "${COMMON_LIB}" ]] || COMMON_LIB="/usr/local/lib/notes/common.sh"
CONF_FILE="${CONF_FILE:-${OPS_DIR}/conf/backup.conf}"
[[ -r "${CONF_FILE}" ]] || CONF_FILE="/etc/notes-ops/backup.conf"
export LOG_TAG="notes-restore"

if [[ ! -r "${COMMON_LIB}" ]]; then
  echo "Không tìm thấy thư viện chung: ${COMMON_LIB}" >&2
  exit 1
fi

# shellcheck source=/dev/null
source "${COMMON_LIB}"
setup_traps

BACKUP_DIR="/var/backups/notes"
LOCK_FILE="/run/lock/notes-backup.lock"
DB_NAME="notesdb"
DB_APP_USER="notes_app"
DB_SYS_USER="postgres"
APP_SERVICE="notes-app"
HEALTH_URL="http://127.0.0.1:8000/healthz"

if [[ -r "${CONF_FILE}" ]]; then
  # shellcheck source=/dev/null
  source "${CONF_FILE}"
fi

BACKUP_FILE=""
USE_LATEST=0
TEST_DB=""
DO_DB=1
DO_WEB=1
ASSUME_YES=0
DRY_RUN=0

# Trạng thái toàn cục để hàm finish() dọn dẹp / bật lại app dù script thoát ở bất kỳ bước nào.
EXTRACT_DIR=""
APP_STOPPED=0

finish() {
  local rc=$?
  if ((APP_STOPPED == 1)); then
    warn "Restore chưa hoàn tất nhưng ${APP_SERVICE} đang bị dừng; thử bật lại..."
    systemctl start "${APP_SERVICE}" \
      || error "KHÔNG bật lại được ${APP_SERVICE}: chạy thủ công 'systemctl start ${APP_SERVICE}'!"
  fi
  if [[ -n "${EXTRACT_DIR}" && -d "${EXTRACT_DIR}" ]]; then
    rm -rf -- "${EXTRACT_DIR}"
  fi
  if ((rc != 0)); then
    error "Kết thúc lỗi (rc=${rc})"
  else
    info "Kết thúc thành công"
  fi
}
trap finish EXIT

usage() {
  cat <<'EOF'
Khôi phục CSDL PostgreSQL và web từ bản backup .tar.gz.

Cách dùng:
  restore.sh -f /var/backups/notes/notes-YYYYMMDD-HHMMSS.tar.gz [tùy chọn]
  restore.sh --latest --test-db notesdb_test

Tùy chọn:
  -f, --file PATH       Đường dẫn file backup .tar.gz cần khôi phục
  -l, --latest          Tự chọn bản backup mới nhất trong BACKUP_DIR
  -t, --test-db NAME    Khôi phục phần DB sang một database tạm để kiểm tra (không dừng app)
  -D, --db-only         Chỉ khôi phục cơ sở dữ liệu
  -W, --web-only        Chỉ khôi phục cấu hình và nội dung web
  -y, --yes             Không hỏi xác nhận (dùng cho test tự động)
  -d, --dry-run         Kiểm tra checksum, manifest và in kế hoạch, không ghi đè dữ liệu
  -h, --help            Hiển thị trợ giúp này

Mã thoát: 0 = thành công; 1 = lỗi. Nếu restore DB lỗi, CSDL cũ được giữ nguyên
(pg_restore --single-transaction) và notes-app được bật lại.
EOF
}

parse_args() {
  local args=()
  while (($#)); do
    case "$1" in
      --help) args+=("-h") ;;
      --dry-run) args+=("-d") ;;
      --latest) args+=("-l") ;;
      --db-only) args+=("-D") ;;
      --web-only) args+=("-W") ;;
      --yes) args+=("-y") ;;
      --file)
        (($# >= 2)) || die "Thiếu đường dẫn sau $1"
        args+=("-f" "$2")
        shift
        ;;
      --file=*) args+=("-f" "${1#*=}") ;;
      --test-db)
        (($# >= 2)) || die "Thiếu tên DB tạm sau $1"
        args+=("-t" "$2")
        shift
        ;;
      --test-db=*) args+=("-t" "${1#*=}") ;;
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
  while getopts ":f:t:lDWyhd" opt; do
    case "${opt}" in
      f) BACKUP_FILE="${OPTARG}" ;;
      t) TEST_DB="${OPTARG}" ;;
      l) USE_LATEST=1 ;;
      D)
        DO_DB=1
        DO_WEB=0
        ;;
      W)
        DO_DB=0
        DO_WEB=1
        ;;
      y) ASSUME_YES=1 ;;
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

resolve_backup_file() {
  if [[ -z "${BACKUP_FILE}" && "${USE_LATEST}" == "1" ]]; then
    BACKUP_FILE="$(find "${BACKUP_DIR}" -maxdepth 1 -type f -name 'notes-*.tar.gz' -print | sort -r | head -n 1 || true)"
  fi

  if [[ -z "${BACKUP_FILE}" ]]; then
    if [[ -t 0 ]]; then
      info "Các bản backup hiện có trong ${BACKUP_DIR}:"
      find "${BACKUP_DIR}" -maxdepth 1 -type f -name 'notes-*.tar.gz' -print | sort -r | head -n 10 >&2 || true
      read -r -p "Nhập đường dẫn file backup (.tar.gz): " BACKUP_FILE
    else
      die "Thiếu tham số -f <file> hoặc --latest (xem --help)"
    fi
  fi

  [[ -f "${BACKUP_FILE}" ]] || die "Không thấy file backup: ${BACKUP_FILE}"
  [[ -f "${BACKUP_FILE}.sha256" ]] || die "Thiếu file checksum: ${BACKUP_FILE}.sha256"
}

verify_checksum_and_inspect() {
  local bdir bname
  bdir="$(dirname -- "${BACKUP_FILE}")"
  bname="$(basename -- "${BACKUP_FILE}")"

  info "Kiểm tra toàn vẹn SHA-256: ${BACKUP_FILE}.sha256..."
  if ! (cd "${bdir}" && sha256sum -c "${bname}.sha256"); then
    die "Checksum KHÔNG KHỚP; từ chối khôi phục từ file hỏng!"
  fi

  info "Giải nén kiểm tra vào thư mục tạm..."
  tar -xzf "${BACKUP_FILE}" -C "${EXTRACT_DIR}"

  if [[ -f "${EXTRACT_DIR}/MANIFEST.txt" ]]; then
    info "Thông tin MANIFEST:"
    cat "${EXTRACT_DIR}/MANIFEST.txt" >&2
  else
    warn "Không thấy MANIFEST.txt trong gói backup"
  fi
}

# Chạy lệnh PostgreSQL từ /tmp để tránh cảnh báo "could not change directory" khi gọi thủ công từ /home/admin.
run_as_db_user() {
  (cd /tmp && runuser -u "${DB_SYS_USER}" -- "$@")
}

restore_database() {
  local dump_file="$1"
  local target_db="${TEST_DB:-$DB_NAME}"

  # Số dòng bảng notes lúc backup (ghi trong MANIFEST) dùng để đối chiếu sau khi restore.
  local expected_rows
  expected_rows="$(sed -n 's/^notes_row_count=//p' "${EXTRACT_DIR}/MANIFEST.txt" 2>/dev/null | head -n 1 || true)"

  if [[ -n "${TEST_DB}" ]]; then
    info "Khởi tạo database tạm ${target_db}..."
    run_as_db_user psql -v ON_ERROR_STOP=1 -c "DROP DATABASE IF EXISTS \"${target_db}\";"
    run_as_db_user psql -v ON_ERROR_STOP=1 -c "CREATE DATABASE \"${target_db}\" ENCODING 'UTF8' TEMPLATE template0;"
    info "Đang chạy pg_restore vào ${target_db}..."
    run_as_db_user pg_restore --no-owner --no-privileges --exit-on-error -d "${target_db}" < "${dump_file}" \
      || die "pg_restore vào DB tạm ${target_db} thất bại"
  else
    info "Ngắt kết nối cũ đang bám vào ${target_db}..."
    run_as_db_user psql -d postgres -c \
      "SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname = '${target_db}' AND pid <> pg_backend_pid();" >/dev/null
    info "Đang chạy pg_restore --clean --if-exists --single-transaction --exit-on-error vào ${target_db}..."
    run_as_db_user pg_restore --clean --if-exists --single-transaction --exit-on-error -d "${target_db}" < "${dump_file}" \
      || die "pg_restore thất bại; CSDL ${target_db} được giữ nguyên nhờ --single-transaction"
  fi

  local restored_rows
  restored_rows="$(run_as_db_user psql -At -d "${target_db}" -c 'SELECT count(*) FROM notes;')"
  info "Khôi phục DB (${target_db}) xong: bảng notes có ${restored_rows} dòng"
  run_as_db_user psql -d "${target_db}" -c 'SELECT id, title, created_at FROM notes ORDER BY id;' >&2

  if [[ "${expected_rows}" =~ ^[0-9]+$ && "${restored_rows}" != "${expected_rows}" ]]; then
    die "Số dòng không khớp: MANIFEST=${expected_rows}, sau restore=${restored_rows}"
  fi

  if [[ -z "${TEST_DB}" ]]; then
    local app_priv
    app_priv="$(run_as_db_user psql -At -d "${target_db}" -c \
      "SELECT (SELECT bool_and(has_table_privilege('${DB_APP_USER}', 'public.notes', p)) FROM unnest(ARRAY['SELECT','INSERT','UPDATE','DELETE']) AS p) AND has_sequence_privilege('${DB_APP_USER}', pg_get_serial_sequence('public.notes', 'id'), 'USAGE');")"
    [[ "${app_priv}" == "t" ]] \
      || die "Role ${DB_APP_USER} thiếu quyền SELECT/INSERT/UPDATE/DELETE trên bảng notes hoặc USAGE trên sequence của notes.id sau restore"
    info "Quyền của ${DB_APP_USER}: đủ SELECT/INSERT/UPDATE/DELETE trên notes và USAGE trên sequence id"
  fi
}

restore_web() {
  info "Đang khôi phục file web vào /..."
  tar -xzf "${EXTRACT_DIR}/web/web-files.tar.gz" -C /
  if command -v nginx >/dev/null 2>&1; then
    nginx -t || die "nginx -t thất bại sau khi khôi phục web! (cert/key trong /etc/ssl KHÔNG nằm trong gói backup)"
    systemctl reload nginx || warn "Không reload được nginx"
  fi
}

start_app_and_check() {
  info "Khởi động lại ${APP_SERVICE}..."
  systemctl start "${APP_SERVICE}"
  APP_STOPPED=0
  if command -v curl >/dev/null 2>&1; then
    local ok=0
    for _ in {1..10}; do
      if curl -fsS --max-time 3 "${HEALTH_URL}" >/dev/null 2>&1; then
        ok=1
        break
      fi
      sleep 1
    done
    ((ok == 1)) || die "Ứng dụng không phản hồi tại ${HEALTH_URL} sau khi restore!"
    info "Ứng dụng đã khỏe trở lại (${HEALTH_URL})"
  fi
}

run_restore() {
  resolve_backup_file

  if [[ -n "${TEST_DB}" ]]; then
    if ((DO_DB == 0)); then
      die "Không thể kết hợp --test-db với --web-only"
    fi
    if ! [[ "${TEST_DB}" =~ ^[a-zA-Z_][a-zA-Z0-9_]*$ ]]; then
      die "Tên database tạm không hợp lệ: ${TEST_DB}"
    fi
    if [[ "${TEST_DB}" == "${DB_NAME}" ]]; then
      die "--test-db không được trùng với DB thật (${DB_NAME})"
    fi
    DO_WEB=0
  fi

  EXTRACT_DIR="$(mktemp -d /tmp/notes-restore.XXXXXXXX)"
  verify_checksum_and_inspect

  local dump_file="${EXTRACT_DIR}/db/${DB_NAME}.dump"
  local web_tar="${EXTRACT_DIR}/web/web-files.tar.gz"

  if ((DO_DB == 1)); then
    [[ -s "${dump_file}" ]] || die "Không thấy dump DB trong gói backup: db/${DB_NAME}.dump"
    require_cmd pg_restore
    require_cmd psql
    require_cmd runuser
    pg_restore -l "${dump_file}" >/dev/null || die "File dump DB không hợp lệ"
  fi

  if ((DO_WEB == 1)) && [[ ! -f "${web_tar}" ]]; then
    warn "Gói backup không có web/web-files.tar.gz; bỏ qua phần web"
    DO_WEB=0
  fi

  if ((DO_DB == 0 && DO_WEB == 0)); then
    die "Không có thành phần nào để khôi phục (DB và web đều bị tắt hoặc thiếu trong gói backup)"
  fi

  if ((DRY_RUN == 1)); then
    info "[DRY-RUN] Checksum và cấu trúc gói OK. Đích DB: ${TEST_DB:-$DB_NAME}, web=${DO_WEB}"
    return 0
  fi

  if [[ -z "${TEST_DB}" && "${ASSUME_YES}" != "1" ]]; then
    confirm "CẢNH BÁO: Sẽ ghi đè dữ liệu hiện tại của ${DB_NAME}/web từ ${BACKUP_FILE}. Tiếp tục?" \
      || die "Người dùng hủy thao tác khôi phục"
  fi

  if [[ -z "${TEST_DB}" ]] && ((DO_DB == 1)) && command -v systemctl >/dev/null 2>&1; then
    if systemctl is-active --quiet "${APP_SERVICE}"; then
      info "Dừng tạm ${APP_SERVICE} để tránh ghi chồng khi restore..."
      systemctl stop "${APP_SERVICE}"
      APP_STOPPED=1
    fi
  fi

  if ((DO_DB == 1)); then
    restore_database "${dump_file}"
  fi

  if ((DO_WEB == 1)); then
    restore_web
  fi

  if ((APP_STOPPED == 1)); then
    start_app_and_check
  fi

  info "Khôi phục hoàn tất"
}

parse_args "$@"
require_root
require_cmd tar
require_cmd sha256sum

with_lock "${LOCK_FILE}" run_restore
