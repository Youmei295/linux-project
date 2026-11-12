## Báo cáo Block 1 - Phần việc của M4 (Cơ sở dữ liệu & Sao lưu)

Trong Block 1, tôi đã hoàn thiện bộ khung hạ tầng cho Cơ sở dữ liệu và kịch bản Backup với các quyết định kỹ thuật sau:

**1. Lựa chọn và cấu hình bảo mật cơ bản cho CSDL:**
- **Stack:** Lựa chọn PostgreSQL làm CSDL chính[cite: 1].
- **Network Security:** Cấu hình `10-lab.conf` ép PostgreSQL chỉ lắng nghe trên `localhost` (`127.0.0.1`)[cite: 1]. Điều này đảm bảo CSDL hoàn toàn cô lập với mạng bên ngoài, chặn đứng rủi ro bị scan port 5432.
- **Authentication:** Thiết lập `pg_hba.conf` từ chối toàn bộ kết nối lạ (`reject` `0.0.0.0/0`)[cite: 1]. Ứng dụng kết nối vào phải đi qua `127.0.0.1` và xác thực bằng thuật toán băm mật khẩu mạnh `scram-sha-256`[cite: 1]. Riêng quản trị viên cục bộ dùng cơ chế `peer` qua Unix socket để thao tác nhanh.

**2. Thiết lập Schema và Phân quyền (Least Privilege):**
- Tạo role `notes_app` không có các đặc quyền nguy hiểm như `SUPERUSER`, `CREATEDB`, hay `CREATEROLE`[cite: 1].
- Thu hồi quyền mặc định của `PUBLIC` trên database `notesdb`[cite: 1].
- Tạo bảng `notes` theo đúng cấu trúc thống nhất (có `id`, `title`, `body`, `created_at`)[cite: 1]. Đã đánh index cho `created_at` để tối ưu truy vấn danh sách[cite: 1].
- Chỉ cấp quyền `USAGE` trên schema, quyền `SELECT, INSERT, UPDATE, DELETE` trên bảng `notes` và sequence cho role `notes_app`[cite: 1]. Nếu ứng dụng bị SQL Injection, hacker cũng không thể DROP bảng hay phá hoại hệ thống.
- Đã chèn sẵn 3 dòng dữ liệu mẫu (seed data) để M3 có thể lấy ra test API GET ngay lập tức[cite: 1].

**3. Khởi tạo bộ khung Backup & Khôi phục:**
- Tạo trước các script skeleton (`backup.sh`, `restore.sh`, `rsync-offsite.sh`) và cấp quyền thực thi để hệ thống CI không báo lỗi, đồng thời cho phép M5 móc nối vào menu CLI chung[cite: 1].
- Viết file `backup.conf` chốt các tham số: lưu tại `/var/backups/notes`, giữ lại (retention) 7 ngày, và chuẩn bị đẩy sang máy backup (lab-bak: `192.168.56.11`) tại `/srv/backups/notes`[cite: 1].