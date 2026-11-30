#!/usr/bin/env bash
# Đóng gói sản phẩm nộp: báo cáo PDF, script, cấu hình, README và MANIFEST.
# Không đưa .env, private key, chứng chỉ/khóa TLS, backup hay node_modules vào gói.
#
# Dùng: tools/package-submission.sh [-n TÊN] [-o THƯ_MỤC] [-s] [-h]

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "${SCRIPT_DIR}/.." && pwd)"

NAME="${SUBMISSION_NAME:-MSSV1_MSSV2_MSSV3_MSSV4_MSSV5}"
OUT_DIR="${DIST_DIR:-${REPO_ROOT}/dist}"
REQUIRE_REPORT=true
REPORT_FILE=""
STAGING=""

log()  { printf '[package] %s\n' "$*" >&2; }
warn() { printf '[package] WARN: %s\n' "$*" >&2; }
die()  { printf '[package] ERROR: %s\n' "$*" >&2; exit 1; }

usage() {
  cat <<'EOF'
Đóng gói sản phẩm nộp của đồ án.

Dùng:
  tools/package-submission.sh [-n TÊN] [-o THƯ_MỤC] [-r FILE.pdf] [-s] [-h]

Tùy chọn:
  -n TÊN     Tên gói, mặc định MSSV1_MSSV2_MSSV3_MSSV4_MSSV5
  -o THƯ_MỤC Thư mục đầu ra, mặc định dist/
  -r FILE    File PDF báo cáo, không cần thư mục docs/
  -s         Cho phép thiếu PDF báo cáo (dùng cho gói nháp)
  -h         Trợ giúp

Gói gồm:
  - README.md, VERSION, CHANGELOG.md, Makefile
  - toàn bộ file .sh không rỗng (trừ file bị loại)
  - cấu hình web/, app/, database/, security/, ops/, infra/
  - báo cáo PDF trong docs/report/
  - MANIFEST.txt chứa SHA-256 từng file

Không gồm: .env, app.env, *.key, *.pem, id_*, node_modules, dist, backup.
EOF
}

rc=0
trap 'rc=$?; if (( rc != 0 )); then printf "[package] ERROR tại dòng %s (rc=%s)\n" "$LINENO" "$rc" >&2; fi' ERR
trap '[[ -n "${STAGING}" && -d "${STAGING}" ]] && rm -rf -- "${STAGING}"' EXIT

while getopts ":n:o:r:sh" opt; do
  case "${opt}" in
    n) NAME="${OPTARG}" ;;
    o) OUT_DIR="${OPTARG}" ;;
    r) REPORT_FILE="${OPTARG}" ;;
    s) REQUIRE_REPORT=false ;;
    h) usage; exit 0 ;;
    :) die "Tùy chọn -${OPTARG} cần giá trị" ;;
    \?) die "Tùy chọn không hợp lệ: -${OPTARG}" ;;
  esac
done
shift $((OPTIND - 1))
if [[ $# -gt 0 ]]; then
  die "Tham số dư: $*"
fi

NAME="${NAME%.tar.gz}"
[[ "${NAME}" =~ ^[A-Za-z0-9._-]+$ ]] || die "Tên gói không hợp lệ: ${NAME}"

for cmd in cp find mkdir sha256sum sort tar xargs; do
  command -v "${cmd}" >/dev/null 2>&1 || die "Thiếu lệnh: ${cmd}"
done

STAGING="$(mktemp -d "${TMPDIR:-/tmp}/notes-submission.XXXXXX")"
DEST="${STAGING}/${NAME}"
mkdir -p "${DEST}" "${OUT_DIR}/"

is_excluded() {
  local rel="$1"
  case "${rel}" in
    *.env|*.key|*.pem|*/id_rsa|*/id_ed25519|*/id_ecdsa|*/node_modules/*|*/dist/*|*/.git/*|*/backups/*|*.tar.gz|*.dump|*.sha256|*.log)
      return 0 ;;
  esac
  return 1
}

copy_file() {
  local rel="$1"
  [[ -s "${REPO_ROOT}/${rel}" ]] || return 0
  is_excluded "${rel}" && return 0
  mkdir -p "${DEST}/$(dirname -- "${rel}")"
  cp -p -- "${REPO_ROOT}/${rel}" "${DEST}/${rel}"
}

copy_tree() {
  local dir="$1"
  [[ -d "${REPO_ROOT}/${dir}" ]] || return 0
  while IFS= read -r -d '' rel; do
    copy_file "${rel}"
  done < <(cd "${REPO_ROOT}" && find "${dir}" -type f -size +0c -print0)
}

log "Đóng gói ${NAME}"
copy_file README.md
copy_file VERSION
copy_file CHANGELOG.md
copy_file Makefile

for dir in infra security web app database ops tests tools; do
  copy_tree "${dir}"
done

for rel in \
  docs/architecture.md \
  docs/contracts.md \
  docs/deploy-manifest.md \
  docs/01-phan-cong-thanh-vien.md \
  docs/06-file-ownership.md \
  docs/runbooks/00-cai-dat-tu-dau.md \
  docs/runbooks/01-trien-khai.md \
  docs/runbooks/02-sao-luu-khoi-phuc.md \
  docs/runbooks/03-demo.md \
  docs/decisions/ADR-0002-chon-web-server.md \
  docs/decisions/ADR-0004-tls-tu-ky.md \
  docs/decisions/ADR-0005-backup-retention.md; do
  copy_file "${rel}"
done

report_count=0
if [[ -n "${REPORT_FILE}" ]]; then
  [[ -s "${REPORT_FILE}" ]] || die "Không thấy PDF báo cáo: ${REPORT_FILE}"
  [[ "${REPORT_FILE,,}" == *.pdf ]] || die "File báo cáo phải là .pdf: ${REPORT_FILE}"
  cp -p -- "${REPORT_FILE}" "${DEST}/report.pdf"
  report_count=1
else
  if [[ -d "${REPO_ROOT}/docs/report" ]]; then
    while IFS= read -r -d '' pdf; do
      rel="${pdf#"${REPO_ROOT}/"}"
      copy_file "${rel}"
      report_count=$((report_count + 1))
    done < <(find "${REPO_ROOT}/docs/report" -type f -name '*.pdf' -size +0c -print0)
  fi
fi

if (( report_count == 0 )); then
  if [[ "${REQUIRE_REPORT}" == true ]]; then
    die "Chưa có PDF báo cáo. Dùng -r FILE.pdf hoặc -s nếu muốn tạo gói nháp."
  fi
  warn "Không có PDF báo cáo; tạo gói nháp theo -s."
fi

# Bỏ file rỗng còn sót (ví dụ .gitkeep, script placeholder)
find "${DEST}" -type f -empty -delete
find "${DEST}" -type d -empty -delete 2>/dev/null || true

# MANIFEST: đường dẫn tương đối từ thư mục gốc của gói
{
  printf 'submission=%s\n' "${NAME}"
  printf 'created=%s\n' "$(date -Is)"
  printf 'git_commit=%s\n' "$(git -C "${REPO_ROOT}" rev-parse --short HEAD 2>/dev/null || echo unknown)"
  printf 'files:\n'
  ( cd "${DEST}" && find . -type f ! -name MANIFEST.txt -print0 \
      | sort -z | xargs -0 -r sha256sum )
} > "${DEST}/MANIFEST.txt"

ARCHIVE="${OUT_DIR}/${NAME}.tar.gz"
tar -czf "${ARCHIVE}" -C "${STAGING}" "${NAME}"

[[ -s "${ARCHIVE}" ]] || die "Tạo gói thất bại: ${ARCHIVE}"
log "Đã tạo: ${ARCHIVE}"
log "Kích thước: $(du -h "${ARCHIVE}" | awk '{print $1}')"
log "Số file: $(tar -tzf "${ARCHIVE}" | grep -vc '/$' || true)"
log "Kiểm tra gói: tools/verify-submission.sh -f ${ARCHIVE}"
