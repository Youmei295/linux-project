#!/usr/bin/env bash
# Kiểm tra gói nộp: cấu trúc, script, cấu hình, báo cáo PDF và MANIFEST.
# Dùng: tools/verify-submission.sh [-f GÓI.tar.gz] [-h]

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "${SCRIPT_DIR}/.." && pwd)"

ARCHIVE=""
TMP=""
ROOT=""
errors=0
checks=0

log()  { printf '[verify] %s\n' "$*" >&2; }
ok()   { checks=$((checks + 1)); printf '[verify] OK: %s\n' "$*" >&2; }
fail() { errors=$((errors + 1)); printf '[verify] FAIL: %s\n' "$*" >&2; }

usage() {
  cat <<'EOF'
Kiểm tra gói nộp của đồ án.

Dùng:
  tools/verify-submission.sh [-f GÓI.tar.gz] [-h]

Tùy chọn:
  -f GÓI     File .tar.gz cần kiểm tra; mặc định lấy gói mới nhất trong dist/
  -h         Trợ giúp

Nội dung kiểm tra:
  - README đủ mục thông tin nhóm/kiến trúc/cách tái tạo
  - Có ít nhất một PDF báo cáo
  - Script .sh không rỗng, có shebang
  - Có cấu hình web/app/DB/security/UFW
  - Không có .env, private key, cert/key TLS, backup, node_modules
  - MANIFEST.txt và checksum khớp
EOF
}

rc=0
trap 'rc=$?; if (( rc != 0 )); then printf "[verify] ERROR tại dòng %s (rc=%s)\n" "$LINENO" "$rc" >&2; fi' ERR
cleanup() {
  [[ -n "${TMP}" && -d "${TMP}" ]] && rm -rf -- "${TMP}"
}
trap cleanup EXIT

while getopts ":f:h" opt; do
  case "${opt}" in
    f) ARCHIVE="${OPTARG}" ;;
    h) usage; exit 0 ;;
    :) fail "Tùy chọn -${OPTARG} cần giá trị"; exit 1 ;;
    \?) fail "Tùy chọn không hợp lệ: -${OPTARG}"; exit 1 ;;
  esac
done
shift $((OPTIND - 1))
if [[ $# -gt 0 ]]; then
  fail "Tham số dư: $*"; exit 1
fi

if [[ -z "${ARCHIVE}" ]]; then
  ARCHIVE="$(find "${REPO_ROOT}/dist" -maxdepth 1 -type f -name '*.tar.gz' -printf '%T@ %p\n' 2>/dev/null \
    | sort -rn | head -n 1 | awk '{print $2}')"
fi
[[ -n "${ARCHIVE}" ]] || { fail "Không tìm thấy gói .tar.gz trong dist/"; exit 1; }
[[ -s "${ARCHIVE}" ]] || { fail "Gói rỗng hoặc không tồn tại: ${ARCHIVE}"; exit 1; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/notes-verify.XXXXXX")"
tar -xzf "${ARCHIVE}" -C "${TMP}"
ROOT="$(find "${TMP}" -mindepth 1 -maxdepth 1 -type d -print -quit)"
[[ -n "${ROOT}" && -d "${ROOT}" ]] || { fail "Gói không có thư mục gốc"; exit 1; }

log "Kiểm tra ${ARCHIVE}"

check_file() {
  local rel="$1"
  if [[ -s "${ROOT}/${rel}" ]]; then
    ok "có ${rel}"
  else
    fail "thiếu hoặc rỗng: ${rel}"
  fi
}

for rel in \
  README.md \
  MANIFEST.txt \
  ops/bin/deploy.sh \
  ops/bin/healthcheck.sh \
  ops/bin/notify.sh \
  ops/bin/rotate-logs.sh \
  ops/backup/backup.sh \
  ops/backup/restore.sh \
  ops/backup/rsync-offsite.sh \
  security/firewall/ufw/apply.sh \
  security/firewall/ufw/user.rules \
  web/nginx/nginx.conf \
  web/nginx/sites-available/app.conf \
  web/nginx/sites-available/status.conf \
  app/systemd/notes-app.service \
  app/env/app.env.example \
  database/postgres/pg_hba.conf \
  database/postgres/conf.d/10-lab.conf \
  security/fail2ban/jail.d/sshd.local \
  security/fail2ban/jail.d/nginx.local \
  security/auditd/rules.d/10-identity.rules; do
  check_file "${rel}"
done

# README phải có 3 mục bắt buộc
if grep -q '^## 1\. Thông tin nhóm' "${ROOT}/README.md" \
  && grep -q '^## 3\. Kiến trúc' "${ROOT}/README.md" \
  && grep -q '^## 4\. Cách tái tạo' "${ROOT}/README.md"; then
  ok "README có thông tin nhóm, kiến trúc, cách tái tạo"
else
  fail "README thiếu mục thông tin nhóm/kiến trúc/cách tái tạo"
fi
if grep -qiE 'FastAPI|Block 1 — scaffold|tools/.*chưa implement' "${ROOT}/README.md"; then
  fail "README còn nội dung cũ/placeholder"
else
  ok "README không còn nội dung cũ"
fi

# Báo cáo PDF
pdf_count="$(find "${ROOT}" -type f -name '*.pdf' -size +0c 2>/dev/null | wc -l)"
if (( pdf_count > 0 )); then
  ok "có ${pdf_count} PDF báo cáo"
else
  fail "không có PDF báo cáo"
fi

# Script: không rỗng, có shebang
script_errors=0
while IFS= read -r -d '' script; do
  rel="${script#"${ROOT}/"}"
  if [[ ! -s "${script}" ]]; then
    fail "script rỗng: ${rel}"; script_errors=$((script_errors + 1)); continue
  fi
  if [[ "$(head -n 1 "${script}")" != '#!'* ]]; then
    fail "script thiếu shebang: ${rel}"; script_errors=$((script_errors + 1))
  fi
done < <(find "${ROOT}" -type f -name '*.sh' -print0)
(( script_errors == 0 )) && ok "tất cả script .sh có shebang và không rỗng"

# File rỗng
empty="$(find "${ROOT}" -type f -empty ! -name '.gitkeep' -print -quit)"
if [[ -z "${empty}" ]]; then
  ok "không có file rỗng"
else
  fail "có file rỗng: ${empty#"${ROOT}/"}"
fi

# File bị cấm
forbidden=0
while IFS= read -r -d '' f; do
  fail "file bị cấm trong gói: ${f#"${ROOT}/"}"
  forbidden=$((forbidden + 1))
done < <(find "${ROOT}" -type f \( \
  -name '.env' -o -name 'app.env' -o -name '*.key' -o -name '*.pem' \
  -o -name 'id_rsa' -o -name 'id_ed25519' -o -name 'id_ecdsa' \
  -o -name '*.dump' -o -name '*.backup' -o -name '*.tar.gz' -o -name '*.sha256' \) -print0)
(( forbidden == 0 )) && ok "không có .env/private key/backup"

# MANIFEST checksum
if [[ -s "${ROOT}/MANIFEST.txt" ]]; then
  if (cd "${ROOT}" && grep -E '^[0-9a-f]{64}  ' MANIFEST.txt | sha256sum -c - >/dev/null 2>&1); then
    ok "MANIFEST checksum khớp"
  else
    fail "MANIFEST checksum không khớp"
  fi
else
  fail "MANIFEST.txt rỗng hoặc thiếu"
fi

log "Kết quả: ${checks} OK, ${errors} FAIL"
if (( errors > 0 )); then
  exit 1
fi
log "PASS: gói nộp đạt kiểm tra cơ bản"
