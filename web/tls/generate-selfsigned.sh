#!/usr/bin/env bash
# Sinh chứng chỉ TLS tự ký (Self-Signed X.509 v3 + SAN) cho Nginx trên lab-svc.
# Phụ trách: M2 (Reverse proxy & bảo mật web) — Block 2
# Lưu ý: Không bao giờ commit private key (.key) hoặc chứng chỉ sinh ra (.crt) vào Git repo.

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
VERIFY_ONLY=0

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

on_exit() {
    local rc="$?"
    if (( rc != 0 )); then
        log ERROR "Kết thúc với mã lỗi rc=${rc}"
    fi
}

trap 'on_error "$?" "${LINENO}"' ERR
trap on_exit EXIT

usage() {
    cat <<'EOF'
Sinh và kiểm tra chứng chỉ TLS tự ký kèm SAN cho app.lab và status.lab.

Cách dùng:
  generate-selfsigned.sh [tùy chọn]

Tùy chọn:
  -c <path>   Đường dẫn file cấu hình OpenSSL (mặc định: web/tls/openssl.cnf)
  -o <dir>    Thư mục lưu chứng chỉ .crt (mặc định: /etc/ssl/certs)
  -k <dir>    Thư mục lưu khóa bí mật .key (mặc định: /etc/ssl/private)
  -n <name>   Tên cơ sở của file cert/key (mặc định: lab-web)
  -d <days>   Số ngày hiệu lực (mặc định: 365)
  -f          Ghi đè nếu chứng chỉ/khóa đã tồn tại
  -V          Chỉ kiểm tra chứng chỉ/khóa hiện có (SAN app.lab, status.lab, quyền file)
  -D          Chế độ dry-run (chỉ in lệnh, không ghi file)
  -h, --help  Hiển thị trợ giúp này
EOF
}

# Hỗ trợ cờ dài trước khi xử lý bằng getopts
args=()
for arg in "$@"; do
    case "${arg}" in
        --help) args+=("-h") ;;
        --dry-run) args+=("-D") ;;
        --verify) args+=("-V") ;;
        --force) args+=("-f") ;;
        *) args+=("${arg}") ;;
    esac
done
if (( ${#args[@]} > 0 )); then
    set -- "${args[@]}"
else
    set --
fi

while getopts ":c:o:k:n:d:fVDh" opt; do
    case "${opt}" in
        c) CONFIG_FILE="${OPTARG}" ;;
        o) CERT_DIR="${OPTARG}" ;;
        k) KEY_DIR="${OPTARG}" ;;
        n) CERT_NAME="${OPTARG}" ;;
        d) DAYS="${OPTARG}" ;;
        f) FORCE=1 ;;
        V) VERIFY_ONLY=1 ;;
        D) DRY_RUN=1 ;;
        h)
            usage
            exit 0
            ;;
        :)
            die "Tùy chọn -${OPTARG} cần một giá trị (dùng --help để xem hướng dẫn)"
            ;;
        \?)
            die "Tham số không hợp lệ: -${OPTARG} (dùng --help để xem hướng dẫn)"
            ;;
    esac
done
shift $((OPTIND - 1))

if [[ $# -gt 0 ]]; then
    die "Tham số dư không hợp lệ: $* (dùng --help để xem hướng dẫn)"
fi

if ! [[ "${DAYS}" =~ ^[0-9]+$ ]] || (( DAYS <= 0 )); then
    die "Số ngày hiệu lực không hợp lệ: ${DAYS}"
fi

if ! command -v openssl >/dev/null 2>&1; then
    die "Thiếu lệnh openssl. Vui lòng cài đặt gói openssl."
fi

CERT_PATH="${CERT_DIR}/${CERT_NAME}.crt"
KEY_PATH="${KEY_DIR}/${CERT_NAME}.key"

verify_cert() {
    [[ -f "${CERT_PATH}" ]] || die "Không tìm thấy chứng chỉ: ${CERT_PATH}"
    [[ -f "${KEY_PATH}" ]] || die "Không tìm thấy khóa bí mật: ${KEY_PATH}"

    local key_mode
    key_mode="$(stat -c '%a' "${KEY_PATH}")"
    if [[ "${key_mode}" != "600" ]]; then
        die "Quyền khóa bí mật ${KEY_PATH} là ${key_mode}, yêu cầu 600"
    fi

    local san_output
    san_output="$(openssl x509 -in "${CERT_PATH}" -noout -ext subjectAltName)"
    if [[ "${san_output}" != *"DNS:app.lab"* ]] || [[ "${san_output}" != *"DNS:status.lab"* ]]; then
        die "Chứng chỉ ${CERT_PATH} thiếu SAN bắt buộc cho app.lab hoặc status.lab"
    fi

    local cert_pub key_pub
    cert_pub="$(openssl x509 -in "${CERT_PATH}" -noout -pubkey)"
    key_pub="$(openssl pkey -in "${KEY_PATH}" -pubout 2>/dev/null)"
    if [[ "${cert_pub}" != "${key_pub}" ]]; then
        die "Khóa bí mật ${KEY_PATH} không khớp với chứng chỉ ${CERT_PATH}"
    fi

    log INFO "Xác nhận chứng chỉ hợp lệ: ${CERT_PATH} (SAN: app.lab, status.lab; key mode: ${key_mode})"
    openssl x509 -in "${CERT_PATH}" -noout -subject -issuer -dates -ext subjectAltName
}

if (( VERIFY_ONLY == 1 )); then
    verify_cert
    exit 0
fi

if [[ ! -r "${CONFIG_FILE}" ]]; then
    die "Không đọc được file cấu hình OpenSSL: ${CONFIG_FILE}"
fi

if [[ -e "${CERT_PATH}" || -e "${KEY_PATH}" ]] && (( FORCE == 0 )); then
    log INFO "Chứng chỉ hoặc khóa đã tồn tại tại ${CERT_PATH} / ${KEY_PATH}; kiểm tra tính hợp lệ..."
    verify_cert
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
verify_cert
