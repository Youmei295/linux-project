# Câu hỏi vấn đáp

## D.4 — M4: PostgreSQL, role, backup, restore, timer, rsync

**1. Vì sao không dùng role `postgres` cho ứng dụng?**
`postgres` là superuser: nếu app bị SQL Injection hoặc lộ DSN, kẻ tấn công có toàn quyền (xóa DB, đọc mọi database, tạo role). `notes_app` chỉ có `SELECT/INSERT/UPDATE/DELETE` trên `notes`, nên thiệt hại tối đa là dữ liệu của bảng đó; các lệnh `DROP`, `TRUNCATE`, `CREATE ROLE` đều bị từ chối.

**2. Nếu mở 5432 ra Host-only thì rủi ro gì?**
Mọi máy trong `192.168.56.0/24` có thể thử đăng nhập/dò mật khẩu, tăng bề mặt tấn công; DB không có lý do phục vụ máy khác vì app chạy cùng máy. Hệ thống chặn ở 3 lớp: `listen_addresses='localhost'`, `pg_hba.conf` chỉ cho `127.0.0.1`/`::1`, UFW không mở 5432.

**3. `scram-sha-256` khác `md5` ở đâu?**
`md5` lưu và trao đổi băm yếu, dễ bị thử đoán ngoại tuyến và bị replay nếu lộ băm. `scram-sha-256` dùng salt, nhiều vòng lặp và xác thực thử thách–phản hồi, mật khẩu không đi qua mạng dưới dạng băm dùng lại được.

**4. Vì sao dùng `pg_dump -Fc` thay vì file `.sql`?**
Định dạng custom đã nén, khôi phục chọn lọc được bằng `pg_restore`, hỗ trợ `--clean --if-exists` và `--single-transaction`, và `pg_restore -l` kiểm tra được file dump có hợp lệ không trước khi restore.

**5. Vì sao backup phải có checksum?**
Để phát hiện file hỏng (lỗi đĩa, truyền mạng) trước khi dùng. `restore.sh` kiểm tra SHA-256 trước khi làm gì khác, và `rsync-offsite.sh` chạy `sha256sum -c` ngay trên `lab-bak` sau khi đẩy.

**6. Nếu backup DB thành công nhưng web lỗi thì xử lý thế nào?**
`backup.sh` coi lỗi nén web là lỗi chung: thoát mã 1, **không** tạo gói dở, dọn thư mục tạm, ghi log vào journald. Có thể chạy riêng `--db` hoặc `--web` để xử lý từng phần. Đường dẫn web không tồn tại chỉ bị cảnh báo, không làm hỏng backup DB.

**7. Restore vào DB thật khác restore vào DB tạm ở đâu?**
DB tạm (`--test-db`) không dừng app, không ghi đè dữ liệu thật — dùng để kiểm tra gói dùng được. Restore thật dừng `notes-app`, `pg_restore --clean --single-transaction` ghi đè `notesdb`, kiểm tra quyền `notes_app`, rồi bật lại app; lỗi giữa chừng thì DB cũ được giữ nguyên.

**8. Script nào xử lý lỗi đĩa đầy lúc 02:00?**
`backup.sh`: `check_disk_space` dừng ngay nếu dung lượng trống dưới `MIN_FREE_MB=512`; retention dọn gói cũ sau mỗi lần backup; thư mục tạm `.staging.*` luôn được xóa khi thoát.
