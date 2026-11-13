# M1-05 — Gia cố SSH

Người phụ trách: **Nguyễn Ngọc Tuân (M1)**. Mục này áp dụng cấu hình SSH trên Ubuntu 22.04 của `lab-svc` (`192.168.56.10`) và `lab-bak` (`192.168.56.11`), rồi kiểm chứng bằng kết nối mới và reboot. Kết quả thực tế được ghi riêng trong [biên bản M1-05](evidence/02-security/2026-11-13-m1-05.md).

## 1. Policy và phạm vi

File được quản lý: `/etc/ssh/sshd_config.d/99-hardening.conf`, lấy từ `security/ssh/sshd_config.d/99-hardening.conf` trong repo.

| Thiết lập | Giá trị | Mục đích |
|---|---|---|
| `PermitRootLogin` | `no` | Quản trị qua tài khoản `admin` và sudo |
| `PasswordAuthentication` | `no` | Không xác thực SSH bằng mật khẩu |
| `KbdInteractiveAuthentication` | `no` | Không dùng phương thức keyboard-interactive |
| `PermitEmptyPasswords` | `no` | Không chấp nhận mật khẩu rỗng |
| `PubkeyAuthentication` | `yes` | Cho phép khóa đã được cấp |
| `AuthenticationMethods` | `publickey` | Yêu cầu xác thực bằng khóa |
| `StrictModes` | `yes` | Kiểm tra ownership/quyền file liên quan tới khóa |
| `UsePAM` | `yes` | Giữ xử lý account/session của PAM |
| `MaxAuthTries` | `3` | Tối đa ba lần xác thực thất bại trong một kết nối |
| `LoginGraceTime` | `30` | Ngắt kết nối chưa xác thực sau khoảng 30 giây |
| `X11Forwarding` | `no` | Không cấp chuyển tiếp X11 |
| `AllowAgentForwarding` | `no` | Không cấp chuyển tiếp ssh-agent |
| `LogLevel` | `VERBOSE` | Ghi thêm thông tin xác thực phục vụ kiểm tra |

Cổng `2222` đã có trong `00-notes-lab.conf` của M1-01. Fragment mới không khai báo thêm `Port`; script phải xác nhận cấu hình hiệu lực chỉ có cổng `2222`. Không thêm `AllowUsers admin`: tài khoản `backup` của M4 cần được cấp quyền sau. TCP forwarding giữ nguyên để M1-09 có thể đánh giá `ProxyJump`; tắt agent forwarding không yêu cầu bật lại để dùng `ProxyJump`.

Với phần lớn tùy chọn, OpenSSH dùng giá trị đọc được đầu tiên. Tên `99-hardening.conf` không đảm bảo ghi đè fragment `00-*` hoặc `50-*`; phải kiểm tra cấu hình hiệu lực. `MaxAuthTries` áp dụng cho từng kết nối, không phải cơ chế ban IP; fail2ban thuộc M1-06. Xem [sshd_config(5) của Ubuntu 22.04](https://manpages.ubuntu.com/manpages/jammy/man5/sshd_config.5.html).

## 2. Điều kiện triển khai

- [ ] Hai VM đã có `admin`, SSH key và sudo yêu cầu mật khẩu theo [M1-02](07-m1-02-tai-khoan-quan-tri.md).
- [ ] Kiểm tra SSH mới từ host `192.168.56.1` tới cổng `2222`, có xác minh host key.
- [ ] Có quyền console VirtualBox, mật khẩu local và snapshot gần nhất `firewall-ready`.
- [ ] UFW đã cho phép luồng quản trị và luồng SSH từ service sang backup đúng hợp đồng.
- [ ] Không có người khác đang sửa SSH, tài khoản hay firewall trong cửa sổ áp dụng.

Thực hiện lần lượt từng VM. Giữ phiên SSH đang mở và console trong lúc kiểm tra phiên mới. Không ghi mật khẩu, nội dung private key hoặc `authorized_keys` vào log/evidence. Password local của `admin` tiếp tục dùng cho console và sudo.

## 3. Dry-run, áp dụng và xác nhận

Script `security/ssh/apply.sh` nhận `--role lab-svc|lab-bak`, `--config-file PATH` và một thao tác `--dry-run|--apply|--confirm|--rollback`; mặc định là dry-run. Khi giữ nguyên cây thư mục trong repo, policy mặc định nằm cạnh script tại `sshd_config.d/99-hardening.conf`.

Chép hai file vào guest bằng SCP với khóa admin và known_hosts đã xác minh, chẳng hạn `/home/admin/ssh-apply.sh` và `/home/admin/99-hardening.conf`. Trong guest `lab-svc`:

```bash
sudo bash /home/admin/ssh-apply.sh --role lab-svc \
  --config-file /home/admin/99-hardening.conf --dry-run
sudo bash /home/admin/ssh-apply.sh --role lab-svc \
  --config-file /home/admin/99-hardening.conf --apply
```

Sau apply, **mở một phiên SSH admin mới**, kiểm tra `id` và sudo rồi xác nhận trong vòng 5 phút:

```bash
sudo bash /home/admin/ssh-apply.sh --role lab-svc --confirm
```

Đổi role thành `lab-bak` khi triển khai VM backup. Confirm kiểm tra cấu hình live, kiểm tra các file SSH khác vẫn giữ checksum trước apply, hủy timer rồi đổi tên con trỏ `pending` thành `managed`. Người vận hành phải thực hiện bước thử phiên mới; script không tự chứng minh phiên hiện tại vừa được tạo.

Quy trình của script:

1. Kiểm tra quyền root, Ubuntu 22.04, hostname/IP đúng role, đường dẫn/ownership an toàn và `ssh.service` đang hoạt động. Script yêu cầu một dòng `Include /etc/ssh/sshd_config.d/*.conf` trong cấu hình chính, không có Include lồng trong fragment, và không dùng `ssh.socket`.
2. Sao chép policy đầu vào vào thư mục tạm chỉ root truy cập; dựng candidate với cả cấu hình chính và các fragment. Chạy `sshd -t` trước khi ghi hoặc reload.
3. Kiểm tra `sshd -T -C` cho các ngữ cảnh kết nối cần hỗ trợ, gồm `admin`, `root` và `backup`.
4. `--dry-run` dừng sau kiểm tra candidate, chưa sửa cấu hình live hoặc reload SSH.
5. Khi apply lần đầu, ghi nhận trạng thái chưa có `99-hardening.conf`, checksum candidate và các file SSH còn lại; lưu bản script phục hồi do root sở hữu. Đặt timer rollback 5 phút trước khi cài candidate.
6. Kiểm tra cấu hình live, reload `ssh.service`, sau đó mở một kết nối SSH mới bằng khóa.
7. Chạy confirm từ phiên mới để hủy timer; nếu không xác nhận, timer phục hồi trạng thái fragment trước.

Script chỉ hỗ trợ cài lần đầu khi chưa có `99-hardening.conf`; file có sẵn chưa được quản lý sẽ bị từ chối. Khi policy đã confirm, chạy lại đúng checksum và qua kiểm tra policy hiệu lực là no-op; policy mới khác hoặc file bị sửa ngoài script cần được kiểm tra riêng.

State nằm trong `/var/lib/notes-lab/ssh` và thư mục con `<transaction>`, owner root, mode `0700`. Các file state có mode `0600`. `pending` và `managed` là file chứa transaction ID, không phải file checksum hoặc symlink; checksum nằm trong `<transaction>/new.sha256`. Khi confirm, script đổi tên `pending` thành `managed` bằng một thao tác rename. Bản script phục hồi `<transaction>/apply.sh` do root sở hữu, mode `0700`. Timer có tên `notes-ssh-rollback-<transaction>.timer`. Dry-run chỉ dùng lock/thư mục tạm trong `/run/notes-ssh-bootstrap`, không sửa cấu hình SSH live hoặc service.

Lệnh `sshd -t` kiểm tra cú pháp và khóa host; `sshd -T -C` cho biết policy sau khi áp dụng các khối `Match` tương ứng. Cả hai không thay thế việc đăng nhập qua mạng. Tham khảo [sshd(8) của Ubuntu 22.04](https://manpages.ubuntu.com/manpages/jammy/man8/sshd.8.html).

## 4. Nghiệm thu trên từng VM

Trong guest, thay `laddr` bằng IP của VM đang kiểm tra:

```bash
date --iso-8601=seconds
hostname
sudo /usr/sbin/sshd -t
sudo /usr/sbin/sshd -T -C \
  user=admin,addr=192.168.56.1,host=lab-svc,laddr=192.168.56.10,lport=2222
sudo systemctl is-active ssh.service
sudo ss -ltnp
```

Từ host, mở phiên mới bằng khóa được cấp, bật `IdentitiesOnly=yes`, `BatchMode=yes`, `PreferredAuthentications=publickey` và kiểm tra host key đã biết. Xác nhận UID của `admin` khác `0`, sudo vẫn yêu cầu mật khẩu local và thao tác sudo hợp lệ vẫn chạy được.

| Phép thử | Kết quả cần đạt | Giới hạn diễn giải |
|---|---|---|
| Admin với khóa hợp lệ | Đăng nhập mới được trên cổng `2222` | Phiên cũ còn mở chưa đủ chứng minh |
| Root với khóa admin | Bị từ chối; `permitrootlogin no` trong `sshd -T -C` | Root chưa được cấp khóa đó; từ chối riêng lẻ chưa cô lập nguyên nhân |
| Client chỉ thử password/keyboard-interactive | Server chỉ cung cấp `publickey`, không đăng nhập được | Không gửi mật khẩu thật để thử policy |
| Ba khóa sai đứng trước khóa hợp lệ thứ tư | Ngắt với `Too many authentication failures` | Khóa thử nằm ngoài repo, không thêm vào server |
| TCP kết nối, nhận banner rồi không xác thực | Server đóng sau khoảng 30 giây | Đo thời gian thực, ghi cả sai số |
| Host key và `authorized_keys` | Checksum/fingerprint không đổi | Không lưu nội dung khóa vào biên bản |
| Sudo, mount `/srv`, UFW | Vẫn đúng nghiệm thu trước đó | SSH hardening không thay thế các nghiệm thu này |

Khóa sai và client thử phải thuộc lab được phép kiểm tra. Chạy kiểm thử giới hạn, từng lượt; sau mỗi lượt xác nhận admin vẫn đăng nhập được. `LogLevel VERBOSE` có thể ghi fingerprint và nguồn kết nối, nên chỉ trích phần cần thiết.

## 5. Reboot và phục hồi

- [ ] Chạy lại apply với candidate đã có, xác nhận cấu hình không đổi và không bỏ sót transaction chờ confirm.
- [ ] Xác nhận transaction trước khi reboot; ghi boot ID hiện tại qua `/proc/sys/kernel/random/boot_id`.
- [ ] Reboot, mở SSH mới bằng khóa, ghi boot ID mới và kiểm tra lại policy hiệu lực, sudo, mounts, UFW.
- [ ] Kiểm tra `systemctl --failed`, lưu ảnh console đã lọc bí mật.
- [ ] Shutdown sạch và tạo snapshot `ssh-ready`, giữ các snapshot cũ.

Nếu phiên mới thất bại, dùng phiên cũ hoặc console để rollback transaction đang chờ:

```bash
sudo bash /home/admin/ssh-apply.sh --role lab-svc --rollback
```

Rollback kiểm tra candidate trước khi phục hồi rồi reload SSH; lần triển khai đầu trả về trạng thái chưa có fragment `99-hardening.conf`. Nếu file bị sửa bên ngoài, script dừng để tránh ghi đè; cần kiểm tra qua console. Khi apply lỗi sau khi bắt đầu thay đổi, script thử gọi rollback ngay và vẫn báo lỗi triển khai. Timer cũng gọi rollback nếu chưa confirm sau 5 phút. Đây không phải bảo đảm phục hồi trong mọi lỗi: nếu SSH nền hoặc state bị sửa không hợp lệ, cần xử lý qua console. Timer transient không bảo vệ qua reboot, vì vậy phải confirm trước reboot. `--rollback` chỉ dùng khi còn transaction pending, không phải lệnh hoàn tác tùy ý sau confirm.

M1-05 hoàn tất khi cả hai VM qua nghiệm thu thật. Tài khoản/khóa backup, bastion, fail2ban, auditd và Lynis được triển khai theo đầu việc tương ứng; không suy ra đã hoàn tất từ cấu hình SSH này.
