# M1-09 — Sơ đồ mạng và SSH qua bastion

Người phụ trách: **Nguyễn Ngọc Tuân (M1)**. Dùng `lab-bak` (`192.168.56.11`) làm jump host đến `lab-svc` (`192.168.56.10`), cùng cổng SSH `2222`. [Sơ đồ và chiều traffic](architecture.md) mô tả hai VM; [biên bản M1-09](evidence/01-system/2026-11-15-m1-09.md) ghi kết quả demo thực tế, kiểm tra sau reboot và snapshot.

## 1. Phạm vi

M1-09 bổ sung một fragment SSH trên `lab-bak`, một rule UFW trên `lab-svc` và mẫu SSH client trên host. Đường SSH trực tiếp từ host `192.168.56.1` đến cả hai VM được giữ để phục hồi.

ProxyJump dùng hai kết nối SSH do client trên host xác thực, kết nối thứ hai đi qua TCP forwarding trên `lab-bak`. Private key chỉ nằm trên host; không chép khóa vào guest và không dùng `ssh -A`. Cả hai server vẫn được kiểm tra host key. `admin` có shell và sudo nên đây là demo bastion, không phải tài khoản chỉ được chuyển tiếp hoặc vùng mạng cô lập. [ssh_config(5)](https://manpages.ubuntu.com/manpages/jammy/man5/ssh_config.5.html) mô tả ProxyJump; [sshd_config(5)](https://manpages.ubuntu.com/manpages/jammy/man5/sshd_config.5.html) nêu giới hạn của policy forwarding khi user vẫn có shell.

## 2. Điều kiện trước khi đổi

- Cả hai VM đã có cấu hình M1-01–08, snapshot `lynis-ready`, console VirtualBox và SSH key của `admin` trên host.
- SSH trực tiếp đến cả hai máy hoạt động, sudo yêu cầu mật khẩu; không có transaction SSH/UFW đang chờ confirm hoặc rollback.
- Host-only đúng `192.168.56.0/24`, `enp0s8` của `lab-svc` là `.10`, của `lab-bak` là `.11`; host là `.1`.
- Ghi lại cấu hình hiệu lực, rule UFW, boot ID, service, mount và bản sao cấu hình vào thư mục root riêng ngoài repo. Giữ một phiên SSH trực tiếp cùng console trong lúc đổi.

Trên từng guest, kiểm tra trước:

```bash
hostname
date -Is
cat /proc/sys/kernel/random/boot_id
ip -br a
sudo /usr/sbin/sshd -t
sudo ufw status verbose
sudo systemctl is-active ssh ufw fail2ban auditd
findmnt /srv/data
findmnt /srv/backup
```

Đừng dùng việc thử sai mật khẩu nhiều lần để kiểm tra đường đi: fail2ban có thể ban host hoặc bastion. Phép thử forwarding dưới đây dùng xác thực khóa hợp lệ.

## 3. SSH forwarding trên `lab-bak`

Chỉ cài [`90-bastion-admin.conf`](../security/ssh/sshd_config.d/90-bastion-admin.conf) trên `lab-bak`, mode `0644 root:root`. Các giá trị cần đạt cho `admin`:

```text
AllowTcpForwarding local
PermitOpen 192.168.56.10:2222
PermitListen none
```

`local` tính theo phía SSH client; ProxyJump dùng loại chuyển tiếp này. `PermitOpen` giới hạn đích TCP mà sshd mở hộ client, còn `PermitListen none` không cho tạo remote TCP listener. Rule áp dụng trong `Match User admin`; không đổi policy của user khác. `PermitRootLogin no`, xác thực public key và `AllowAgentForwarding no` từ M1-05 vẫn phải hiệu lực.

Chép source vào guest, giữ cấu trúc repo rồi chạy đoạn sau **từ gốc repo trên `lab-bak`**. Đây là bước cài lần đầu; nếu file đích đã có, dừng để đối chiếu, không ghi đè. Candidate giữ toàn bộ cấu hình hiện có và chỉ thêm fragment mới; thay đúng một đường `Include` trong bản sao của main config.

```bash
sudo bash <<'SH'
set -euo pipefail
umask 077
test "$(hostname -s)" = lab-bak
source_file=security/ssh/sshd_config.d/90-bastion-admin.conf
target=/etc/ssh/sshd_config.d/90-bastion-admin.conf
test -f "$source_file" && test ! -L "$source_file"
test ! -e "$target" && test ! -L "$target"
candidate=$(mktemp -d /run/m109-sshd.XXXXXXXX)
trap 'rm -rf -- "$candidate"' EXIT
cp -a /etc/ssh/sshd_config.d "$candidate/fragments"
install -o root -g root -m 0644 "$source_file" \
  "$candidate/fragments/90-bastion-admin.conf"
python3 - "$candidate" <<'PY'
import sys
from pathlib import Path
candidate = Path(sys.argv[1])
original = Path('/etc/ssh/sshd_config').read_text()
old = 'Include /etc/ssh/sshd_config.d/*.conf'
if original.count(old) != 1:
    raise SystemExit('Review the existing Include layout before changing it')
new = f'Include {candidate}/fragments/*.conf'
(candidate / 'sshd_config').write_text(original.replace(old, new))
PY
/usr/sbin/sshd -t -f "$candidate/sshd_config"
/usr/sbin/sshd -T -f "$candidate/sshd_config" \
  -C user=admin,host=windows,addr=192.168.56.1,laddr=192.168.56.11,lport=2222 \
  > "$candidate/admin.effective"
for expected in \
  'allowtcpforwarding local' \
  'permitopen 192.168.56.10:2222' \
  'permitlisten none' \
  'port 2222' \
  'permitrootlogin no' \
  'passwordauthentication no' \
  'kbdinteractiveauthentication no' \
  'pubkeyauthentication yes' \
  'authenticationmethods publickey' \
  'allowagentforwarding no'; do
  grep -Fx -- "$expected" "$candidate/admin.effective"
done
for account in backup root; do
  context="user=$account,host=windows,addr=192.168.56.1,laddr=192.168.56.11,lport=2222"
  /usr/sbin/sshd -T -C "$context" > "$candidate/$account.before"
  /usr/sbin/sshd -T -f "$candidate/sshd_config" -C "$context" \
    > "$candidate/$account.after"
  cmp -- "$candidate/$account.before" "$candidate/$account.after"
done
backup=$(mktemp -d /var/backups/notes-bastion.XXXXXXXX)
cp -a /etc/ssh/sshd_config /etc/ssh/sshd_config.d "$backup/"
printf 'Backup: %s\n' "$backup"
install -o root -g root -m 0644 "$source_file" "$target"
/usr/sbin/sshd -t
systemctl reload ssh.service
SH
```

Đoạn trên đối chiếu toàn bộ cấu hình hiệu lực của user `backup` và `root` trước khi cài; nếu môi trường có policy cho user/nguồn khác, thêm đúng context cần kiểm tra. `sshd -t` phải kiểm tra toàn bộ cấu hình, không chỉ fragment; không thêm `Match all` hoặc sửa các file M1-05 để né lỗi thứ tự Include. Nếu bước sau `install` lỗi, giữ phiên quản trị đang mở và phục hồi fragment theo mục 7 trước khi tiếp tục.

Sau reload, mở một phiên SSH trực tiếp mới đến `lab-bak`, xác nhận key login và sudo, rồi xem cấu hình hiệu lực:

```bash
sudo /usr/sbin/sshd -T \
  -C user=admin,host=windows,addr=192.168.56.1,laddr=192.168.56.11,lport=2222 \
  | grep -E '^(port|permitrootlogin|passwordauthentication|authenticationmethods|allowagentforwarding|allowtcpforwarding|permitopen|permitlisten) '
sudo stat -c '%a %U:%G %n' /etc/ssh/sshd_config.d/90-bastion-admin.conf
```

## 4. UFW cho hop thứ hai trên `lab-svc`

SSH trên `lab-svc` nhận kết nối do `lab-bak` tạo với nguồn `.11`. Chỉ thêm đúng nguồn, đích, cổng và interface này. Đọc `ufw status numbered` trước; nếu đã có rule tương đương từ tác vụ khác, xác định owner trước khi thêm hoặc dự định xóa nó lúc rollback.

```bash
sudo ufw status numbered
sudo ufw allow in on enp0s8 proto tcp \
  from 192.168.56.11 to 192.168.56.10 port 2222 \
  comment 'M1 bastion SSH'
sudo ufw status verbose
sudo ufw show added
```

Chạy lại chính lệnh `ufw allow` với cùng comment phải báo bỏ qua rule đã có; đối chiếu số rule không tăng. UFW cập nhật live và lưu rule bền; không cần `ufw reset`, tắt firewall hoặc mở cả subnet cho SSH. Theo [ufw(8)](https://manpages.ubuntu.com/manpages/jammy/man8/ufw.8.html), `allow in on ... from ... to ... port ...` là rule vào máy đích, không phải rule `route`.

M1-04 ghi digest cấu hình/runtime sau nghiệm thu. Rule M1-09 là thay đổi có chủ ý nên chạy lại `security/firewall/ufw/apply.sh --role lab-svc` sẽ từ chối khi digest không còn khớp. Giữ nguyên lịch sử đó; không sửa `managed`, `after.digest` hoặc `runtime.digest` để giả thành `NO CHANGE`. Kiểm tra trực tiếp rule mới cùng các rule cũ và ghi bằng chứng M1-09. Với SSH, các guard M1-05 kiểm tra từng phần ở những bước khác nhau; không dùng việc script báo unchanged để thay thế kiểm tra `sshd -T -C` sau khi thêm fragment.

## 5. Mẫu SSH client trên host

Dùng [`infra/inventory/ssh_config.example`](../infra/inventory/ssh_config.example), sao chép thành file riêng **ngoài repo**. Điền đường dẫn tuyệt đối đến private key và `known_hosts` của chính máy host. Ví dụ Windows dùng dấu `/` trong đường dẫn OpenSSH: `D:/linux-project-vms/secrets/id_ed25519`. File config chứa đường dẫn, không chứa nội dung khóa.

Giữ `StrictHostKeyChecking yes`, `IdentitiesOnly yes`, `ForwardAgent no`; cả alias bastion và đích phải có thông tin key, user, port và known-hosts đúng. Đối chiếu fingerprint host key từ console của từng VM trước khi thêm vào `known_hosts`; `ssh-keyscan` chỉ thu thập key, không tự xác thực danh tính server. Không tắt kiểm tra host key để bỏ qua lỗi alias hoặc cổng.

Lượt nghiệm thu trên Windows dùng OpenSSH `10.3p1` đi kèm Git for Windows tại `C:/Program Files/Git/usr/bin/ssh.exe`. Client tích hợp Windows `8.1p1` có những lần thử bị lỗi `WSASend 10053` hoặc đóng kết nối; bộ kiểm tra cùng cấu hình đã chạy đạt bằng Git SSH. Đây là quan sát trong môi trường lab, chưa xác định nguyên nhân gốc của lỗi client tích hợp và không phải kết luận lỗi policy trên VM.

Trong PowerShell, chọn rõ executable rồi đặt đường dẫn file config riêng. Dùng dấu `/` trong đường dẫn truyền cho `-F` và các đường dẫn bên trong config: ở lần thử với Git SSH, dấu `\` trong đường dẫn config không được giữ đúng khi ProxyJump khởi chạy SSH con. Điều chỉnh đường dẫn executable nếu Git được cài ở vị trí khác, ghi phiên bản client và kiểm tra lại:

```powershell
$labSsh = 'C:/Program Files/Git/usr/bin/ssh.exe'
$labSshConfig = 'D:/linux-project-vms/secrets/ssh_config'
& $labSsh -V
& $labSsh -F $labSshConfig -G lab-bak
& $labSsh -F $labSshConfig -G lab-svc
& $labSsh -F $labSshConfig -G lab-svc-direct
```

`lab-svc` phải có `proxyjump lab-bak`, `hostname 192.168.56.10`, port `2222`. `lab-bak` đi trực tiếp `.11`; `lab-svc-direct` đi trực tiếp `.10`. `ssh -G` chỉ đọc config, chưa chứng minh kết nối được.

## 6. Demo và nghiệm thu

Bật cả hai VM. Từ PowerShell trên host, dùng đúng file config đã chuẩn bị:

```powershell
& $labSsh -F $labSshConfig lab-bak 'hostname; id -un; printenv SSH_CONNECTION'
& $labSsh -F $labSshConfig lab-svc-direct 'hostname; id -un; printenv SSH_CONNECTION'
& $labSsh -v -F $labSshConfig lab-svc 'hostname; id -un; printenv SSH_CONNECTION'
```

Kết quả dự kiến: lệnh cuối trả `lab-svc`, `admin`, `SSH_CONNECTION` có IP nguồn `192.168.56.11`, đích `192.168.56.10`, cổng server `2222`. Lệnh direct phải cho nguồn `.1`; lệnh vào `lab-bak` cũng cho nguồn `.1`. Cổng nguồn là cổng tạm, không cố định. Log `-v` cho thấy dùng jump host và xác thực public key ở hai hop; chỉ đưa phần đã rà soát vào evidence.

Kiểm tra một đích forwarding ngoài allowlist bằng khóa hợp lệ:

```powershell
& $labSsh -F $labSshConfig -W 192.168.56.10:22 lab-bak
```

Kỳ vọng `administratively prohibited` và exit khác `0`, vì `PermitOpen` chỉ cho `.10:2222`. Phân biệt lỗi policy này với timeout do UFW hoặc lỗi xác thực. Kiểm tra remote forwarding bị từ chối bằng `ExitOnForwardFailure=yes` nếu bổ sung demo; không để lại SSH tunnel chạy nền.

Ghi boot ID của từng VM, reboot từng máy rồi mở lại các phiên mới trên host. Xác nhận lại ProxyJump, đường trực tiếp, đích bị từ chối, effective SSH policy, UFW, fail2ban, auditd, mount dữ liệu và sudo. Không nạp lại cấu hình trước kiểm tra sau reboot. Trên `lab-svc`, log SSH phải ghi nguồn `.11` cho phiên qua bastion; đây cũng là địa chỉ fail2ban có thể ban nếu thử đăng nhập sai đến đích qua jump host.

Biên bản cần lưu trước/sau rule, cấu hình hiệu lực theo user, output demo, boot ID, trạng thái dịch vụ và ảnh thực tế. Giữ raw log và backup cấu hình ngoài repo; không công khai private key, mật khẩu hoặc nội dung file tài khoản. Chỉ tạo snapshot nghiệm thu mới khi kiểm tra đạt và hai VM đã shutdown sạch.

## 7. Phục hồi riêng phần M1-09

Sử dụng SSH trực tiếp hoặc console. Trên `lab-bak`, đối chiếu file live với asset M1-09, rồi chỉ chuyển fragment mới ra khỏi thư mục Include. Chạy từ gốc repo trên guest:

```bash
sudo bash <<'SH'
set -euo pipefail
test "$(hostname -s)" = lab-bak
source_file=security/ssh/sshd_config.d/90-bastion-admin.conf
target=/etc/ssh/sshd_config.d/90-bastion-admin.conf
test -f "$target" && test ! -L "$target"
cmp -- "$source_file" "$target"
recovery=$(mktemp -d /var/backups/notes-bastion-rollback.XXXXXXXX)
mv -- "$target" "$recovery/"
if ! /usr/sbin/sshd -t; then
  mv -- "$recovery/90-bastion-admin.conf" "$target"
  exit 1
fi
systemctl reload ssh.service
printf 'Removed fragment retained in %s\n' "$recovery"
SH
```

Trên `lab-svc`, xóa đúng rule do M1-09 thêm, không xóa theo số thứ tự đã cũ:

```bash
sudo ufw delete allow in on enp0s8 proto tcp \
  from 192.168.56.11 to 192.168.56.10 port 2222 \
  comment 'M1 bastion SSH'
sudo ufw status numbered
```

Nếu rule đã tồn tại trước M1-09, không xóa rule của owner khác. Sau rollback, đối chiếu cấu hình hiệu lực, runtime rules, SSH trực tiếp và các service với bản trước. UFW có thể cập nhật file `*.old` khi thêm/xóa; xóa rule không tự bảo đảm mọi byte của thư mục `/etc/ufw` trở về digest M1-04. Chỉ phục hồi những file phụ đã xác định là do lượt triển khai này thay đổi từ backup tương ứng, không sửa lịch sử digest hoặc khôi phục cả thư mục đè lên thay đổi mới của người khác.

Trên host, dùng alias `lab-svc-direct` hoặc bỏ `ProxyJump` khỏi bản config cá nhân nếu ngừng demo. Không cần đổi khóa quản trị, cổng SSH hoặc phục hồi toàn bộ VM để gỡ riêng cấu hình M1-09.
