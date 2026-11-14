# M1-07 — Audit truy cập ghi và thuộc tính tài khoản

Người phụ trách: **Nguyễn Ngọc Tuân (M1)**. Áp dụng trên Ubuntu 22.04 của `lab-svc` (`192.168.56.10`) và `lab-bak` (`192.168.56.11`). Kết quả từng VM nằm trong [biên bản M1-07](evidence/02-security/2026-11-13-m1-07.md); hướng dẫn này không tự xác nhận nghiệm thu.

## 1. Quy tắc và phạm vi

File nguồn `security/auditd/rules.d/10-identity.rules` được cài thành `/etc/audit/rules.d/10-identity.rules`, quyền `0640 root:root` theo deploy manifest:

```text
-w /etc/passwd -p wa -k identity
-w /etc/shadow -p wa -k identity
```

Bảng phân công dùng cụm “ghi/đọc”, nhưng `wa` chỉ theo dõi thao tác có ý định ghi (`w`) và thay đổi thuộc tính (`a`). Nó **không bật theo dõi đọc (`r`)**. Audit xét cờ mở file để nhận biết ý định ghi; một sự kiện mở file để ghi không chứng minh nội dung đã thay đổi. Xem [auditctl(8) của Ubuntu 22.04](https://manpages.ubuntu.com/manpages/jammy/man8/auditctl.8.html).

Mục này không thêm `-e 2`, chế độ panic hay tham số kernel. Không tuyên bố bao phủ toàn bộ quá trình boot, mọi thao tác tài khoản, hoặc cơ chế chống quản trị viên sửa rule.

## 2. Cài đặt và nạp rule

Thực hiện lần lượt trên từng VM bằng tài khoản `admin` qua SSH `2222`, có sudo và console dự phòng. Không có người khác đang sửa tài khoản hoặc rule audit trong lúc triển khai. Chạy các lệnh dưới từ thư mục gốc repo đã chép vào guest:

```bash
sudo apt-get update
sudo apt-get install --no-install-recommends auditd
sudo systemctl enable --now auditd
sudo auditctl -s
sudo auditctl -l
sudo find /etc/audit/rules.d -maxdepth 1 -type f -name '*.rules' -print
```

Đọc các rule hiện có trước khi nạp. Nếu đang có `enabled 2`, rule `never,task`, rule loại trừ liên quan hoặc rule chỉ tồn tại trong kernel chưa được lưu bền, phải xử lý cùng owner trước. Không xóa chúng để làm bài kiểm tra đạt. Kernel cần `enabled 1`, PID auditd khác `0`; ghi lại bộ đếm `lost` ban đầu.

Sao lưu cấu hình ngoài repo, giữ nguyên các fragment khác và dừng nếu đích đã có nội dung khác:

```bash
sudo bash <<'SH'
set -euo pipefail
source_file=security/auditd/rules.d/10-identity.rules
target=/etc/audit/rules.d/10-identity.rules
if [[ -e "$target" ]] && ! cmp -s "$source_file" "$target"; then
  echo 'Existing identity rule differs; review before replacing.' >&2
  exit 1
fi
backup=$(mktemp -d /var/backups/notes-auditd.XXXXXXXX)
chmod 700 "$backup"
cp -a /etc/audit "$backup/"
auditctl -l > "$backup/runtime-rules.before"
install -o root -g root -m 0640 "$source_file" "$target"
printf 'Backup: %s\n' "$backup"
augenrules --load
SH
sudo auditctl -l -k identity
sudo auditctl -s
sudo stat -c '%a %U:%G %n' /etc/audit/rules.d/10-identity.rules /etc/audit/audit.rules
sudo augenrules --check
```

`augenrules` gộp các file `.rules` theo thứ tự tên và `--load` nạp vào kernel. `--check` chỉ kiểm tra bản gộp có cần cập nhật; nó không thay thế việc kiểm tra lỗi nạp, rule hiệu lực và sự kiện thật. Không tự thêm `-D` hoặc sửa trực tiếp file sinh `/etc/audit/audit.rules`. Xem [augenrules(8)](https://manpages.ubuntu.com/manpages/jammy/man8/augenrules.8.html).

Fragment giữ quyền `0640 root:root`. Loader truyền **file gộp** cho `auditctl -R`; [mã nguồn augenrules 3.0.7](https://github.com/linux-audit/audit-userspace/blob/v3.0.7/init.d/augenrules) cũng đặt file gộp ở mode `0640`. Dùng `stat` đối chiếu quyền của cả fragment và file gộp với bản loader cài trong VM.

## 3. Tạo sự kiện có kiểm soát

Đoạn Python dùng thư viện chuẩn, mở từng file với ý định ghi rồi đóng; không gọi `write`, không truncate và không sửa tài khoản. Nó gọi `fchmod` với đúng mode hiện có để tạo thao tác thuộc tính. SHA-256 được so sánh trong bộ nhớ; không in nội dung hay hash file mật khẩu. `ctime` có thể đổi do thao tác thuộc tính.

```bash
sudo python3 - <<'PY'
import hashlib
import os
import stat

def fingerprint(path):
    info = os.lstat(path)
    assert stat.S_ISREG(info.st_mode) and info.st_nlink == 1, path
    with open(path, "rb") as stream:
        digest = hashlib.sha256(stream.read()).digest()
    return (digest, info.st_mode, info.st_uid, info.st_gid, info.st_size)

print("probe_pid=" + str(os.getpid()))
for path in ("/etc/passwd", "/etc/shadow"):
    before = fingerprint(path)
    fd = os.open(path, os.O_WRONLY | os.O_APPEND | os.O_NOFOLLOW)
    try:
        os.fchmod(fd, stat.S_IMODE(before[1]))
    finally:
        os.close(fd)
    assert fingerprint(path) == before, path
    print(path + ": content, mode, owner and size unchanged")
PY
sudo ausearch -k identity -ts recent -i
sudo auditctl -s
```

Lọc thêm `-p PID` bằng `probe_pid` vừa in nếu có sự kiện khác. Đợi vài giây rồi tìm lại nếu auditd chưa ghi xong. Cần xác nhận `key=identity`, `success=yes` và hai syscall cho mỗi file: `openat` với ý định ghi, tiếp theo là `fchmod`. `openat` có `PATH name=/etc/passwd` hoặc `/etc/shadow`; `fchmod` làm việc qua file descriptor nên `PATH name=(null)` vẫn có thể là sự kiện hợp lệ. Khi đó ghép `dev`/`inode` với sự kiện mở file có tên và kết quả `stat`, rồi đối chiếu PID cùng FD (`exit` của `openat`, `a0` của `fchmod`). Không yêu cầu `fchmod` luôn in lại đường dẫn.

Mỗi syscall có ID sự kiện riêng; dùng thời gian và PID để xác định đúng lượt thử. Kiểm tra `lost` không tăng. Không chạy `cat /etc/shadow` để minh họa: rule này không theo dõi đọc và không cần công khai dữ liệu mật khẩu.

`ausearch -i` diễn giải số thành tên dễ đọc. Các record `SYSCALL`, `PATH`, `CWD`… có cùng ID thuộc một sự kiện. `auid=admin` thể hiện người đăng nhập ban đầu; `uid=root`/`euid=root` phản ánh tiến trình đã nâng quyền bằng sudo. Phiên không được gán loginuid có thể hiện `auid=unset`; không suy diễn đó là đăng nhập root. Xem [ausearch(8)](https://manpages.ubuntu.com/manpages/jammy/man8/ausearch.8.html) và [auditctl(8)](https://manpages.ubuntu.com/manpages/jammy/man8/auditctl.8.html).

## 4. Nghiệm thu sau reboot

Ghi boot ID (`cat /proc/sys/kernel/random/boot_id`), reboot từng VM rồi kết nối SSH mới. Không chạy lại `augenrules --load` trước phép kiểm tra này vì cần chứng minh rule tự nạp khi boot:

```bash
cat /proc/sys/kernel/random/boot_id
sudo systemctl is-enabled auditd
sudo systemctl is-active auditd
sudo auditctl -l -k identity
sudo auditctl -s
sudo systemctl --failed --no-pager
```

Lặp lại phép thử ở mục 3 và đối chiếu sự kiện mới. Ghi trạng thái SSH, UFW, fail2ban và mount dữ liệu để phát hiện ảnh hưởng ngoài dự kiến. Bằng chứng gồm phiên bản gói, rule hiệu lực, quyền file, boot ID, kết quả so sánh trước/sau và trích xuất metadata sự kiện đã kiểm tra. Giữ raw log, bản sao cấu hình và dữ liệu tài khoản ngoài Git. Chỉ tạo snapshot `auditd-ready` sau khi cả hai VM qua kiểm tra.

## 5. Khôi phục

Nếu cần bỏ riêng rule mới, xác nhận `/etc/audit/rules.d/10-identity.rules` vẫn là bản M1-07, chuyển file này ra khỏi `rules.d` vào thư mục backup đã ghi nhận rồi nạp lại bằng `augenrules --load`. Nếu ruleset không có lệnh reset, rule đã nạp có thể còn trong kernel; khi đó gỡ chính xác hai watch bằng `auditctl -W /etc/passwd -p wa -k identity` và `auditctl -W /etc/shadow -p wa -k identity`. Không dùng `auditctl -D` để xóa mọi rule.

Nếu có file đích trước triển khai, khôi phục chính file đó từ backup rồi nạp lại. Kiểm tra toàn bộ `auditctl -l`, `auditctl -s` và service; giữ các rule của owner khác. Khi kernel ở trạng thái immutable, chỉnh file bền chưa đổi được kernel đang chạy: cần cửa sổ reboot đã thống nhất và kiểm tra lại sau boot.
