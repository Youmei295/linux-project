# ADR-0004 — Sử dụng chứng chỉ TLS tự ký (Self-Signed) kèm SAN cho môi trường Lab

- **Trạng thái:** Đã chốt (Block 1)
- **Ngày:** 2026-11-12
- **Người đề xuất:** M2 (Reverse proxy & bảo mật web)
- **Người tham vấn:** M1 (Hạ tầng), M5 (Tự động hóa)

## 1. Bối cảnh

Theo mục 6 của đề bài, dịch vụ web trên `lab-svc` phải phục vụ qua giao thức HTTPS (`443/tcp`) và tự động chuyển hướng từ HTTP (`80/tcp`) sang HTTPS cho cả hai tên miền nội bộ `app.lab` và `status.lab`. Nhóm cần chốt phương án cấp phát chứng chỉ số X.509, vị trí lưu trữ trên hệ thống tệp của VM và quy trình quản lý khóa bí mật trong Git.

## 2. Các phương án cân nhắc

| Tiêu chí | Phương án A: Chứng chỉ tự ký (OpenSSL Self-Signed + SAN) | Phương án B: Let's Encrypt (ACME Public CA) |
|---|---|---|
| Yêu cầu tên miền công cộng | Không cần (dùng được tên miền nội bộ `.lab` và IP LAN `192.168.56.10`) | Bắt buộc phải sở hữu tên miền công cộng hợp lệ trên Internet |
| Yêu cầu kết nối mạng | Hoạt động hoàn toàn độc lập trong mạng Host-only cô lập | Máy chủ Let's Encrypt ngoài Internet phải gọi vào cổng `80` (HTTP-01) hoặc truy vấn DNS công cộng (DNS-01) |
| Khả năng tái tạo (Reproducibility) | Tạo lại tức thì trên mọi VM trắng qua script `web/tls/generate-selfsigned.sh` | Phụ thuộc hạ tầng mạng ngoài, dễ bị giới hạn rate-limit của CA |
| Độ an toàn mã hóa trên đường truyền | Mã hóa TLS 1.2/1.3 đầy đủ (tương đương chứng chỉ thương mại về mặt thuật toán) | Mã hóa TLS 1.2/1.3 đầy đủ và được trình duyệt tin cậy mặc định |

### Lý do không dùng Let's Encrypt trong môi trường Lab

Let's Encrypt (và mọi CA công cộng theo chuẩn CA/Browser Forum) **không bao giờ cấp chứng chỉ cho TLD nội bộ như `.lab` hoặc địa chỉ IP riêng (`192.168.56.10`)**. Ngoài ra, VM `lab-svc` nằm trong mạng Host-only cô lập, không có địa chỉ IP public để máy chủ ACME thực hiện xác thực HTTP-01 challenge. Để Let's Encrypt hoạt động được, hệ thống bắt buộc phải:

1. Sở hữu một tên miền thực đã đăng ký trên hệ thống DNS toàn cầu.
2. Mở cổng 80 từ Internet vào máy chủ (cho HTTP-01) hoặc có API token của nhà cung cấp DNS công cộng (cho DNS-01).

## 3. Quyết định

Sử dụng **OpenSSL** để sinh chứng chỉ X.509 v3 tự ký (Self-Signed Certificate) có trường mở rộng **SAN (Subject Alternative Name)** bao phủ toàn bộ tên miền và IP của lab:

- **Thuật toán & độ dài khóa:** RSA 2048-bit (hoặc 4096-bit), băm chữ ký SHA-256, thời hạn 365 ngày.
- **Danh sách SAN (`subjectAltName`):**
  - `DNS.1 = app.lab`
  - `DNS.2 = status.lab`
  - `DNS.3 = lab-svc`
  - `IP.1 = 192.168.56.10`
  - `IP.2 = 127.0.0.1`
- **Vị trí lưu trữ chuẩn trên VM `lab-svc`:**
  - Chứng chỉ công khai: `/etc/ssl/certs/lab-web.crt` — quyền `0644`, sở hữu `root:root`.
  - Khóa bí mật (Private Key): `/etc/ssl/private/lab-web.key` — quyền `0600`, sở hữu `root:root`.
- **Quản lý trong Git repo:**
  - Chỉ lưu file cấu hình mẫu `web/tls/openssl.cnf` và script sinh tự động `web/tls/generate-selfsigned.sh`.
  - Tuyệt đối **không commit** file `.key` hoặc `.crt` sinh ra vào repo (đã chặn trong `.gitignore`).

## 4. Hệ quả

- **Tích cực:**
  - Toàn bộ lưu lượng giữa trình duyệt/`curl` và Nginx được mã hóa bằng TLS 1.2 / TLS 1.3, chống nghe lén (sniffing) trên mạng LAN/Host-only.
  - Một chứng chỉ duy nhất dùng chung được cho cả hai virtual host `app.lab` và `status.lab` nhờ trường mở rộng SAN.
  - Đáp ứng nguyên tắc bảo mật không lưu khóa bí mật trong mã nguồn.
- **Đánh đổi / Lưu ý khi kiểm thử:**
  - Vì chứng chỉ không được ký bởi Root CA có sẵn trong trust store mặc định, khi kiểm thử bằng `curl` cần dùng cờ `-k` (`--insecure`) hoặc chỉ định `--cacert /etc/ssl/certs/lab-web.crt`.
