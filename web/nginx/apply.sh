#!/usr/bin/env bash
# Cài đặt và cấu hình Nginx Reverse Proxy + 2 Virtual Host (app.lab, status.lab) + TLS tự ký cho Block 2.
# Phụ trách: M2 (Reverse proxy & bảo mật web)
#
# Các việc thực hiện (Block 2):
#   1. Cài đặt gói nginx, openssl (nếu thiếu); tắt default site (/etc/nginx/sites-enabled/default).
#   2. Sinh chứng chỉ tự ký X.509 v3 kèm SAN cho 2 hostname (app.lab, status.lab).
#   3. Đồng bộ cấu hình Nginx, 2 vhost (app.conf, status.conf), snippets và trang tĩnh /var/www/status.
#   4. Kiểm tra cú pháp `nginx -t` (tự rollback nếu lỗi) và kích hoạt/reload dịch vụ nginx.
#   5. Khởi chạy placeholder upstream (`python3 -m http.server 8000`) nếu cổng 8000 chưa có dịch vụ,
#      sau đó kiểm thử `curl` trên cả hai virtual host `app.lab` và `status.lab`.

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
WEB_DIR="$(cd -- "${SCRIPT_DIR}/.." && pwd)"
TLS_GEN_SCRIPT="${WEB_DIR}/tls/generate-selfsigned.sh"
STATUS_SRC_DIR="${WEB_DIR}/static/status"
PLACEHOLDER_DIR="${WEB_DIR}/static/placeholder"

NGINX_CONF_DIR="${NGINX_CONF_DIR:-/etc/nginx}"
STATUS_DEST_DIR="${STATUS_DEST_DIR:-/var/www/status}"
BACKUP_BASE="${BACKUP_BASE:-/var/backups/notes-nginx}"
PLACEHOLDER_PORT="${PLACEHOLDER_PORT:-8000}"

DRY_RUN=0
VERIFY_ONLY=0
WITH_PLACEHOLDER=1
INSTALL_PKG=1
PLACEHOLDER_PID=""
BACKUP_DIR=""

log() {
    local level="${1:-INFO}"
    shift || true
    printf '%s [m2-nginx] [%s] %s\n' "$(date -Is)" "${level}" "$*" >&2
}

die() {
    log ERROR "$*"
    exit 1
}

cleanup() {
    local rc="$?"
    if [[ -n "${PLACEHOLDER_PID}" ]] && kill -0 "${PLACEHOLDER_PID}" 2>/dev/null; then
        log INFO "Dừng tiến trình placeholder tạm thời (PID=${PLACEHOLDER_PID})"
        kill "${PLACEHOLDER_PID}" 2>/dev/null || true
        wait "${PLACEHOLDER_PID}" 2>/dev/null || true
    fi
    if (( rc != 0 )); then
        log ERROR "Kết thúc với mã lỗi rc=${rc}"
    fi
}

on_error() {
    local rc="${1:-1}"
    local line="${2:-0}"
    log ERROR "Thất bại (rc=${rc}) tại dòng ${line}"
}

trap 'on_error "$?" "${LINENO}"' ERR
trap cleanup EXIT

usage() {
    cat <<'EOF'
Triển khai và kiểm thử khung dịch vụ Nginx + TLS + 2 Virtual Host cho Block 2 (M2).

Cách dùng:
  sudo ./web/nginx/apply.sh [tùy chọn]

Tùy chọn:
  -d, --dry-run         Chỉ kiểm tra file nguồn và in kế hoạch thực thi, không sửa hệ thống
  -V, --verify          Chỉ chạy kiểm tra nginx -t, trạng thái service và curl 2 vhost
  -P, --no-placeholder  Không tự bật python3 -m http.server 8000 khi kiểm thử curl
  -n, --no-install      Không tự gọi apt-get cài đặt gói nginx/openssl nếu thiếu
  -p <port>             Cổng upstream placeholder (mặc định: 8000)
  -h, --help            Hiển thị trợ giúp này
EOF
}

args=()
for arg in "$@"; do
    case "${arg}" in
        --help) args+=("-h") ;;
        --dry-run) args+=("-d") ;;
        --verify) args+=("-V") ;;
        --no-placeholder) args+=("-P") ;;
        --no-install) args+=("-n") ;;
        *) args+=("${arg}") ;;
    esac
done
if (( ${#args[@]} > 0 )); then
    set -- "${args[@]}"
else
    set --
fi

while getopts ":dVPnp:h" opt; do
    case "${opt}" in
        d) DRY_RUN=1 ;;
        V) VERIFY_ONLY=1 ;;
        P) WITH_PLACEHOLDER=0 ;;
        n) INSTALL_PKG=0 ;;
        p) PLACEHOLDER_PORT="${OPTARG}" ;;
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

if ! [[ "${PLACEHOLDER_PORT}" =~ ^[0-9]+$ ]] || (( PLACEHOLDER_PORT <= 0 || PLACEHOLDER_PORT > 65535 )); then
    die "Cổng upstream không hợp lệ: ${PLACEHOLDER_PORT}"
fi

check_sources() {
    local required_files=(
        "${SCRIPT_DIR}/nginx.conf"
        "${SCRIPT_DIR}/sites-available/app.conf"
        "${SCRIPT_DIR}/sites-available/status.conf"
        "${SCRIPT_DIR}/snippets/proxy-headers.conf"
        "${SCRIPT_DIR}/snippets/security-headers.conf"
        "${SCRIPT_DIR}/snippets/tls.conf"
        "${STATUS_SRC_DIR}/index.html"
        "${PLACEHOLDER_DIR}/index.html"
        "${PLACEHOLDER_DIR}/healthz"
        "${TLS_GEN_SCRIPT}"
        "${WEB_DIR}/tls/openssl.cnf"
    )
    local f
    for f in "${required_files[@]}"; do
        [[ -r "${f}" && -s "${f}" ]] || die "Thiếu hoặc rỗng file nguồn bắt buộc: ${f}"
    done
}

port_listening() {
    local port="$1"
    if command -v ss >/dev/null 2>&1; then
        ss -ltnH | awk -v p=":${port}" '$4 ~ p "$" { found=1 } END { exit !found }'
    else
        return 1
    fi
}

start_placeholder_if_needed() {
    if (( WITH_PLACEHOLDER == 0 )); then
        return 0
    fi
    if port_listening "${PLACEHOLDER_PORT}"; then
        log INFO "Cổng 127.0.0.1:${PLACEHOLDER_PORT} đã có dịch vụ lắng nghe; dùng dịch vụ hiện có."
        return 0
    fi
    command -v python3 >/dev/null 2>&1 || die "Thiếu python3 để chạy upstream placeholder"
    log INFO "Khởi chạy upstream placeholder: python3 -m http.server ${PLACEHOLDER_PORT} --bind 127.0.0.1 --directory ${PLACEHOLDER_DIR}"
    python3 -m http.server "${PLACEHOLDER_PORT}" --bind 127.0.0.1 --directory "${PLACEHOLDER_DIR}" >/dev/null 2>&1 &
    PLACEHOLDER_PID="$!"

    local i
    for i in 1 2 3 4 5 6 7 8 9 10; do
        if port_listening "${PLACEHOLDER_PORT}"; then
            log INFO "Upstream placeholder sẵn sàng (PID=${PLACEHOLDER_PID}, lần thử=${i})"
            return 0
        fi
        sleep 0.2
    done
    die "Không thể khởi chạy upstream placeholder trên 127.0.0.1:${PLACEHOLDER_PORT}"
}

verify_deployment() {
    command -v nginx >/dev/null 2>&1 || die "Chưa cài đặt nginx"
    command -v curl >/dev/null 2>&1 || die "Chưa cài đặt curl"

    log INFO "Kiểm tra chứng chỉ TLS tự ký (SAN app.lab & status.lab)..."
    bash "${TLS_GEN_SCRIPT}" --verify

    log INFO "Kiểm tra cú pháp cấu hình: nginx -t"
    nginx -t

    if [[ -e "${NGINX_CONF_DIR}/sites-enabled/default" || -L "${NGINX_CONF_DIR}/sites-enabled/default" ]]; then
        die "Default site vẫn còn tồn tại tại ${NGINX_CONF_DIR}/sites-enabled/default"
    fi

    start_placeholder_if_needed

    log INFO "Kiểm tra HTTP 301 redirect sang HTTPS cho app.lab và status.lab..."
    local headers_app headers_status
    headers_app="$(curl -sSI --max-time 5 -H 'Host: app.lab' http://127.0.0.1/)"
    grep -qi '^HTTP/.* 301' <<<"${headers_app}" \
        || die "HTTP redirect app.lab không trả mã 301"
    grep -qi '^Location: https://app\.lab/' <<<"${headers_app}" \
        || die "HTTP redirect app.lab thiếu Location: https://app.lab/"

    headers_status="$(curl -sSI --max-time 5 -H 'Host: status.lab' http://127.0.0.1/)"
    grep -qi '^HTTP/.* 301' <<<"${headers_status}" \
        || die "HTTP redirect status.lab không trả mã 301"
    grep -qi '^Location: https://status\.lab/' <<<"${headers_status}" \
        || die "HTTP redirect status.lab thiếu Location: https://status.lab/"

    log INFO "Kiểm tra HTTPS vhost 1 (app.lab -> proxy 127.0.0.1:${PLACEHOLDER_PORT})..."
    curl -kfsS --tlsv1.2 --max-time 5 -H 'Host: app.lab' https://127.0.0.1/healthz >/dev/null

    local root_code
    root_code="$(curl -ksS -o /dev/null -w '%{http_code}' --max-time 5 -H 'Host: app.lab' https://127.0.0.1/)"
    if (( root_code >= 500 || root_code == 0 )); then
        die "HTTPS app.lab / trả mã lỗi ${root_code} (kiểm tra upstream 127.0.0.1:${PLACEHOLDER_PORT})"
    fi

    log INFO "Kiểm tra HTTPS vhost 2 (status.lab -> ${STATUS_DEST_DIR})..."
    curl -kfsS --tlsv1.2 --max-time 5 -H 'Host: status.lab' https://127.0.0.1/ | grep -q 'status.lab' \
        || die "Nội dung trả về từ status.lab không khớp"
    curl -kfsS --tlsv1.2 --max-time 5 -H 'Host: status.lab' https://127.0.0.1/healthz >/dev/null

    log INFO "Hoàn tất kiểm thử Block 3: Nginx + TLS 1.2/1.3 + redirect 80->443 hoạt động ổn định trên app.lab và status.lab."
}

rollback_nginx() {
    if [[ -z "${BACKUP_DIR}" || ! -d "${BACKUP_DIR}" ]]; then
        return 0
    fi
    log WARN "Phát hiện lỗi; đang khôi phục cấu hình Nginx từ ${BACKUP_DIR}..."
    if [[ -f "${BACKUP_DIR}/nginx.conf" ]]; then
        install -o root -g root -m 0644 "${BACKUP_DIR}/nginx.conf" "${NGINX_CONF_DIR}/nginx.conf"
    fi
    if [[ -d "${BACKUP_DIR}/sites-available" ]]; then
        rm -rf -- "${NGINX_CONF_DIR}/sites-available"
        cp -a -- "${BACKUP_DIR}/sites-available" "${NGINX_CONF_DIR}/sites-available"
    fi
    if [[ -d "${BACKUP_DIR}/sites-enabled" ]]; then
        rm -rf -- "${NGINX_CONF_DIR}/sites-enabled"
        cp -a -- "${BACKUP_DIR}/sites-enabled" "${NGINX_CONF_DIR}/sites-enabled"
    fi
    if [[ -d "${BACKUP_DIR}/snippets" ]]; then
        rm -rf -- "${NGINX_CONF_DIR}/snippets"
        cp -a -- "${BACKUP_DIR}/snippets" "${NGINX_CONF_DIR}/snippets"
    fi
}

check_sources

if (( DRY_RUN == 1 )); then
    log INFO "[DRY-RUN] Kiểm tra nguồn cấu hình thành công."
    log INFO "[DRY-RUN] 1. Cài đặt gói (nếu thiếu): nginx, openssl, curl"
    log INFO "[DRY-RUN] 2. Sinh chứng chỉ TLS tự ký (SAN: app.lab, status.lab) qua ${TLS_GEN_SCRIPT}"
    log INFO "[DRY-RUN] 3. Tắt default site: rm -f ${NGINX_CONF_DIR}/sites-enabled/default"
    log INFO "[DRY-RUN] 4. Cài đặt ${NGINX_CONF_DIR}/nginx.conf, sites-available/{app,status}.conf, snippets/*.conf"
    log INFO "[DRY-RUN] 5. Tạo symlink sites-enabled/{app,status}.conf và trang tĩnh ${STATUS_DEST_DIR}/index.html"
    log INFO "[DRY-RUN] 6. Chạy nginx -t, reload nginx và kiểm thử curl 2 vhost với placeholder cổng ${PLACEHOLDER_PORT}"
    bash "${TLS_GEN_SCRIPT}" --dry-run
    exit 0
fi

if (( EUID != 0 )); then
    die "Vui lòng chạy script với quyền root (sudo)."
fi

if (( VERIFY_ONLY == 1 )); then
    verify_deployment
    exit 0
fi

if (( INSTALL_PKG == 1 )); then
    missing_pkgs=()
    command -v nginx >/dev/null 2>&1 || missing_pkgs+=("nginx")
    command -v openssl >/dev/null 2>&1 || missing_pkgs+=("openssl")
    command -v curl >/dev/null 2>&1 || missing_pkgs+=("curl")
    if (( ${#missing_pkgs[@]} > 0 )); then
        log INFO "Cài đặt các gói còn thiếu: ${missing_pkgs[*]}"
        export DEBIAN_FRONTEND=noninteractive
        apt-get update -y
        apt-get install -y --no-install-recommends "${missing_pkgs[@]}"
    fi
fi

log INFO "Sinh chứng chỉ TLS tự ký kèm SAN cho app.lab và status.lab..."
bash "${TLS_GEN_SCRIPT}"

install -d -m 0700 "${BACKUP_BASE}"
BACKUP_DIR="$(mktemp -d "${BACKUP_BASE}/backup.XXXXXXXX")"
if [[ -f "${NGINX_CONF_DIR}/nginx.conf" ]]; then
    cp -a -- "${NGINX_CONF_DIR}/nginx.conf" "${BACKUP_DIR}/nginx.conf"
fi
for sub in sites-available sites-enabled snippets; do
    if [[ -d "${NGINX_CONF_DIR}/${sub}" ]]; then
        cp -a -- "${NGINX_CONF_DIR}/${sub}" "${BACKUP_DIR}/${sub}"
    fi
done
log INFO "Đã sao lưu cấu hình Nginx hiện tại vào ${BACKUP_DIR}"

install -d -o root -g root -m 0755 \
    "${NGINX_CONF_DIR}/sites-available" \
    "${NGINX_CONF_DIR}/sites-enabled" \
    "${NGINX_CONF_DIR}/snippets"

install -o root -g root -m 0644 "${SCRIPT_DIR}/nginx.conf" "${NGINX_CONF_DIR}/nginx.conf"
install -o root -g root -m 0644 "${SCRIPT_DIR}/sites-available/app.conf" "${NGINX_CONF_DIR}/sites-available/app.conf"
install -o root -g root -m 0644 "${SCRIPT_DIR}/sites-available/status.conf" "${NGINX_CONF_DIR}/sites-available/status.conf"
install -o root -g root -m 0644 "${SCRIPT_DIR}/snippets/proxy-headers.conf" "${NGINX_CONF_DIR}/snippets/proxy-headers.conf"
install -o root -g root -m 0644 "${SCRIPT_DIR}/snippets/security-headers.conf" "${NGINX_CONF_DIR}/snippets/security-headers.conf"
install -o root -g root -m 0644 "${SCRIPT_DIR}/snippets/tls.conf" "${NGINX_CONF_DIR}/snippets/tls.conf"

# Tắt default site mặc định của Ubuntu và kích hoạt 2 virtual host của đồ án
rm -f -- "${NGINX_CONF_DIR}/sites-enabled/default"
ln -sfn /etc/nginx/sites-available/app.conf "${NGINX_CONF_DIR}/sites-enabled/app.conf"
ln -sfn /etc/nginx/sites-available/status.conf "${NGINX_CONF_DIR}/sites-enabled/status.conf"

# Cài đặt trang tĩnh cho virtual host thứ 2 (status.lab)
install -d -o root -g root -m 0755 "${STATUS_DEST_DIR}"
if id www-data >/dev/null 2>&1; then
    install -o www-data -g www-data -m 0644 "${STATUS_SRC_DIR}/index.html" "${STATUS_DEST_DIR}/index.html"
else
    install -o root -g root -m 0644 "${STATUS_SRC_DIR}/index.html" "${STATUS_DEST_DIR}/index.html"
fi

if ! nginx -t; then
    rollback_nginx
    die "Kiểm tra cú pháp nginx -t thất bại; đã khôi phục cấu hình trước đó."
fi

if command -v systemctl >/dev/null 2>&1; then
    systemctl enable nginx >/dev/null 2>&1 || true
    if systemctl is-active --quiet nginx; then
        systemctl reload nginx
    else
        systemctl start nginx
    fi
fi

verify_deployment
