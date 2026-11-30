# Phụ lục D — Câu hỏi vấn đáp

## D.3. M3 — Ứng dụng và systemd

**Câu 1: Vì sao dùng `Restart=on-failure` thay vì `Restart=always` trong `notes-app.service`?**  
`Restart=on-failure` chỉ khởi động lại dịch vụ khi tiến trình thoát bất thường (mã thoát khác 0, bị tín hiệu `SIGKILL` như `kill -9`, hoặc timeout). Trong khi đó `Restart=always` sẽ ép khởi động lại ngay cả khi ứng dụng tự thoát bình thường với mã `0`, gây khó khăn khi cần dừng có chủ đích hoặc bảo trì có kiểm soát.

**Câu 2: Nếu `/etc/notes-app/app.env` bị đặt sai quyền thì `systemd` phản ứng thế nào?**  
Nếu tệp quá chặt (ví dụ `0600 root:root`), khi `systemd` đọc `EnvironmentFile` dưới quyền root vẫn có thể nạp biến vào môi trường tiến trình, nhưng bản thân user `app` sẽ không tự đọc được tệp khi cần kiểm tra cục bộ; ngược lại nếu đặt quá lỏng (ví dụ `0644` hoặc `0666`), mọi người dùng cục bộ trên máy đều đọc được `DATABASE_URL` và mật khẩu CSDL. Chuẩn `0640 root:app` vừa cho phép nhóm `app` đọc, vừa chặn người dùng khác và ngăn tiến trình `app` tự sửa tệp cấu hình.

**Câu 3: Vì sao ứng dụng Node.js chỉ được lắng nghe `127.0.0.1:8000` mà không mở `0.0.0.0:8000`?**  
Nghe trên `0.0.0.0` sẽ làm cổng `8000` lộ ra giao diện mạng bên ngoài, khiến kẻ tấn công trong mạng nội bộ có thể bỏ qua lớp TLS, rate-limit, security headers và `fail2ban` của Nginx để đánh thẳng vào Express. Gắn chặt vào `127.0.0.1:8000` kết hợp với UFW mặc định chặn incoming buộc mọi yêu cầu phải đi qua Nginx reverse proxy.

**Câu 4: Ứng dụng ngăn chặn tấn công SQL Injection tại `POST /api/notes` bằng cách nào?**  
Ứng dụng không nối chuỗi trực tiếp dữ liệu người dùng vào câu lệnh SQL mà dùng truy vấn tham số hóa (parameterized query) của thư viện `pg` (`INSERT INTO notes (title, body) VALUES ($1, $2) RETURNING *`). PostgreSQL biên dịch cấu trúc câu lệnh tách biệt với giá trị tham số nên dữ liệu đầu vào không thể bị diễn giải thành mã SQL.

**Câu 5: Bốn chỉ thị gia cố `NoNewPrivileges`, `PrivateTmp`, `ProtectSystem=strict` và `ProtectHome` bảo vệ điều gì?**

- `NoNewPrivileges=yes`: Ngăn tiến trình và tiến trình con leo thang đặc quyền (ví dụ qua bit SUID).
- `PrivateTmp=yes`: Cấp thư mục `/tmp` tách biệt, tránh tấn công symlink hoặc đọc trộm tệp tạm của dịch vụ khác.
- `ProtectSystem=strict`: Gắn toàn bộ cây thư mục hệ thống ở chế độ chỉ đọc (read-only), ngăn ứng dụng bị chiếm quyền ghi đè cấu hình hệ thống.
- `ProtectHome=yes`: Chặn hoàn toàn quyền truy cập vào `/home` và `/root`, bảo vệ khóa SSH và dữ liệu người dùng.

**Câu 6: Vì sao không chạy `notes-app` bằng tài khoản `root` hoặc `admin`?**  
Theo nguyên tắc đặc quyền tối thiểu (least privilege), nếu ứng dụng Node.js có lỗ hổng thực thi mã từ xa (RCE), kẻ tấn công chỉ có quyền hạn của tài khoản dịch vụ `app` (không có `sudo`, không ghi được hệ thống nhờ `ProtectSystem=strict`) thay vì chiếm toàn quyền máy chủ như `root` hoặc `admin`.

**Câu 7: Log của ứng dụng được thu thập và kiểm tra ở đâu?**  
Ứng dụng ghi log trực tiếp ra `stdout`/`stderr` thay vì tự mở tệp trên đĩa (nhờ đó tương thích hoàn toàn với `ProtectSystem=strict`). `systemd-journald` tự động thu thập, gắn mốc thời gian và xoay vòng log; quản trị viên chỉ cần chạy `journalctl -u notes-app -n 50` hoặc `journalctl -u notes-app -f` để theo dõi.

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
