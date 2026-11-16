# Xử lý sự cố hạ tầng M1

Áp dụng cho Ubuntu 22.04 trên `lab-svc` (`192.168.56.10`) và `lab-bak` (`192.168.56.11`), SSH `2222`. Đọc [quy trình cài từ đầu](00-cai-dat-tu-dau.md) để biết bước đang thực hiện. Các lệnh Linux dưới đây chạy trên **đúng guest**; khi mất SSH, dùng console VirtualBox. Giữ phiên quản trị còn hoạt động trong lúc chẩn đoán.

## 1. Ghi nhận trước khi sửa

```bash
hostname
date -Is
cat /proc/sys/kernel/random/boot_id
ip -br address
ip route
systemctl --failed --no-pager
sudo journalctl -b -p err --no-pager -n 50
```

Ghi triệu chứng, thao tác gần nhất và output liên quan; giữ raw log ngoài Git, chỉ công bố phần đã lọc bí mật. Ghi riêng giờ host/guest nếu lệch, không tự đổi timestamp trong bằng chứng. Không restore snapshot trước khi lưu dữ liệu và thay đổi cần giữ; restore có thể lùi cả công việc của thành viên khác.

## 2. Sai IP, không ra NAT hoặc lỗi DNS

```bash
ip -br link
sudo netplan get
ip route get 1.1.1.1
resolvectl status
getent ahostsv4 archive.ubuntu.com
```

- Host-only `enp0s8`: `.10/24` trên `lab-svc`, `.11/24` trên `lab-bak`; Windows là `.1`. Hai VM phải gắn cùng Host-only adapter và bật cáp mạng.
- NAT `enp0s3` nhận DHCP và có default route; không đặt default route qua Host-only. Hai VM dùng NAT riêng nên cùng địa chỉ NAT không tự chứng minh xung đột IP.
- Có route nhưng không phân giải tên: kiểm tra DNS từ DHCP và `systemd-resolved` trước. Không ghi đè `/etc/resolv.conf` hoặc thêm DNS tùy ý để che cấu hình Netplan sai.
- Ping Windows không phản hồi chưa đủ kết luận mạng hỏng. Từ PowerShell thử `Test-NetConnection 192.168.56.10 -Port 2222`, rồi đối chiếu SSH/UFW; thay `.10` bằng `.11` khi cần.

Sửa mạng qua console theo [M1-01](../04-m1-checklist-ngay-dau.md), xem cấu hình gộp để phát hiện IP trùng trong nhiều file Netplan. Với clone chưa đổi định danh, giữ VM nguồn tắt cho đến khi hoàn tất đúng quy trình; không chạy lại script reset định danh trên VM đã bàn giao.

## 3. SSH trực tiếp hoặc ProxyJump thất bại

Trên console guest, kiểm tra theo thứ tự dịch vụ → socket → policy → firewall/ban:

```bash
sudo systemctl status ssh --no-pager
sudo /usr/sbin/sshd -t
sudo ss -ltnp
sudo journalctl -u ssh --since '-10 minutes' --no-pager
sudo ufw status numbered
sudo fail2ban-client status sshd
```

`sshd -t` phải đạt trước reload. Kiểm tra policy bằng `sshd -T -C` với user/IP thực tế theo [M1-05](../10-m1-05-gia-co-ssh.md); tên `99-hardening.conf` không đảm bảo giá trị của nó thắng fragment đọc trước. Không đổi cổng về `22`, bật lại password/root login hoặc tắt firewall chỉ vì client kết nối sai.

| Triệu chứng | Kiểm tra tiếp |
|---|---|
| `Permission denied (publickey)` | Đúng `admin`, private key, `IdentitiesOnly yes`; xem owner/mode home, `.ssh`, `authorized_keys` và journal. Không in nội dung khóa. |
| `REMOTE HOST IDENTIFICATION HAS CHANGED` | Đối chiếu fingerprint tại console đúng VM bằng `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub`. Chỉ sửa entry `[IP]:2222` trong đúng file known_hosts sau khi xác nhận lý do đổi; giữ `StrictHostKeyChecking yes`. |
| Timeout hoặc `Connection refused` | Đối chiếu IP, socket `2222`, UFW và fail2ban; refused khi không có listener không chứng minh firewall đang chặn. |
| `administratively prohibited` qua jump | Trên `lab-bak`, `admin` chỉ được forward tới **`192.168.56.10:2222`**. Đích khác bị từ chối là đúng policy. |
| Direct được nhưng jump timeout | Cả hai VM phải chạy; kiểm tra rule `.11 → .10:2222` trên `lab-svc`, alias/client config và ban IP `.11` tại đích. |

Trên PowerShell, dùng bản config riêng đã chuẩn bị theo [M1-09](../14-m1-09-bastion.md), điền đường dẫn thật và dùng dấu `/` trong cả `-F`, `IdentityFile`, `UserKnownHostsFile`:

```powershell
$labSsh = 'C:/Program Files/Git/usr/bin/ssh.exe'
$labSshConfig = 'D:/linux-project-vms/secrets/ssh_config'
& $labSsh -V
& $labSsh -F $labSshConfig -G lab-svc
& $labSsh -v -F $labSshConfig lab-svc-direct hostname
& $labSsh -v -F $labSshConfig lab-svc hostname
```

Lần nghiệm thu M1-09 dùng Git SSH `10.3p1`; Windows SSH `8.1p1` từng báo `WSASend 10053`/đóng kết nối, còn cùng cấu hình qua Git SSH đã đạt. Đây là quan sát của lab, chưa xác định nguyên nhân gốc. Chọn rõ executable và ghi phiên bản; không coi đổi client là cách sửa mọi timeout. ProxyJump không cần `ssh -A` hay chép private key vào guest.

## 4. UFW/SSH đang pending hoặc báo drift

```bash
sudo test ! -e /var/lib/notes-lab/ufw/pending && echo 'UFW: no pending'
sudo test ! -e /var/lib/notes-lab/ssh/pending && echo 'SSH: no pending'
sudo systemctl list-timers --all --no-pager 'notes-lab-ufw-rollback-*' 'notes-ssh-rollback-*'
```

Nếu không có dòng `no pending`, kiểm tra marker tương ứng và timer/backup đã được script in ra. Timer rollback M1-04/M1-05 chạy sau **5 phút**, là transient; **không reboot khi pending**. Chỉ confirm sau khi phiên SSH mới bằng khóa đã hoạt động và policy đúng. Nếu phiên mới thất bại, dùng console hoặc phiên còn sống để rollback đúng transaction. Từ gốc repo trên guest, chọn **một** lệnh đúng thành phần đang pending:

```bash
sudo bash security/firewall/ufw/apply.sh --role lab-svc --rollback
sudo bash security/ssh/apply.sh --role lab-svc --rollback
```

Đổi role thành `lab-bak` trên máy backup; nếu chỉ chép script riêng thì dùng đúng đường dẫn đã ghi khi apply. `--rollback` không hoàn tác tùy ý trạng thái đã confirm. Nếu báo lỗi, giữ nguyên marker và backup để đối chiếu theo [UFW](../09-m1-04-tuong-lua.md) hoặc [SSH](../10-m1-05-gia-co-ssh.md).

Sau M1-09, rule mới trên `lab-svc` làm digest M1-04 khác baseline **có chủ ý**. Không xóa `managed`, sửa `after.digest`/`runtime.digest`, chạy `ufw reset` hoặc chép file scaffold rỗng để ép script báo `NO CHANGE`. Kiểm tra delta và phục hồi riêng M1-09 theo [runbook bastion](../14-m1-09-bastion.md); thao tác xóa rule có thể đổi cả file `*.old`, không tự bảo đảm digest cũ khớp lại.

## 5. Host hoặc bastion bị fail2ban chặn

Vào console **VM đích**, đối chiếu IP thật trong jail và journal. Không thử sai khóa/mật khẩu liên tiếp để chẩn đoán. Qua ProxyJump, đích nhìn thấy nguồn `.11`, nên ban đó ảnh hưởng các phiên đi qua bastion.

```bash
sudo fail2ban-client status sshd
sudo journalctl -u fail2ban --since '-10 minutes' --no-pager
sudo nft list tables
```

Sau khi đã xử lý nguyên nhân xác thực và xác nhận đó là IP quản trị của lab, gỡ **đúng IP đang bị ban** qua console; ví dụ host `.1`:

```bash
sudo fail2ban-client set sshd unbanip 192.168.56.1
sudo fail2ban-client status sshd
```

Jail hiện dùng ngưỡng `3/600/3600` và bảng nftables riêng; `ufw status` không hiển thị đầy đủ ban. Không `nft flush ruleset` hoặc dừng toàn bộ fail2ban nếu có jail của owner khác. Xem [M1-06](../11-m1-06-fail2ban.md), rồi thử đúng một phiên mới bằng khóa hợp lệ.

## 6. `/srv` không mount hoặc báo sai UUID

```bash
lsblk -o NAME,PATH,SIZE,TYPE,FSTYPE,UUID,MOUNTPOINTS
sudo blkid
findmnt /srv/data
findmnt /srv/backup
sudo findmnt --verify --verbose
sudo journalctl -b -u srv-data.mount -u srv-backup.mount --no-pager
```

Đối chiếu UUID trong `/etc/fstab` với filesystem thật và attachment VDI của đúng VM. Trên `lab-bak`, `/srv/backups` là symlink tới `/srv/backup`. Không mount được có thể khiến dữ liệu ghi xuống đĩa OS dưới thư mục mount; dừng tác vụ ghi và kiểm tra trước khi mount che dữ liệu đó.

Không format, xóa signature hoặc chạy lại `--initialize-empty-disk` để chữa mount hỏng. Không `chmod -R 777`: mount root dự kiến `root:root 0755`, thư mục con thuộc trách nhiệm owner dịch vụ. Sửa đúng dòng fstab sau khi sao lưu, kiểm tra rồi xác minh lại sau reboot theo [M1-03](../08-m1-03-phan-vung-du-lieu.md); không mount thủ công trước phép đo tự mount sau boot.

## 7. Audit không có event hoặc điểm Lynis khác biên bản

```bash
sudo systemctl is-active auditd
sudo auditctl -s
sudo auditctl -l -k identity
sudo ausearch -k identity -ts recent -i
lynis show version
```

Rule `identity` dùng `-p wa`: ghi/ý định ghi và thuộc tính, **không theo dõi đọc**. Đọc file rồi không thấy event không chứng minh audit hỏng; không in `/etc/shadow` để demo. Kiểm tra `enabled`, bộ đếm `lost`, thời gian/PID rồi dùng probe có kiểm soát trong [M1-07](../12-m1-07-auditd.md). Không xóa toàn bộ rule bằng `auditctl -D`; nếu `enabled 2`, cần xử lý thay đổi cùng owner và cửa sổ reboot.

Điểm Lynis `69 → 70`, `254` test và warning `PKGS-7392` còn lại là kết quả **lịch sử M1-08**, không phải bảo đảm cho lượt scan hiện tại. Đối chiếu version/profile/package/thời điểm trước khi so điểm; không sửa report hoặc bỏ test để khớp số. Việc xử lý package cần xem gói cụ thể, cửa sổ cập nhật/reboot và scan mới theo [M1-08](../13-m1-08-lynis.md).

## 8. VM kẹt ở BIOS/iPXE và chuyển giao sự cố

Trong [M1-09](../evidence/01-system/2026-11-15-m1-09.md), một lượt reboot `lab-bak` kẹt ở firmware trước Linux; chưa xác định nguyên nhân gốc. Trước khi thao tác nguồn, xem console, trạng thái VM, boot order, attachment đĩa và `VBox.log`; phân biệt với Linux đang chạy nhưng mạng/SSH chưa lên. Nếu guest còn chạy, ưu tiên shutdown sạch. Không reset/poweroff mù khi hệ điều hành có thể đang ghi đĩa. Ghi rõ mọi phục hồi nguồn, rồi kiểm tra boot ID mới, mount, service và SSH; khởi động lạnh thành công không thay bằng chứng reboot bình thường.

Nếu lỗi thuộc web/TLS, app, DB/backup hoặc bộ công cụ vận hành, chuyển output đã lọc cùng nguồn/đích/cổng và thời điểm cho owner tương ứng M2/M3/M4/M5 theo [ownership](../06-file-ownership.md) và [contracts](../contracts.md). Không mở thêm `8000`, `5432`, `873` hay chạy smoke test toàn bộ ứng dụng để xử lý một lỗi hạ tầng chưa xác định.
