# ADR-0002 — Chọn Nginx làm Reverse Proxy và Web Server

- **Trạng thái:** Đã chốt (Block 1)
- **Ngày:** 2026-11-12
- **Người đề xuất:** M2 (Reverse proxy & bảo mật web)
- **Người tham vấn:** M1 (Hạ tầng), M3 (Ứng dụng), M5 (Tự động hóa)

## 1. Bối cảnh

Hệ thống đồ án trên VM `lab-svc` (`192.168.56.10`) cần một web server đứng trước ứng dụng nội bộ (`notes-app` lắng nghe tại `127.0.0.1:8000`) và đồng thời phục vụ tối thiểu 2 virtual host:

1. `app.lab` — Reverse proxy chuyển tiếp yêu cầu tới ứng dụng Node.js/Express tại `127.0.0.1:8000`.
2. `status.lab` — Trang trạng thái tĩnh phục vụ trực tiếp từ `/var/www/status`.

Ngoài ra, tầng web phải đảm nhiệm kết thúc kết nối TLS (TLS termination) ở cổng `443`, chuyển hướng toàn bộ HTTP (`80`) sang HTTPS (`443`), gắn các tiêu đề bảo mật (security headers), ẩn thông tin phiên bản và giới hạn tốc độ truy cập (rate limiting).

## 2. Các phương án cân nhắc

| Tiêu chí | Phương án A: Nginx | Phương án B: Apache HTTP Server (`httpd`/`apache2`) |
|---|---|---|
| Kiến trúc xử lý | Event-driven, bất đồng bộ, non-blocking I/O | Process/thread-based (`mpm_prefork` / `mpm_event`) |
| Mức tiêu thụ bộ nhớ | Rất thấp, ổn định trên VM 1 GiB RAM | Cao hơn khi số kết nối đồng thời tăng |
| Cấu hình Reverse Proxy | Ngắn gọn, trực quan với `proxy_pass` và `upstream` | Cần bật nhiều module (`mod_proxy`, `mod_proxy_http`, `mod_headers`, `mod_ssl`, `mod_rewrite`) |
| Rate Limiting | Tích hợp sẵn qua `ngx_http_limit_req_module` (`limit_req_zone`) | Cần cài và cấu hình thêm module ngoài (`mod_evasive` hoặc `mod_ratelimit`) |
| Tổ chức file cấu hình | Tách rõ `sites-available/`, `sites-enabled/`, `snippets/` | Tách `sites-available/`, nhưng tái sử dụng snippet kém gọn hơn |
| Hỗ trợ kiểm tra cú pháp | `nginx -t` nhanh, rõ ràng cho script tự động hóa (`deploy.sh`) | `apache2ctl configtest` |

## 3. Quyết định

Chọn **Nginx** (gói `nginx` chính thức trên Ubuntu 22.04 LTS Server) làm web server và reverse proxy duy nhất trên `lab-svc`.

Các thông số hợp đồng chốt cho nhóm:

- **Service systemd:** `nginx`
- **Cổng lắng nghe ngoài mạng:** `80/tcp` (chỉ dùng để trả `301 Moved Permanently` sang HTTPS) và `443/tcp` (HTTPS/TLS).
- **Virtual host 1 (`app.lab`):** cấu hình tại `web/nginx/sites-available/app.conf`, proxy tới `http://127.0.0.1:8000`.
- **Virtual host 2 (`status.lab`):** cấu hình tại `web/nginx/sites-available/status.conf`, phục vụ file tĩnh từ `/var/www/status` (nguồn repo: `web/static/status/index.html`).
- **Snippets dùng chung:**
  - `web/nginx/snippets/proxy-headers.conf` (chuyển tiếp `Host`, `X-Real-IP`, `X-Forwarded-For`, `X-Forwarded-Proto`).
  - `web/nginx/snippets/tls.conf` (cấu hình chứng chỉ, TLS 1.2/1.3, cipher).
  - `web/nginx/snippets/security-headers.conf` (cấu hình security headers dùng chung).

## 4. Hệ quả

- **Tích cực:**
  - Ứng dụng `notes-app` của M3 chỉ cần bind `127.0.0.1:8000` dưới quyền user không đặc quyền (`app`), không cần xử lý TLS hay mở cổng trực tiếp ra mạng Host-only.
  - M5 có thể dùng lệnh chuẩn `nginx -t && systemctl reload nginx` trong `ops/bin/deploy.sh` để triển khai không gián đoạn (zero-downtime reload) và tự động rollback nếu cấu hình lỗi.
  - M1 dễ dàng viết rule UFW chỉ mở `80/tcp` và `443/tcp`, kết hợp jail `fail2ban` đọc `/var/log/nginx/access.log` và `/var/log/nginx/error.log`.
- **Đánh đổi / Lưu ý:**
  - Mặc định Ubuntu bật sẵn `/etc/nginx/sites-enabled/default`; khi triển khai ở Block 2 cần xóa symlink `default` hoặc chỉ include `sites-enabled/*.conf` để tránh xung đột `default_server`.
