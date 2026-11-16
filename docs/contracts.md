# Hợp đồng kỹ thuật (Contracts)

> Bảng này chốt các thông số quan trọng. Nếu thay đổi giá trị nào, người thay đổi phải mở PR và tag (@) các thành viên bị ảnh hưởng để xác nhận.

| Hạng mục | Giá trị đã chốt | Thành viên chịu trách nhiệm |
|---|---|---|
| **Distro** | Ubuntu 22.04 LTS Server | M1 |
| **VM service** | `lab-svc` — `192.168.56.10` | M1 |
| **VM backup** | `lab-bak` — `192.168.56.11` | M1 |
| **SSH port** | `2222` | M1 |
| **Web server** | Nginx, 2 host `app.lab`, `status.lab` | M2 |
| **App Framework** | Node.js / Express — `127.0.0.1:8000` | M3 |
| **Tên Service** | `notes-app` (Lệnh chạy: `node src/server.js`) | M3 |
| **Endpoint** | `GET /healthz`, `GET /api/notes`, `POST /api/notes` | M3 |
| **Đường dẫn App / Env** | `/opt/notes-app/current`, `/etc/notes-app/app.env` (`0640 root:app`) | M3 |
| **Cơ sở dữ liệu (DB)** | PostgreSQL — `127.0.0.1:5432`, DB `notesdb`, role `notes_app` | M4 |
| **Cấu trúc Bảng** | `notes(id, title, body, created_at)` | M4 |
| **Đường dẫn Backup** | `/var/backups/notes` → `backup@192.168.56.11:/srv/backups/notes` | M4 |
| **Lịch Backup/Retention** | 7 ngày, 02:00 hằng ngày, systemd timer | M4 |
| **DSN mẫu (không kèm mật khẩu)** | `postgresql://notes_app:<MẬT_KHẨU>@127.0.0.1:5432/notesdb` — mật khẩu do M4 gửi riêng cho M3 | M4 |
