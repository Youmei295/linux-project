# Ứng dụng và cơ sở dữ liệu

## Chương 5 — PostgreSQL

**Người viết:** M4

### 5.1. Mô hình dữ liệu

CSDL của hệ thống là PostgreSQL 14 trên `lab-svc`, database `notesdb` (mã hóa UTF8, lưu được tiếng Việt có dấu). Dữ liệu chỉ có một bảng `notes`, được tạo bằng `database/postgres/init/02-schema.sql`:

| Cột | Kiểu | Ràng buộc | Vai trò |
|---|---|---|---|
| `id` | `SERIAL` | khóa chính | Mã ghi chú tự tăng |
| `title` | `VARCHAR(255)` | `NOT NULL` | Tiêu đề (app kiểm tra trước khi ghi) |
| `body` | `TEXT` | cho phép rỗng | Nội dung |
| `created_at` | `TIMESTAMPTZ` | mặc định `CURRENT_TIMESTAMP` | Thời điểm tạo |

Index `idx_notes_created_at` trên `created_at` phục vụ truy vấn danh sách của app (`SELECT * FROM notes ORDER BY created_at DESC`). Dữ liệu mẫu 3 dòng được nạp bằng `03-seed.sql` để M3 kiểm tra API `GET /api/notes` ngay.

![Hình 5.1 — Bảng notes với 3 dòng seed (đo ngày 16/11/2026)](../evidence/03-backup-restore/seed-3-dong.png)

### 5.2. Role và quyền tối thiểu

Ứng dụng không dùng tài khoản `postgres` mà dùng role riêng `notes_app` (`01-roles.sql`): `LOGIN`, `NOSUPERUSER`, `NOCREATEDB`, `NOCREATEROLE`. Quyền được cấp theo nguyên tắc tối thiểu:

| Đối tượng | Quyền của `notes_app` | Ghi chú |
|---|---|---|
| Database `notesdb` | `CONNECT` | Đã `REVOKE ALL ... FROM PUBLIC` |
| Schema `public` | `USAGE` | |
| Bảng `notes` | `SELECT`, `INSERT`, `UPDATE`, `DELETE` | Không có `TRUNCATE`, `REFERENCES`, `TRIGGER` |
| Sequence `notes_id_seq` | `USAGE`, `SELECT` | Cần để `INSERT` lấy `id` mới |

Kiểm chứng trực tiếp bằng cách đăng nhập `notes_app` và thử các thao tác nguy hiểm: `DROP TABLE`, `ALTER TABLE`, `TRUNCATE`, `CREATE ROLE` đều bị từ chối, và kết nối sang database `postgres` bị `pg_hba.conf` chặn. Nhờ vậy, ngay cả khi app bị SQL Injection, kẻ tấn công cũng không xóa được bảng hay tạo tài khoản mới. Chuỗi giống SQL Injection (`x'); DROP TABLE notes;--`) khi gửi qua API chỉ được lưu như văn bản vì app dùng câu lệnh tham số hóa.

![Hình 5.2 — Các thao tác nguy hiểm của notes_app bị từ chối](../evidence/03-backup-restore/quyen-bi-chan.png)

![Hình 5.3 — Bảng quyền của notes: notes_app=arwd](../evidence/03-backup-restore/dp-notes.png)

Mật khẩu của `notes_app` đặt lúc triển khai, nằm trong `/etc/notes-app/app.env` (quyền `0640 root:app`), không có trong repo hay báo cáo.

### 5.3. Chỉ nghe localhost

`database/postgres/conf.d/10-lab.conf` đặt `listen_addresses = 'localhost'` và `port = 5432`. Trước khi áp cấu hình, PostgreSQL nghe trên mọi địa chỉ (`0.0.0.0:5432` và `[::]:5432`); sau khi áp và khởi động lại chỉ còn `127.0.0.1:5432`.

`pg_hba.conf` áp dụng nguyên tắc từ chối mặc định:

| Loại | Database | User | Địa chỉ | Phương thức |
|---|---|---|---|---|
| `local` | `all` | `postgres` | Unix socket | `peer` |
| `host` | `notesdb` | `notes_app` | `127.0.0.1/32` | `scram-sha-256` |
| `host` | `notesdb` | `notes_app` | `::1/128` | `scram-sha-256` |
| `host` | `all` | `all` | `0.0.0.0/0` | `reject` |

Lớp bảo vệ thứ hai là UFW: không có luật nào mở `5432` (và `8000`). Đối chứng từ máy Windows tới `192.168.56.10`: cổng `443` kết nối được, cổng `5432` thì không.

![Hình 5.4 — ss chỉ thấy PostgreSQL ở 127.0.0.1:5432](../evidence/03-backup-restore/listen-localhost.png)

![Hình 5.5 — Các cổng đang nghe: 80/443 công khai, 8000 và 5432 chỉ loopback](../evidence/03-backup-restore/m4b4-ss-cong-he-thong.png)
