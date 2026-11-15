# Báo cáo công việc Block 2 - Thành viên M4

## 1. Triển khai và tối ưu PostgreSQL

- **Cài đặt:** Khởi tạo PostgreSQL 14 trên Ubuntu Server 22.04.

- **Tối ưu cấu hình (`10-lab.conf`):** Mở rộng `listen_addresses = '*'` để Web Server kết nối. Tối ưu hóa bộ nhớ cho VM 2GB RAM (`shared_buffers = 512MB`, `work_mem = 16MB`).

- **Bảo mật kết nối (`pg_hba.conf`):** Áp dụng mã hóa `scram-sha-256` cho mọi kết nối từ bên ngoài (0.0.0.0/0) và tắt các truy cập không an toàn.

- **Lệnh kiểm tra:**

  ```bash
  # Kiem tra trang thai dich vu PostgreSQL
  sudo systemctl status postgresql
  
  # Kiem tra port 5432 dang lang nghe tren IP nao
  ss -nlt | grep 5432
  ```

## 2. Thiết lập Role, Schema và Seeding

- **Phân quyền (`01-roles.sql`):** Tạo role `notes_app` với nguyên tắc đặc quyền tối thiểu (không có quyền superuser hay createdb). Gán quyền Owner cho database `notesdb`.

- **Cấu trúc dữ liệu (`02-schema.sql`):** Khởi tạo bảng `notes`, gắn index cho cột `created_at` để tối ưu truy vấn. Chỉ cấp quyền DML (SELECT, INSERT, UPDATE, DELETE) cho `notes_app`.

- **Nạp dữ liệu (`03-seed.sql`):** Cung cấp 3 bản ghi mẫu để hỗ trợ thành viên M3 kiểm thử API GET nhanh chóng.

- **Lệnh kiểm tra (dành cho M3 test CSDL):**

  ```bash
  # Ket noi vao CSDL notesdb bang tai khoan notes_app (Mat khau: Lab@M4Secure#2026)
  psql -U notes_app -d notesdb -h 127.0.0.1 -W
  
  # Truy van xem truoc du lieu sau khi dang nhap thanh cong:
  SELECT id, title, created_at FROM notes;
  ```

## 3. Cấu hình tự động hóa (Systemd)

- **Quản lý ứng dụng (`notes-app.service`):** Thiết lập cờ `After=postgresql.service` để đảm bảo app Node.js chỉ khởi chạy khi CSDL đã sẵn sàng, tự động restart khi có lỗi.

- **Lịch trình sao lưu (`notes-backup.service` & `.timer`):** Viết service dạng `oneshot` kết hợp timer để tự động chạy tác vụ backup vào 2h sáng mỗi ngày, bật `Persistent=true` để chạy bù nếu máy chủ bị tắt.

- **Lệnh kiểm tra:**

  ```bash
  # Kiem tra trang thai ung dung (huu ich cho M3 xem app co chay khong)
  sudo systemctl status notes-app.service
  
  # Kiem tra lich trinh backup xem da duoc hen gio chua
  systemctl list-timers | grep notes-backup
  ```
