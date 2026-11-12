# M1-02 — Tài khoản quản trị non-root

Người phụ trách: **Nguyễn Ngọc Tuân (M1)**. Mục này chuẩn hóa tài khoản `admin` đã có trên hai VM: đăng nhập SSH bằng khóa, quản trị bằng `sudo` có yêu cầu mật khẩu và giữ quyền truy cập ổn định sau khi chạy lại script hoặc reboot.

Nhánh `feat/m1-admin-access` được tạo tiếp trên commit M1-01 `2cbed21` thuộc [PR #5](https://github.com/Youmei295/linux-project/pull/5). PR M1-02 dùng nhánh M1-01 làm base để reviewer chỉ thấy thay đổi mục 2. M5 cần merge M1-01 trước, rồi đổi base PR M1-02 sang `main` và kiểm tra lại diff/CI. Xem [biên bản M1-02](evidence/02-security/2026-11-12-m1-02.md) để biết kết quả thực tế.

## 1. Phạm vi

| Thành phần | Cấu hình cần đạt |
|---|---|
| VM | `lab-svc` — `192.168.56.10`; `lab-bak` — `192.168.56.11` |
| Tài khoản hằng ngày | `admin`, UID thông thường khác `0`, có home và shell đăng nhập |
| Quyền quản trị | Thành viên nhóm `sudo`; policy yêu cầu mật khẩu khi nâng quyền |
| SSH từ Windows | Khóa riêng ngoài repo; kết nối `admin` trên cổng `2222` |
| File SSH của tài khoản | `.ssh` quyền `0700`, `authorized_keys` quyền `0600`, thuộc `admin` |
| Tính lặp lại | Thêm lại cùng khóa không tạo bản sao, không làm mất khóa có sẵn; đăng nhập vẫn hoạt động sau reboot |

M1-01 đã tạo tài khoản, khóa truy cập và mật khẩu local. Mật khẩu local dùng cho console và `sudo`; SSH password authentication đã tắt ở nền M1-01. M1-02 giữ cách truy cập này, không bật đăng nhập SSH bằng mật khẩu. Gia cố SSH đầy đủ thuộc M1-05; firewall thuộc M1-04.

Private key, public key dùng triển khai và mật khẩu trên host được quản lý ngoài Git tại `D:\linux-project-vms\secrets`. Không chép mật khẩu, hash, nội dung khóa hoặc cấu hình cài đặt chứa chúng vào tài liệu, command line hay evidence. Khi cần `sudo`, nhập mật khẩu vào prompt tương tác của guest.

## 2. Chuẩn bị

- [ ] Cả hai VM đã qua nghiệm thu M1-01 và truy cập được bằng khóa SSH.
- [ ] Người vận hành có mật khẩu local hiện tại để dùng `sudo` và console khi cần.
- [ ] Xác nhận fingerprint SSH của đúng VM bằng bằng chứng M1-01 hoặc console.
- [ ] Tài khoản đích `admin` đã tồn tại với UID thông thường và mật khẩu local dùng được.
- [ ] Có script `infra/bootstrap/01-users-sudo.sh` và file public key hợp lệ ngoài repo.

Giữ snapshot `base-clean` của M1-01. Không ghi đè, xóa hoặc tạo lại snapshot cùng tên khi thực hiện mục này. Sau nghiệm thu M1-02, người vận hành có thể tạo checkpoint tên riêng nếu cần.

## 3. Áp dụng trên từng guest

Script có giao diện:

```bash
sudo bash 01-users-sudo.sh --user admin --public-key-file /path/id_ed25519.pub --dry-run
sudo bash 01-users-sudo.sh --user admin --public-key-file /path/id_ed25519.pub
```

`--user` mặc định là `admin`; ví dụ vẫn ghi rõ để dễ kiểm tra. Script chuẩn hóa tài khoản đã tồn tại, không tạo tài khoản hay đổi mật khẩu; dừng khi tài khoản đích không phải tài khoản thông thường hoặc chưa có mật khẩu local dùng được. `--dry-run` kiểm tra trạng thái guest và cấu hình tạm, chưa áp dụng thay đổi lâu dài.

File đầu vào chứa một public key Ed25519 thông thường, không kèm tùy chọn ủy quyền. Script giữ nguyên các khóa khác, không thêm trùng khóa đích; nếu khóa đích đã có tùy chọn giới hạn trong `authorized_keys`, script dừng để tránh tạo một dòng mới bỏ qua giới hạn đó. Nhóm `sudo` được thêm dưới dạng supplementary group, giữ các nhóm hiện có; quyền file và owner được chuẩn hóa.

Policy quản lý tại `/etc/sudoers.d/99-notes-admin` chứa `admin ALL=(ALL:ALL) PASSWD: ALL`, có dấu nhận diện file của script. Script kiểm tra fragment và toàn bộ sudoers, từ chối policy `NOPASSWD`/`!authenticate` gây mâu thuẫn. Các file được thay thế có bản sao tại `/var/backups/notes-admin.*` trong guest (root sở hữu, thư mục `0700`); nếu kiểm tra sau ghi thất bại, script phục hồi file và membership vừa thay đổi. Không phục hồi `/etc/group` nguyên file để tránh ghi đè nhóm khác. Script không sửa hoặc reload sshd.

Ví dụ chép script và public key từ PowerShell, tại thư mục `D:\linux-project`:

```powershell
$TargetIp = '192.168.56.10'
$PrivateKeyPath = 'D:\linux-project-vms\secrets\id_ed25519'
$KnownHosts = 'UserKnownHostsFile=D:\linux-project-vms\secrets\known_hosts'
scp -i $PrivateKeyPath -P 2222 -o $KnownHosts .\infra\bootstrap\01-users-sudo.sh "admin@${TargetIp}:/home/admin/01-users-sudo.sh"
scp -i $PrivateKeyPath -P 2222 -o $KnownHosts "${PrivateKeyPath}.pub" "admin@${TargetIp}:/home/admin/m1-02-admin.pub"
ssh -t -i $PrivateKeyPath -p 2222 -o $KnownHosts "admin@$TargetIp"
```

Trong phiên guest:

```bash
sudo bash /home/admin/01-users-sudo.sh \
  --user admin --public-key-file /home/admin/m1-02-admin.pub --dry-run

sudo bash /home/admin/01-users-sudo.sh \
  --user admin --public-key-file /home/admin/m1-02-admin.pub
```

Thực hiện tương tự với `$TargetIp = '192.168.56.11'`. Giữ phiên đang mở trong lúc thử một phiên SSH mới, để có thể xử lý nếu file khóa hoặc sudo policy chưa đúng. Kiểm tra kết quả hiệu lực bằng các bước tiếp theo; chỉ có một dòng `PASSWD` trong file chưa đủ chứng minh toàn bộ policy sudo đang yêu cầu mật khẩu.

## 4. Nghiệm thu quyền tài khoản và sudo

Các lệnh dưới chạy trong phiên SSH của **`admin`**, không chạy trong shell root:

```bash
date --iso-8601=seconds
hostname
id
id -u
groups
stat -c '%a %U:%G %n' /home/admin/.ssh /home/admin/.ssh/authorized_keys
sudo visudo -c
sudo -l
```

Kết quả cần có: UID khác `0`, thuộc nhóm `sudo`, owner của thư mục/file SSH là `admin`, quyền lần lượt `700` và `600`, cú pháp sudoers hợp lệ và quyền `sudo` đúng dự kiến.

Kiểm tra sudo thực sự yêu cầu mật khẩu sau khi xóa cache xác thực:

```bash
sudo -k
if sudo -n true; then
  echo 'FAIL: sudo khong yeu cau mat khau sau khi xoa cache'
else
  echo 'Non-interactive sudo rejected; kiem tra mat khau tuong tac tiep theo'
fi

sudo -k
sudo id -u
```

`sudo -n true` phải trả mã lỗi khác `0` vì cần mật khẩu. Sau đó `sudo id -u` phải hỏi mật khẩu và trả `0` khi nhập đúng. Nếu cả hai lệnh đều thất bại vì thiếu quyền hoặc sai cấu hình, mục sudo chưa đạt. Không ghi thao tác nhập mật khẩu vào log; chỉ lưu prompt đã lọc và kết quả UID.

## 5. Chạy lại và kiểm tra sau reboot

- [ ] Ghi checksum của `authorized_keys` trước khi chạy lại; không in nội dung khóa vào evidence.
- [ ] Chạy lại cùng lệnh `01-users-sudo.sh`; xác nhận checksum không đổi khi khóa đã có và các khóa cũ được giữ.
- [ ] Kiểm tra lại quyền `700/600`, owner và `visudo -c`.
- [ ] Mở phiên SSH mới bằng khóa, kiểm tra UID của `admin` và thử sudo có mật khẩu.
- [ ] Reboot từng VM qua `sudo systemctl reboot` sau khi báo nhóm nếu VM đang dùng chung.
- [ ] Kết nối lại bằng khóa trên cổng `2222`, kiểm tra `id`, nhóm, quyền file và hai trường hợp sudo ở mục 4.
- [ ] Lưu bằng chứng riêng cho `lab-svc` và `lab-bak`, rồi mới cập nhật trạng thái trong biên bản.

Nghiệm thu chỉ hoàn tất khi cả hai VM đạt. Ghi rõ lỗi đã gặp và lần kiểm tra lại; kiểm thử cú pháp hoặc `--dry-run` không thay thế kết quả đăng nhập và sudo thật.

## 6. Bằng chứng và giới hạn

Biên bản tại [docs/evidence/02-security/2026-11-12-m1-02.md](evidence/02-security/2026-11-12-m1-02.md) cần ghi hostname, timestamp, kết quả `id`, quyền file, `visudo -c`, `sudo -l`, kiểm tra sudo cần mật khẩu, chạy lại script và đăng nhập sau reboot. Có thể ghi fingerprint hoặc checksum để đối chiếu mà không chép nội dung khóa.

Kết quả M1-02 chỉ xác nhận tài khoản quản trị và truy cập cần thiết. Mount dữ liệu, SSH hardening đầy đủ, firewall, fail2ban, auditd và Lynis tiếp tục được nghiệm thu theo các đầu việc riêng.
