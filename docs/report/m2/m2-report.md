---
title: "Báo cáo đồ án Linux & Ứng dụng"
subtitle: "Phần M2 — Web, TLS và bảo mật web"
author: "Lê Tấn Tài — 24120433"
date: "2026-11-30"
lang: vi
---

<!-- markdownlint-disable MD025 -->

# Chương 2 — Web, TLS và bảo mật web

**Người viết:** M2 — Lê Tấn Tài (MSSV: 24120433)
**Trạng thái:** `[x]`

## 2.1. Kiến trúc Reverse Proxy và cơ chế định tuyến 2 Virtual Host

Hệ thống sử dụng **Nginx** trên máy ảo `lab-svc` (`192.168.56.10`) làm điểm tiếp nhận duy nhất cho toàn bộ lưu lượng HTTP/HTTPS. So với mô hình tạo tiến trình hoặc luồng riêng cho từng kết nối, kiến trúc event-driven bất đồng bộ của Nginx chỉ cần một master process và một worker process (~16 MB RAM) để xử lý đồng thời hàng trăm kết nối mà không gây quá tải trên VM có bộ nhớ giới hạn. Việc đặt Nginx làm reverse proxy còn tách biệt hoàn toàn tầng mạng bên ngoài với ứng dụng Node.js phía sau: tiến trình `notes-app` chỉ cần chạy dưới quyền user không đặc quyền và lắng nghe cục bộ tại `127.0.0.1:8000`, không phải tự mở cổng dưới 1024 hay xử lý chứng chỉ số.

Khi gói tin đi vào cổng `443`, Nginx giải mã TLS rồi dựa vào trường `Host` (kết hợp tên miền trong phiên TLS) để định tuyến yêu cầu sang một trong hai virtual host độc lập trên cùng một dịch vụ:

| Virtual host | Cổng | Cơ chế xử lý & đích chuyển tiếp | Method hợp lệ | Log riêng |
|---|---|---|---|---|
| `app.lab` | `80` → `443` | Reverse proxy tới cụm upstream `127.0.0.1:8000` (`keepalive 16`) | `GET`, `HEAD`, `POST` (khác trả `405`) | `app.access` / `app.error` |
| `status.lab` | `80` → `443` | Phục vụ tệp tĩnh trực tiếp từ `/var/www/status` và endpoint `/healthz` | `GET`, `HEAD` (khác trả `405`) | `status.access` / `status.error` |

Bên dưới cơ chế định tuyến, các chính sách truyền dữ liệu, kiểm soát lưu lượng và gia cố HTTP vận hành theo từng lớp:

- **Cơ chế chuyển tiếp và tái sử dụng kết nối (`proxy-headers.conf`):** Thay vì mở và đóng kết nối TCP mới cho mọi request gửi về backend, Nginx dùng HTTP/1.1 và xóa header `Connection` để duy trì nhóm kết nối nhàn rỗi (`keepalive 16`) tới `127.0.0.1:8000`. Đồng thời, Nginx gắn thêm `Host`, `X-Real-IP`, `X-Forwarded-For` và `X-Forwarded-Proto` để ứng dụng biết chính xác địa chỉ IP thực của client cùng giao thức gốc là HTTPS (tránh lỗi sinh đường dẫn chuyển hướng về HTTP), ẩn `X-Powered-By` từ backend và đặt ngưỡng timeout (`5s` kết nối, `30s` đọc/ghi) nhằm ngăn kết nối treo làm cạn worker.
- **Điều tiết lưu lượng theo thuật toán leaky-bucket (`nginx.conf`, `app.conf`):** Vùng nhớ chia sẻ `api_write_limit` (10 MB) lưu trạng thái truy cập theo địa chỉ IP nhị phân ở tốc độ `5 request/giây`. Tại nhánh `/api/notes`, cấu hình `burst=10 nodelay` cho phép xử lý ngay các đợt truy vấn hợp lệ tăng đột biến ngắn trong giới hạn hàng đợi 10 request; mọi request vượt ngưỡng tiếp theo lập tức bị Nginx từ chối với mã `429 Too Many Requests` trước khi chạm tới Node.js và PostgreSQL.
- **Gia cố tầng HTTP và triển khai an toàn:** Chỉ thị `server_tokens off` loại bỏ số phiên bản Nginx khỏi header phản hồi và trang lỗi mặc định, kết hợp giới hạn kích thước body tối đa `1 MB` và 5 security headers gắn trên mọi phản hồi HTTPS (`X-Content-Type-Options`, `X-Frame-Options`, `Referrer-Policy`, `Strict-Transport-Security`, `Permissions-Policy`) để chống dò kiểu MIME, clickjacking và hạ cấp kết nối. Toàn bộ cấu hình được nạp qua script `web/nginx/apply.sh` theo quy trình: sao lưu bản cũ, gỡ `default` site của Ubuntu, kiểm tra cú pháp bằng `nginx -t`, rồi mới reload — nếu kiểm tra lỗi, script tự động khôi phục trạng thái trước đó để tránh sập dịch vụ.

![Hình M2-1 — Trạng thái dịch vụ Nginx, kiểm tra cấu hình và cổng lắng nghe 80/443 trên lab-svc](docs/evidence/m2-web-tls/m2-01-nginx-status-ports.png)

## 2.2. Cơ chế TLS tự ký, HTTPS và chuyển hướng bắt buộc

Mọi truy cập vào hai virtual host đều bị ép đi qua kênh mã hóa HTTPS tại cổng `443`. Khối cấu hình cổng `80` không xử lý nội dung ứng dụng mà chỉ đóng vai trò chuyển hướng: bất kỳ request HTTP thuần nào gửi tới đều nhận ngay phản hồi `301 Moved Permanently` kèm đích `https://$host$request_uri`. Khi trình duyệt nhận phản hồi HTTPS đầu tiên, header HSTS (`Strict-Transport-Security` hiệu lực 1 năm) tiếp tục ghi nhớ chính sách này ở phía client để tự nâng cấp các lần truy cập sau lên HTTPS ngay từ đầu.

Về mặt xác thực và mã hóa đường truyền, hệ thống vận hành dựa trên ba cơ chế chính:

- **Dùng chung một chứng chỉ cho nhiều tên miền qua SAN:** Trong giai đoạn bắt tay TLS, client gửi tên miền đích thông qua tiện ích mở rộng **SNI** (*Server Name Indication*) trước khi có dữ liệu HTTP. Chứng chỉ X.509 v3 tự ký (RSA 2048-bit, hàm băm SHA-256, thời hạn 365 ngày từ `21/11/2026` đến `21/11/2027`) được gắn trường mở rộng **Subject Alternative Name (SAN)** bao phủ đồng thời `app.lab`, `status.lab`, `lab-svc`, `192.168.56.10` và `127.0.0.1`. Nhờ danh sách SAN này, Nginx dùng duy nhất một cặp chứng chỉ `/etc/ssl/certs/lab-web.crt` (`0644`) và khóa bí mật `/etc/ssl/private/lab-web.key` (`0600`, chỉ `root` có quyền đọc, bị chặn khỏi Git) để phục vụ hợp lệ cả hai virtual host.
- **Bảo mật phiên và tính chất Forward Secrecy (`tls.conf`):** Giao thức được giới hạn chỉ còn `TLSv1.2` và `TLSv1.3`, loại bỏ hoàn toàn SSLv3 và TLS 1.0/1.1. Các bộ mã hóa đều sử dụng trao đổi khóa tạm thời `ECDHE` kết hợp mã hóa xác thực AEAD (`AES-GCM`, `ChaCha20-Poly1305`). Cơ chế `ECDHE` tạo khóa phiên dùng một lần cho từng kết nối nên ngay cả khi khóa riêng RSA của máy chủ bị lộ về sau, dữ liệu đã thu thập trước đó vẫn không thể giải mã. Việc tắt `ssl_session_tickets off` kết hợp bộ nhớ đệm phiên cục bộ `shared:SSL:10m` giúp vừa tăng tốc độ nối lại phiên TLS vừa không làm suy giảm tính chất Forward Secrecy. Kiểm thử thực tế bằng `openssl s_client` xác nhận phiên làm việc đàm phán thành công `TLSv1.3` với bộ mã `TLS_AES_256_GCM_SHA384`.
- **Lựa chọn tự ký trong môi trường lab cô lập:** Do hệ thống chạy trong mạng Host-only tách biệt và sử dụng tên miền nội bộ `.lab`, các tổ chức cấp phát công cộng như Let's Encrypt không được phép cấp chứng chỉ (quy chuẩn CA cấm cấp cho TLD nội bộ và IP riêng, đồng thời cơ chế xác thực ACME cần tên miền và cổng 80 mở ra Internet). Chứng chỉ tự ký vẫn đảm bảo toàn vẹn thuật toán mã hóa TLS 1.2/1.3 trên đường truyền; điểm khác biệt duy nhất là client chưa có sẵn CA này trong kho tin cậy mặc định nên cần cờ `-k` hoặc `--cacert` khi kiểm thử bằng `curl`.

![Hình M2-2 — Quyền khóa 0600, chứng chỉ X.509 SAN cho app.lab/status.lab và bắt tay TLSv1.3](docs/evidence/m2-web-tls/m2-02-tls-cert-san.png)

## 2.3. Kiểm chứng vận hành 2 Virtual Host và luồng End-to-End

Hoạt động thực tế của cơ chế tách virtual host và reverse proxy được kiểm chứng trực tiếp từ máy host (`192.168.56.1`) tới `192.168.56.10` và thông qua kiểm tra tự động `apply.sh --verify`:

1. **Chuyển hướng HTTP → HTTPS:** Gửi truy vấn HTTP thường tới cổng `80` với `Host: app.lab` nhận phản hồi `HTTP/1.1 301 Moved Permanently` trỏ về `https://app.lab/` cùng header `Server: nginx` đã ẩn số phiên bản.
2. **Định tuyến Virtual host tĩnh (`status.lab`):** Truy vấn HTTPS tới `https://status.lab/` trả về `HTTP/2 200` kèm đủ 5 security headers, trong khi `/healthz` trả JSON `{"status":"ok","vhost":"status.lab"}` trực tiếp từ Nginx mà không qua upstream ứng dụng.
3. **Định tuyến Reverse Proxy (`app.lab`):** Truy vấn HTTPS tới `https://app.lab/healthz` được Nginx giải mã TLS, gắn đủ 5 security headers và chuyển tiếp qua `127.0.0.1:8000` tới upstream để nhận phản hồi `HTTP/2 200`. Khi kết nối đầy đủ với ứng dụng `notes-app` và PostgreSQL ở giai đoạn tích hợp hệ thống, các yêu cầu `POST /api/notes` và `GET /api/notes` qua HTTPS đều ghi/đọc CSDL thành công (`HTTP/2 201` và `HTTP/2 200`).

![Hình M2-3 — Kiểm chứng chuyển hướng 301, 5 security headers và 2 virtual host qua HTTPS](docs/evidence/m2-web-tls/m2-04-curl-2vhost-headers.png)

## 2.4. Phòng thủ chủ động tầng Web với fail2ban

Tầng web kết hợp ba lớp bảo vệ phối hợp lẫn nhau: **UFW** đóng vai trò tường lửa tĩnh ở tầng mạng (chỉ mở cổng `80` và `443` trong dải Host-only), **Nginx `limit_req`** điều tiết tốc độ từng request ở tầng ứng dụng, còn **`fail2ban`** đóng vai trò cầu nối phản ứng theo hành vi. Daemon `fail2ban` theo dõi liên tục các tệp log truy cập và log lỗi của cả hai virtual host; khi một IP vi phạm mẫu lọc quá ngưỡng `maxretry` trong cửa sổ thời gian `findtime`, `fail2ban` chèn IP đó vào tập địa chỉ chặn của **`nftables`** (`inet f2b-table`) trên hai cổng `80, 443`. Cách làm này giữ nguyên cấu trúc rule UFW và tách biệt hoàn toàn với cổng quản trị SSH `2222`.

| Jail | Log theo dõi | Ngưỡng kích hoạt | Thời gian chặn | Thực thi chặn |
|---|---|---|---|---|
| `nginx-botsearch` | Access & error log của `app`, `status` và log chung | `5` lần / `10 phút` | `1 giờ` | `nftables` (`80, 443`) |
| `nginx-limit-req` | Error log của `app`, `status` và log chung | `10` lần / `1 phút` | `15 phút` | `nftables` (`80, 443`) |

![Hình M2-4 — Trạng thái khởi tạo dịch vụ fail2ban với hai jail tầng web](docs/evidence/m2-web-tls/m2-03-fail2ban-nginx.png)

Để kiểm chứng cơ chế phát hiện và chặn gói tin ở mức nhân Linux, hai kịch bản tấn công mô phỏng được chạy trực tiếp từ máy host (`192.168.56.1`) vào `lab-svc`:

- **Kịch bản dò quét đường dẫn (`nginx-botsearch`):** Client gửi 6 truy vấn thăm dò các đường dẫn nhạy cảm thường gặp (`/wp-login.php`, `/phpmyadmin/`, `/cgi-bin/test`, `/webmail/`, `/wp-admin.php`, `/mysqladmin/`) tới `https://status.lab`. Các mã `404` ghi vào access log khớp với bộ lọc botsearch khiến `fail2ban` đếm đủ 6 vi phạm, đưa `192.168.56.1` vào tập `addr-set-nginx-botsearch` trong `nftables` và từ chối mọi kết nối kế tiếp tới cổng `80, 443` bằng `icmp port-unreachable` (`curl` báo lỗi kết nối ngay lập tức).
- **Kịch bản spam vượt ngưỡng tốc độ (`nginx-limit-req`):** Sau khi gỡ lệnh cấm cũ, client bắn đồng thời 30 request tới `https://app.lab/api/notes`. Đúng theo cơ chế leaky-bucket (`rate=5r/s`, `burst=10`), 11 request đầu đi qua tới upstream và 19 request vượt ngưỡng bị Nginx trả `HTTP 429` kèm cảnh báo vào `app.error.log`. Bộ lọc `nginx-limit-req` bắt được 19 dòng lỗi (vượt ngưỡng `10` lần/phút), kích hoạt cấm IP `192.168.56.1` trong `nftables`, và hệ thống chỉ truy cập lại bình thường sau khi quản trị viên thực hiện `unbanip`.

> **Chưa có ảnh minh chứng m2-05-fail2ban-nginx-ban.png trong repo.**
