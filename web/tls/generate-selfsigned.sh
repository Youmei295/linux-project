#!/usr/bin/env bash
# Sinh chứng chỉ TLS tự ký (Self-Signed X.509 v3 + SAN) cho Nginx trên lab-svc.
# Phụ trách: M2 (Reverse proxy & bảo mật web)
# Lưu ý: Không bao giờ commit private key (.key) vào Git repo.

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
DEFAULT_CNF="${SCRIPT_DIR}/openssl.cnf"

CERT_DIR="${CERT_DIR:-/etc/ssl/certs}"
KEY_DIR="${KEY_DIR:-/etc/ssl/private}"
CERT_NAME="${CERT_NAME:-lab-web}"
DAYS="${DAYS:-365}"
CONFIG_FILE="${CONFIG_FILE:-${DEFAULT_CNF}}"
FORCE=0
DRY_RUN=0

log() {
    local level="${1:-INFO}"
    shift || true
    printf '%s [tls-gen] [%s] %s\n' "$(date -Is)" "${level}" "$*" >&2
}

die() {
    log ERROR "$*"
    exit 1
}

on_error() {
    local rc="${1:-1}"
    local line="${2:-0}"
    log ERROR "Thất bại (rc=${rc}) tại dòng ${line}"
}

trap 'on_error "$?" "${LINENO}"' ERR

usage() {
    cat <<'EOF'
Sinh chứng chỉ TLS tự ký kèm SAN cho app.lab và status.lab.

Cách dùng:
  generate-selfsigned.sh [tùy chọn]

Tùy chọn:
  -c <path>   Đường dẫn file cấu hình OpenSSL (mặc định: web/tls/openssl.cnf)
  -o <dir>    Thư mục lưu chứng chỉ .crt (mặc định: /etc/ssl/certs)
  -k <dir>    Thư mục lưu khóa bí mật .key (mặc định: /etc/ssl/private)
  -n <name>   Tên cơ sở của file cert/key (mặc định: lab-web)
  -d <days>   Số ngày hiệu lực (mặc định: 365)
  -f          Ghi đè nếu chứng chỉ/khóa đã tồn tại
  -D          Chế độ dry-run (chỉ in lệnh, không ghi file)
  -h, --help  Hiển thị trợ giúp này
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        -c)
            [[ $# -ge 2 ]] || die "Tùy chọn -c cần đường dẫn file cấu hình"
            CONFIG_FILE="$2"
            shift 2
            ;;
        -o)
            [[ $# -ge 2 ]] || die "Tùy chọn -o cần đường dẫn thư mục cert"
            CERT_DIR="$2"
            shift 2
            ;;
        -k)
            [[ $# -ge 2 ]] || die "Tùy chọn -k cần đường dẫn thư mục key"
            KEY_DIR="$2"
            shift 2
            ;;
        -n)
            [[ $# -ge 2 ]] || die "Tùy chọn -n cần tên file"
            CERT_NAME="$2"
            shift 2
            ;;
        -d)
            [[ $# -ge 2 ]] || die "Tùy chọn -d cần số ngày hiệu lực"
            DAYS="$2"
            shift 2
            ;;
        -f)
            FORCE=1
            shift
            ;;
        -D | --dry-run)
            DRY_RUN=1
            shift
            ;;
        -h | --help)
            usage
            exit 0
            ;;
        *)
            die "Tham số không hợp lệ: $1 (dùng --help để xem hướng dẫn)"
            ;;
    esac
done

if ! [[ "${DAYS}" =~ ^[0-9]+$ ]] || (( DAYS <= 0 )); then
    die "Số ngày hiệu lực không hợp lệ: ${DAYS}"
fi

if [[ ! -r "${CONFIG_FILE}" ]]; then
    die "Không đọc được file cấu hình OpenSSL: ${CONFIG_FILE}"
fi

if ! command -v openssl >/dev/null 2>&1; then
    die "Thiếu lệnh openssl. Vui lòng cài đặt gói openssl."
fi

CERT_PATH="${CERT_DIR}/${CERT_NAME}.crt"
KEY_PATH="${KEY_DIR}/${CERT_NAME}.key"

if [[ -e "${CERT_PATH}" || -e "${KEY_PATH}" ]] && (( FORCE == 0 )); then
    log INFO "Chứng chỉ hoặc khóa đã tồn tại tại ${CERT_PATH} / ${KEY_PATH} (dùng -f để ghi đè)."
    exit 0
fi

if (( DRY_RUN == 1 )); then
    log INFO "[DRY-RUN] Sẽ tạo thư mục: ${CERT_DIR}, ${KEY_DIR}"
    log INFO "[DRY-RUN] Sẽ chạy: openssl req -x509 -nodes -newkey rsa:2048 -days ${DAYS} -keyout ${KEY_PATH} -out ${CERT_PATH} -config ${CONFIG_FILE}"
    log INFO "[DRY-RUN] Sẽ đặt quyền: chmod 0600 ${KEY_PATH} && chmod 0644 ${CERT_PATH}"
    exit 0
fi

mkdir -p -- "${CERT_DIR}" "${KEY_DIR}"

umask 077
openssl req -x509 -nodes -newkey rsa:2048 \
    -days "${DAYS}" \
    -keyout "${KEY_PATH}" \
    -out "${CERT_PATH}" \
    -config "${CONFIG_FILE}"

chmod 0600 "${KEY_PATH}"
chmod 0644 "${CERT_PATH}"

log INFO "Đã sinh chứng chỉ: ${CERT_PATH} (0644)"
log INFO "Đã sinh khóa bí mật: ${KEY_PATH} (0600)"
openssl x509 -in "${CERT_PATH}" -noout -subject -issuer -dates -ext subjectAltName
