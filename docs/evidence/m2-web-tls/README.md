# Bằng chứng M2 — Nginx, TLS & Bảo mật Web (Block 1 – Block 5)

- **Máy đích**: `lab-svc` (`192.168.56.10`)
- **Ngày kiểm tra**: `2026-11-21`, cập nhật chụp lại ảnh kiểm chứng trực tiếp trên `lab-svc` ngày `2026-11-30` (giờ `Asia/Ho_Chi_Minh`)
- **Nhánh / Phạm vi M2**: `feat/m2-nginx-tls` (`web/`, `security/fail2ban/jail.d/nginx.local`, `docs/evidence/m2-web-tls/`)

## 1. Danh sách bằng chứng

| Mã | Nội dung kiểm tra | File ảnh |
|---|---|---|
| M2-01, M2-08 | `systemctl status nginx`, `nginx -t`, `ss -ltnp` lắng nghe `:80` và `:443` | [m2-01-nginx-status-ports.png](./m2-01-nginx-status-ports.png) |
| M2-04 | Chứng chỉ tự ký X.509 SAN (`app.lab`, `status.lab`), quyền `0600` private key & bắt tay `TLSv1.3` | [m2-02-tls-cert-san.png](./m2-02-tls-cert-san.png) |
| M2-07 | Fail2ban tầng web (`nginx-botsearch`, `nginx-limit-req`) trạng thái kích hoạt ban đầu | [m2-03-fail2ban-nginx.png](./m2-03-fail2ban-nginx.png) |
| M2-05, M2-06, M2-08 | Redirect `80 → 443` (`301`), 5 Security Headers, `status.lab` & `app.lab` qua HTTPS | [m2-04-curl-2vhost-headers.png](./m2-04-curl-2vhost-headers.png) |
| M2-07 | Demo ban IP thật (`192.168.56.1`) trên cả `nginx-botsearch` và `nginx-limit-req`, chặn qua `nftables` và `unbanip` phục hồi | [m2-05-fail2ban-nginx-ban.png](./m2-05-fail2ban-nginx-ban.png) |

## 2. Kết luận đạt theo Block 1 – Block 5

- **Block 1**: ADR web/TLS (`ADR-0002`, `ADR-0004`) và khung cấu hình Nginx/TLS đã hoàn tất.
- **Block 2**: Đã cài `nginx` trên `lab-svc`, tắt default site, sinh chứng chỉ tự ký SAN (`app.lab`, `status.lab`, `lab-svc`, `192.168.56.10`, `127.0.0.1`), `nginx -t` thành công.
- **Block 3 & Block 4**: `app.lab` và `status.lab` phục vụ HTTPS (TLS 1.2/1.3) với redirect `80 → 443` (`301`), chuyển tiếp `Host`, `X-Real-IP`, `X-Forwarded-For`, `X-Forwarded-Proto` và kiểm thử `apply.sh --verify` đạt.
- **Block 5**: Đã bổ sung và kích hoạt `security/fail2ban/jail.d/nginx.local` (`nginx-botsearch`, `nginx-limit-req` dùng `nftables`), bật `server_tokens off`, `limit_req_zone api_write_limit` và bộ security headers (`nosniff`, `DENY`, `Referrer-Policy`, `HSTS`, `Permissions-Policy`).
