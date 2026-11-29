# Ứng dụng và Cơ sở dữ liệu

## Chương 4 — Ứng dụng và systemd

**Người viết:** M3
**Trạng thái:** `[x]`

### 4.1. Kiến trúc ứng dụng

Ứng dụng Notes App được xây dựng bằng **Node.js / Express** (`app/src/server.js`, phiên bản `0.1.0-dev` đồng bộ với tệp `VERSION` của dự án trong `app/package.json`). Ứng dụng chỉ lắng nghe trên giao diện loopback `127.0.0.1:8000` để mọi lưu lượng từ bên ngoài bắt buộc đi qua lớp reverse proxy Nginx (`app.lab`), không phơi trực tiếp cổng ứng dụng ra mạng.

| Endpoint | Phương thức | Chức năng & xử lý chính | Mã phản hồi |
| --- | --- | --- | --- |
| `/healthz` | `GET` | Kiểm tra tình trạng sống của tiến trình ứng dụng (phục vụ health-check). | `200 OK` |
| `/api/notes` | `GET` | Truy vấn danh sách ghi chú từ bảng `notes` trong PostgreSQL. | `200 OK` |
| `/api/notes` | `POST` | Kiểm tra hợp lệ trường `title`, chèn bản ghi mới bằng parameterized query (`$1`, `$2`) chống SQL Injection và trả về dòng vừa tạo (`RETURNING *`). | `201 Created` / `400` |

Kết nối cơ sở dữ liệu PostgreSQL (`127.0.0.1:5432`, CSDL `notesdb`, vai trò `notes_app`) được khởi tạo qua pool của thư viện `pg` sử dụng biến môi trường `DATABASE_URL`. Bộ kiểm thử tích hợp tự động bằng Jest và Supertest (`app/tests/server.test.js`) chạy trực tiếp với PostgreSQL thật đạt `3 passed, 3 total` (minh chứng tại `docs/evidence/m3-app/m3-b5-test-evidence.txt` và `tests/smoke.sh`).

### 4.2. Cấu hình và gia cố systemd unit

Ứng dụng được quản lý dưới dạng dịch vụ nền thông qua tệp `app/systemd/notes-app.service` (cài đặt tại `/etc/systemd/system/notes-app.service`, đã bật `enabled` để tự khởi chạy cùng hệ thống):

- **Đặc quyền tối thiểu:** Chạy dưới tài khoản dịch vụ `User=app`, `Group=app`, thư mục làm việc `WorkingDirectory=/opt/notes-app/current`.
- **Quản lý biến môi trường an toàn:** Nạp thông tin kết nối từ `EnvironmentFile=/etc/notes-app/app.env` với quyền `-rw-r----- 1 root app` (`0640`), tuyệt đối không hard-code mật khẩu hay chuỗi kết nối trong mã nguồn hoặc Git.
- **Tự phục hồi & ghi nhật ký:** Cấu hình `Restart=on-failure` và `RestartSec=5`. Toàn bộ đầu ra `stdout`/`stderr` được `journald` thu thập tập trung và tra cứu qua `journalctl -u notes-app`.
- **Gia cố bảo mật (Hardening):** Áp dụng đồng thời 4 chỉ thị cô lập tiến trình gồm `NoNewPrivileges=yes`, `PrivateTmp=yes`, `ProtectSystem=strict` và `ProtectHome=yes`.

```text
=== QUYEN FILE ENV (M3-06) ===
-rw-r----- 1 root app 90 Nov 18 22:53 /etc/notes-app/app.env

=== KIEM TRA SYSTEMD HARDENING (M3-07) ===
User=app | Group=app | PrivateTmp=yes | ProtectHome=yes
ProtectSystem=strict | NoNewPrivileges=yes
Active: active (running) — Main PID: node src/server.js (127.0.0.1:8000)
```

![Hình 4.1 — Quyền tệp /etc/notes-app/app.env, thông số hardening và trạng thái dịch vụ notes-app](../evidence/m3-app/m3-status-env.png)

*Minh chứng chi tiết:* `app/systemd/notes-app.service`, `docs/evidence/m3-app/m3-b5-security-env-evidence.txt`.

### 4.3. Kịch bản ứng dụng bị kill và tự khôi phục

Để kiểm chứng khả năng tự phục hồi khi tiến trình gặp sự cố đột ngột, hệ thống được thử nghiệm theo quy trình:

1. Xác định `Main PID` đang chạy của `notes-app.service` và chấm dứt cưỡng bức bằng lệnh `sudo kill -9 <PID>`.
2. `systemd` ghi nhận tiến trình thoát bất thường (`status=9/KILL`), tự động chờ 5 giây theo `RestartSec=5` rồi khởi chạy lại tiến trình Node.js với PID mới.
3. Kiểm tra lại qua `systemctl status notes-app`, `journalctl -u notes-app` và gửi yêu cầu `GET /healthz`, `GET /api/notes`: ứng dụng tự kết nối lại PostgreSQL và phục vụ bình thường mà không cần can thiệp thủ công.

![Hình 4.2 — Nhật ký journalctl ghi nhận notes-app bị kill -9 và tự khởi động lại sau 5 giây](../evidence/m3-app/m3-restart-journal.png)

*Minh chứng chi tiết:* `docs/evidence/m3-app/m3-b4-restart-evidence.txt`, `docs/evidence/03-backup-restore/2026-11-20-m4-b4.md`, `docs/evidence/03-backup-restore/m4b4-log-db.png`.
