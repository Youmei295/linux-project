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
