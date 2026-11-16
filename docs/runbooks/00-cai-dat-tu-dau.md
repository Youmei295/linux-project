# M1-10 — Cài đặt từ VM trắng và bàn giao hệ thống

Người phụ trách: **Nguyễn Ngọc Tuân (M1)**; reviewer: **M5**. Runbook này nối các bước M1-01–09 thành một quy trình có điểm kiểm tra, phục hồi và bàn giao. [Nội dung gửi M5 cập nhật README](../15-m1-10-ban-giao-readme.md), [biên bản kiểm tra M1-10](../evidence/01-system/2026-11-15-m1-10.md).

Đầu ra do M1 kiểm soát là **hai máy Ubuntu có mạng, lưu trữ và quản trị an toàn đang hoạt động**. Nginx, ứng dụng, PostgreSQL và backup ứng dụng có bước tích hợp ở mục 9, do M2–M5 chịu trách nhiệm. Chỉ kết luận toàn hệ thống chạy khi vượt qua các tiêu chí của bước đó; đăng nhập SSH được hoặc CI xanh chưa đủ.

## 1. Chọn đúng điểm bắt đầu

| Tình trạng | Đường đi |
|---|---|
| Máy host mới, chưa có hai VM | Làm tuần tự mục 2–8; mỗi bước phải đạt trước khi sang bước sau |
| Đã có cặp VM `bastion-ready` | Bật VM và làm mục 8; không chạy lại installer, reset identity hoặc khởi tạo đĩa |
| Đang dở một mốc | Đọc trạng thái/backup của mốc đó và [troubleshooting](04-xu-ly-su-co.md); không xóa marker để ép chạy tiếp |
| Cần ứng dụng đầy đủ | Sau khi nền M1 đạt, thực hiện bàn giao và các gate ở mục 9 |

Mỗi lệnh dưới có nơi chạy: **host Windows/PowerShell**, **guest Ubuntu/admin** hoặc **guest qua sudo**. Thực hiện lần lượt từng VM. `lab-svc=.10`, `lab-bak=.11`; host quản trị `.1`, cùng subnet `192.168.56.0/24`. SSH là **2222 ngay từ autoinstall**, không có bước chuyển từ 22 sang 2222 trong luồng này.

Các giá trị UUID VM, serial đĩa, UUID filesystem và fingerprint phải lấy từ máy đang dựng. Không chép các định danh trong evidence cũ sang một bản cài mới. Các snapshot cũ là checkpoint của lần triển khai đã ghi nhận, không phải một bản backup độc lập khỏi ổ D.

## 2. Host, ISO và nguồn triển khai

Chuẩn bị VirtualBox, Git/OpenSSH và PowerShell 5.1 trở lên; Ubuntu Server **22.04.5 amd64**. Script `New-LabVM.ps1` kiểm tra SHA-256 của đúng ISO này, không nhận tùy ý ISO khác. Host cần Internet cho cài gói và dung lượng cho hai VDI OS 20 GiB, hai VDI dữ liệu 12 GiB cùng snapshot. VDI cấp phát động vẫn tăng dung lượng thực khi sử dụng.

- Dùng `D:\linux-project` cho Git; VM, khóa và log riêng ở `D:\linux-project-vms`.
- Có private key Ed25519, public key `.pub` và file mật khẩu local của `admin` ngoài Git, ACL chỉ cấp người vận hành/SYSTEM. Password local dùng cho console/sudo; không dán vào command line, tài liệu hoặc transcript.
- Adapter Host-only có địa chỉ host `192.168.56.1/24`; tắt DHCP hoặc loại `.10/.11` khỏi pool. Kiểm tra cả thiết bị đang tắt để tránh trùng IP; ping không phản hồi chưa chứng minh IP trống.
- Tên `lab-svc`, `lab-bak` và thư mục đích phải chưa tồn tại nếu tạo mới. Không thay VM cũ của người dùng.
- Ghi commit nguồn đã chọn. Giữ nguyên cấu trúc repo khi chép vào guest để các script tìm đúng asset bên cạnh; không dùng helper riêng trong thư mục tools ngoài Git để dựng lại.

Trên PowerShell, từ gốc repo:

```powershell
$VBoxManage = 'C:/Program Files/Oracle/VirtualBox/VBoxManage.exe'
$labSsh = 'C:/Program Files/Git/usr/bin/ssh.exe'
$labScp = 'C:/Program Files/Git/usr/bin/scp.exe'
$labPrivate = 'D:/linux-project-vms/secrets'
git status --short
git rev-parse HEAD
& $VBoxManage list vms
& $VBoxManage list hostonlyifs
& $labSsh -V
```

Chỉ đóng gói sau khi các file nguồn cần thiết đã commit; `git archive HEAD` không chứa thay đổi chưa commit. Chọn commit đã được nhóm review, có đủ asset M1-09; nếu dùng PR phụ thuộc chưa merge, ghi rõ ref và trạng thái review trong biên bản.

## 3. Cài Ubuntu và hoàn tất M1-01

Luồng chính dưới đây **cài ISO độc lập từng VM mới**, dùng cùng script đã hỗ trợ cả hai role. Lần dựng lịch sử dùng ISO cho service rồi clone sang backup; cách clone và reset định danh nằm tại [M1-01, mục 3](../04-m1-checklist-ngay-dau.md#3-tạo-lab-bak-từ-đĩa-nguồn-đã-tắt). Chỉ chọn một luồng. Không clone một VM đã có dữ liệu người khác rồi chạy reset như một bước cập nhật.

Trên host, chọn role `lab-svc`; lặp lại toàn bộ cho `lab-bak` sau khi máy đầu đã cài xong:

```powershell
$vmRole = 'lab-svc'
$vmOptions = @{
    Name = $vmRole
    IsoPath = "$env:USERPROFILE/Downloads/ubuntu-22.04.5-live-server-amd64.iso"
    SshPublicKeyPath = "$labPrivate/id_ed25519.pub"
    PasswordFile = "$labPrivate/admin-password.txt"
    VmRoot = 'D:/linux-project-vms'
}
.\infra\vm\New-LabVM.ps1 @vmOptions -CheckOnly
```

Sau khi kiểm tra đầu vào đạt, tạo và boot installer:

```powershell
.\infra\vm\New-LabVM.ps1 @vmOptions
& $VBoxManage startvm $vmRole --type headless
```

Installer tạo `admin`, cấu hình SSH public key/port 2222, hai NIC và tự poweroff khi hoàn tất. Kiểm tra VM đã tắt sạch trước khi tháo ISO và giảm RAM vận hành nền:

```powershell
& $VBoxManage showvminfo $vmRole --machinereadable
# Chỉ tiếp tục khi VMState="poweroff" và cài đặt đã hoàn tất.
& $VBoxManage storageattach $vmRole --storagectl SATA --port 1 --device 0 --type dvddrive --medium emptydrive
& $VBoxManage modifyvm $vmRole --boot1 disk --boot2 none --memory 1024
& $VBoxManage startvm $vmRole --type headless
```

Mỗi VM có 1 vCPU; 2048 MiB khi cài và 1024 MiB cho nền M1. Đây chưa phải sizing cho tải app/DB. Không ghi raw output `VBoxManage unattended install`: có thể lộ password; wrapper trong repo đã chặn output này.

Tại **console đúng guest**, đợi cloud-init và lấy fingerprint:

```bash
cloud-init status --wait
hostnamectl
ip -br addr
ip route
getent hosts archive.ubuntu.com
cat /etc/machine-id
sudo ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub
cat /var/lib/cloud/data/instance-id
sudo sshd -t
```

Host-only dùng `enp0s8` với đúng `.10/24` hoặc `.11/24`, không có default gateway/DNS riêng; NAT `enp0s3` dùng DHCP/default route. Nếu cài thủ công, làm bước chuẩn hóa mạng qua console tại [M1-01, mục 4](../04-m1-checklist-ngay-dau.md#4-áp-dụng-mạng-và-hostname-trong-guest). Luồng này yêu cầu đúng hai tên NIC trên: dù `00-base.sh` nhận tên khác, manager UFW/SSH M1-04/05 hiện kiểm tra cố định `enp0s8`; cần phối hợp sửa manager và kiểm thử trước khi dùng tên khác. `00-base.sh` không tạo tài khoản hoặc cấu hình SSH.

Trên host, đặt IP đúng VM. Lần đầu dùng `ask` và **chỉ chấp nhận khi fingerprint khớp console**; các lần sau dùng `yes`. Chỉ định Ed25519 để đối chiếu đúng loại key vừa đọc:

```powershell
$vmIp = '192.168.56.10'
$sshOptions = @('-i', "$labPrivate/id_ed25519", '-p', '2222',
    '-o', 'IdentitiesOnly=yes', '-o', 'IdentityAgent=none',
    '-o', 'ForwardAgent=no', '-o', 'HostKeyAlgorithms=ssh-ed25519',
    '-o', "UserKnownHostsFile=$labPrivate/known_hosts")
& $labSsh @sshOptions -o StrictHostKeyChecking=ask "admin@$vmIp" hostname
& $labSsh @sshOptions -o StrictHostKeyChecking=yes -o BatchMode=yes "admin@$vmIp" hostname
```

Hai VM cần MAC, machine-id, SSH host key và VDI UUID riêng. Hai cài độc lập có thể cùng cloud-init datasource `None`/instance ID chung do datasource, không tự kết luận đó là clone lỗi; luồng clone phải reset theo tài liệu riêng. Sau kiểm tra boot đĩa, SSH và mạng cả hai máy, shutdown sạch và tạo checkpoint `base-clean` theo mục 10. Sau checkpoint, bật lại VM đích và đợi SSH sẵn sàng trước bước chép nguồn.

### Chép nguồn vào guest

Trên host, tạo archive mới **một lần** ngoài repo cho cả hai VM:

```powershell
$sourceCommit = (git rev-parse HEAD).Trim()
$sourceArchive = "D:/linux-project-vms/source-$sourceCommit.tar"
if (Test-Path -LiteralPath $sourceArchive) { throw 'Archive đã tồn tại; đối chiếu trước khi dùng lại.' }
git archive --format=tar --output=$sourceArchive HEAD
if ($LASTEXITCODE -ne 0) { throw 'Không tạo được archive.' }
Get-FileHash -Algorithm SHA256 -LiteralPath $sourceArchive
```

Với **từng VM đã boot xong**, đặt lại `$vmIp` đúng `.10`/`.11` rồi dùng lại archive trên. Chỉ chép public key, không chép thư mục secrets:

```powershell
& $labScp -i "$labPrivate/id_ed25519" -P 2222 -o IdentitiesOnly=yes -o BatchMode=yes -o StrictHostKeyChecking=yes -o "UserKnownHostsFile=$labPrivate/known_hosts" $sourceArchive "$labPrivate/id_ed25519.pub" "admin@${vmIp}:/home/admin/"
```

Trong guest, thay `COMMIT_THUC_TE` bằng commit vừa ghi. Dùng thư mục mới, dừng nếu đã tồn tại; archive có tên và checksum đối chiếu được với host:

```bash
source_commit=COMMIT_THUC_TE
archive="$HOME/source-$source_commit.tar"
source_dir="$HOME/linux-project-$source_commit"
sha256sum "$archive"
```

Chỉ giải nén sau khi SHA-256 khớp giá trị trên host. Nếu thư mục nguồn đã có hoặc là symlink, dừng để kiểm tra:

```bash
if ! { test -f "$archive" && test ! -e "$source_dir" && test ! -L "$source_dir" &&
  mkdir -m 0700 "$source_dir" && tar -xf "$archive" -C "$source_dir"; }; then
  echo 'Không giải nén được vào thư mục mới; dừng và kiểm tra.' >&2
  exit 1
fi
cd "$source_dir" || exit 1
```

Các lệnh cài tiếp theo chạy từ **gốc nguồn trong guest**. Lặp lại chép nguồn cho VM còn lại. Archive và source không chứa `.git`, credential hoặc output của host.

## 4. Tài khoản quản trị và dữ liệu — M1-02/03

`01-users-sudo.sh` chuẩn hóa **user đã có**, không tạo user hoặc đặt password. `admin` cần password local dùng được, home riêng, shell tương tác. Dùng file public key đã chép:

```bash
sudo bash infra/bootstrap/01-users-sudo.sh --user admin \
  --public-key-file /home/admin/id_ed25519.pub --dry-run
sudo bash infra/bootstrap/01-users-sudo.sh --user admin \
  --public-key-file /home/admin/id_ed25519.pub
```

Không có cờ `--apply` ở script này. Mở SSH mới, xác nhận `id -u` khác 0, `sudo -k; sudo -n true` bị từ chối, rồi `sudo -v` với password local thành công. Đối chiếu `visudo -c`, quyền `.ssh`/authorized_keys; không in nội dung khóa. Xem [M1-02](../07-m1-02-tai-khoan-quan-tri.md), checkpoint `admin-ready`.

Tắt sạch từng guest. Trên host lấy **UUID VM mới** từ `showvminfo`, không dùng UUID trong evidence lịch sử:

```powershell
& $VBoxManage showvminfo $vmRole --machinereadable
$expectedVmId = 'THAY_BANG_UUID_VM_VUA_DOC'
.\infra\vm\Add-LabDataDisk.ps1 -Name $vmRole -ExpectedVmId $expectedVmId -CheckOnly
# Khi đúng VM, đường dẫn mới và SATA port 2 trống:
.\infra\vm\Add-LabDataDisk.ps1 -Name $vmRole -ExpectedVmId $expectedVmId
& $VBoxManage startvm $vmRole --type headless
```

VDI mới là 12 GiB (`12884901888` byte), không thay đĩa OS. Trong guest, cài công cụ cần cho image minimized và nhận diện đĩa:

```bash
sudo apt-get update
sudo apt-get install --no-install-recommends fdisk e2fsprogs util-linux udev python3
lsblk -o NAME,PATH,SIZE,TYPE,FSTYPE,MOUNTPOINTS,SERIAL
findmnt /
ls -l /dev/disk/by-id/
sudo udevadm info --query=property --name=/dev/sdb
sudo blockdev --getsize64 /dev/sdb
```

`/dev/sdb` chỉ là ví dụ: đối chiếu OS disk, serial đầy đủ `ID_SERIAL` và đường dẫn by-id của **đĩa mới trống**. Không chọn theo tên `/dev/sdb` đơn thuần. Điền lệnh riêng cho từng VM:

```bash
sudo bash infra/bootstrap/02-disk-mount.sh \
  --disk /dev/disk/by-id/ata-VBOX_HARDDISK_THAY_ID_THAT \
  --expected-serial VBOX_HARDDISK_THAY_ID_THAT \
  --expected-bytes 12884901888 --initialize-empty-disk --dry-run
```

Trên `lab-bak`, thêm `--backup-alias`. Chỉ bỏ `--dry-run` sau khi xác nhận đúng đĩa trống; `--initialize-empty-disk` cho phép partition/format. Không có cờ `--apply`. Script chia ext4 4 GiB/8 GiB, lưu fstab bằng UUID; nếu có dữ liệu/signature khác thì dừng, không dùng wipefs/mkfs để vượt guard.

Làm [M1-03, mục 3–5](../08-m1-03-phan-vung-du-lieu.md#3-áp-dụng-script): kiểm tra UUID/mount, quyền root `0755`, alias `/srv/backups` trên backup; tạo placeholder `notes` chỉ khi chưa tồn tại. Chạy lại đúng đĩa/serial phải giữ dữ liệu, reboot rồi kiểm tra mount/proof không mount thủ công để che lỗi. Checkpoint `data-ready`. M4 còn phải cấp user/key và quyền thư mục backup, chưa có rsync ứng dụng ở bước này.

## 5. Firewall và SSH — M1-04/05

Giữ console, một phiên SSH đang mở và khả năng mở **phiên mới**. Kiểm tra hostname trước khi chọn role. Trên mỗi guest, từ gốc nguồn:

```bash
role=$(hostname -s)
case "$role" in lab-svc|lab-bak) ;; *) echo 'Sai VM'; exit 1 ;; esac
sudo apt-get update
sudo apt-get install --no-install-recommends ufw iptables python3
sudo ufw status verbose
sudo sshd -t
sudo bash security/firewall/ufw/apply.sh --role "$role" --dry-run
sudo bash security/firewall/ufw/apply.sh --role "$role" --apply
```

Đây là lần cài mới với UFW chưa được quản lý, inactive và cấu hình vendor đúng. Nếu đã active/rules khác hoặc script báo drift, kiểm tra theo [M1-04](../09-m1-04-tuong-lua.md), không reset firewall. Sau apply, mở SSH mới từ host `.1` vào port 2222, kiểm tra rule đúng role rồi **confirm trong 5 phút** từ phiên mới:

```bash
sudo bash security/firewall/ufw/apply.sh --role "$(hostname -s)" --confirm
```

Nếu dùng phiên mới, `cd` về đúng gốc nguồn trước khi gọi script. Timer rollback là transient; không reboot/shutdown khi `/var/lib/notes-lab/ufw/pending` còn tồn tại. Rollback qua console bằng cùng script với `--rollback` và đúng role. Sau confirm làm phép thử mạng thật ở M1-04: listener tạm chứng minh đường TCP, không chứng minh web đã cài. Reboot/nghiệm thu rồi checkpoint `firewall-ready`.

Tiếp tục SSH, giữ nguyên cây script/asset:

```bash
sudo bash security/ssh/apply.sh --role "$(hostname -s)" --dry-run
sudo bash security/ssh/apply.sh --role "$(hostname -s)" --apply
```

Script dựng full candidate trước reload. Mở SSH admin mới, thử sudo rồi confirm trong 5 phút:

```bash
sudo bash security/ssh/apply.sh --role "$(hostname -s)" --confirm
```

Xác nhận không còn pending ở `/var/lib/notes-lab/ssh/pending`; làm [M1-05](../10-m1-05-gia-co-ssh.md), gồm policy hiệu lực, key-only, root/agent forwarding tắt, `MaxAuthTries=3`, `LoginGraceTime=30`, reboot và checkpoint `ssh-ready`. Port vẫn 2222; không thêm `AllowUsers admin` chặn tài khoản backup của M4 sau này.

## 6. Fail2ban, auditd và Lynis — M1-06/07/08

Làm lần lượt trên từng guest; mỗi tài liệu liên kết là phần bắt buộc của quy trình, gồm cả kiểm thử/cleanup và phục hồi:

| Mốc | Thực hiện | Gate trước khi tiếp tục |
|---|---|---|
| [M1-06](../11-m1-06-fail2ban.md) | Mask fail2ban trước cài mới; cài `fail2ban python3-systemd nftables`, validate candidate, cài jail rồi unmask/enable | Jail systemd, `3/600/3600`, action nftables riêng, admin key hoạt động; demo ban thật có timer cleanup, không còn user/ban/config thử; reboot đạt |
| [M1-07](../12-m1-07-auditd.md) | Cài auditd, kiểm tra rule cũ, backup, install `10-identity.rules` mode 0640, `augenrules --load` | Hai watch `wa` có hiệu lực, probe thật không đổi nội dung/mode/owner/size, `lost` không tăng; sau reboot không load lại để che lỗi |
| [M1-08](../13-m1-08-lynis.md) | Cài Lynis, dừng timer tự scan, đo baseline trước; apply ba mục, phiên mới/reboot rồi scan after cùng profile | Lưu hai report/version/package/profile thực, đối chiếu ba finding, giữ cảnh báo còn lại; kiểm tra umask/core/banner và cấu hình các mốc trước |

Không thay thử nghiệm fail2ban bằng log giả hoặc bật password SSH toàn cục. Sau khi fail2ban hoạt động, các lượt thử khóa sai có thể ban IP host; thực hiện qua quy trình có console và cleanup của M1-06. Không chạy `nft flush ruleset`, không bật `nftables.service` để nạp ruleset khác đè UFW.

Audit `wa` là write-intent và attribute, **không theo dõi mọi lần đọc**. Dùng probe trong M1-07, không `cat /etc/shadow` để demo. Raw audit/Lynis log giữ riêng cho root ngoài Git.

`security/lynis/apply.sh` không nhận `--dry-run` hoặc `--rollback`; rollback thủ công từ đúng backup đã in. Không scan lại vào baseline/after cũ. Điểm lịch sử `69 → 70` không phải mức chắc chắn của bản cài mới; package tự cập nhật có thể làm kết quả khác. Ghi delta thực, không sửa baseline hoặc tắt cập nhật chỉ để số liệu trùng.

Checkpoint lần lượt: `fail2ban-ready`, `auditd-ready`, `lynis-ready`. Giới hạn core áp dụng phiên mới qua PAM; không tuyên bố vô hiệu hóa toàn bộ cơ chế dump Apport. Umask không tự sửa quyền file cũ.

## 7. Sơ đồ và bastion tùy chọn — M1-09

Theo [runbook M1-09](../14-m1-09-bastion.md) và [kiến trúc](../architecture.md):

1. Chỉ trên **lab-bak**, validate full candidate có `90-bastion-admin.conf`, đối chiếu context admin/backup/root rồi install/reload. Admin chỉ TCP local forwarding tới `.10:2222`, không remote TCP listener.
2. Trên **lab-svc**, thêm đúng một rule `.11 → .10:2222` vào `enp0s8`, giữ rule host/web/backup và IPv6 còn lại.
3. Trên host, copy mẫu `infra/inventory/ssh_config.example` ra ngoài repo, điền key và known_hosts đã xác minh. Git SSH dùng đường dẫn `D:/...` cho `-F`, không dùng dấu `\`.
4. Thử direct cả hai VM, ProxyJump với nguồn `.11` tại đích, đích ngoài allowlist bị từ chối, không forward agent. Rollback riêng rule/fragment, kiểm tra rồi áp dụng lại; reboot/nghiệm thu và checkpoint `bastion-ready`.

Chỉ bỏ bước này khi quyết định không dùng bastion; ghi rõ phạm vi và không dùng bảng nghiệm thu M1-09 để đánh dấu thay. Cặp VM hiện có đã chọn triển khai bước này.

Sau M1-09, script UFW M1-04 sẽ từ chối vì digest nền khác rule mới có chủ ý. **Không chạy vòng lặp tất cả script bootstrap để “cập nhật” máy đã hoàn tất**; giữ marker/digest lịch sử, kiểm tra delta hiện tại. `admin` có shell/sudo và host vẫn SSH trực tiếp: bastion này là đường truy cập học/demo, không tạo vùng mạng cô lập bắt buộc.

## 8. Nghiệm thu nền đang chạy

Phần này có thể chạy trên cặp VM hiện có, **không cài gói, format hoặc apply lại policy**. Các kiểm tra sau dành cho baseline M1 có bastion; nếu owner khác đã thêm dịch vụ/rule, đối chiếu thay đổi trước khi kết luận sai.

Trên host, bật hai VM đã tắt, dùng đúng client config ngoài repo theo M1-09:

```powershell
& $VBoxManage startvm lab-svc --type headless
& $VBoxManage startvm lab-bak --type headless
$labSshConfig = 'D:/linux-project-vms/tools/m109-ssh.conf'
& $labSsh -F $labSshConfig lab-svc-direct 'hostname; id -u; printenv SSH_CONNECTION'
& $labSsh -F $labSshConfig lab-bak 'hostname; id -u; printenv SSH_CONNECTION'
& $labSsh -F $labSshConfig lab-svc 'hostname; id -u; printenv SSH_CONNECTION'
```

Đường dẫn config trên là file của máy lab hiện tại; bản cài mới dùng file riêng đã tạo ở mục 7. Nếu VM đã chạy thì không cần `startvm`. Đợi boot hoàn tất; timeout trước khi SSH sẵn sàng không được tính là PASS. Ba phiên phải trả UID non-root, hai direct có nguồn `.1`, qua jump có nguồn `.11`; server port 2222. Giữ `StrictHostKeyChecking yes` và không `-A`.

Trong **phiên admin mới, login shell**, chạy block sau (lệnh sudo cuối dự kiến bị từ chối):

<!-- m110-session-check -->
```bash
set -euo pipefail
hostname
date -Is
test "$(id -u)" -ne 0
test "$(umask)" = 0027
test "$(ulimit -Sc)" = 0
test "$(ulimit -Hc)" = 0
test -z "${SSH_AUTH_SOCK:-}"
sudo -k
if sudo -n true; then
  echo 'FAIL: sudo không yêu cầu mật khẩu'; exit 1
fi
echo 'PASS: admin non-root, umask/core, không forward agent, sudo cần mật khẩu'
```

Từ cùng phiên, `sudo -v` với mật khẩu local phải thành công. Tiếp theo dùng `sudo bash` để vào shell root và chạy block kiểm tra đọc trạng thái; thoát shell root sau khi xong:

<!-- m110-root-check -->
```bash
set -euo pipefail
test "$(id -u)" = 0
role=$(hostname -s)
case "$role" in
  lab-svc) address=192.168.56.10 ;;
  lab-bak) address=192.168.56.11 ;;
  *) echo 'Sai hostname'; exit 1 ;;
esac
hostname
date -Is
cat /proc/sys/kernel/random/boot_id
test "$(systemctl is-system-running)" = running
test ! -e /var/lib/notes-lab/ufw/pending
test ! -e /var/lib/notes-lab/ssh/pending
sshd -t
effective=$(sshd -T -C "user=admin,addr=192.168.56.1,host=windows,laddr=$address,lport=2222")
test "$(awk '$1=="port" {print $2}' <<< "$effective")" = 2222
for expected in 'port 2222' 'permitrootlogin no' 'passwordauthentication no' \
  'kbdinteractiveauthentication no' 'authenticationmethods publickey' \
  'allowagentforwarding no' 'maxauthtries 3' 'logingracetime 30'; do
  grep -Fx -- "$expected" <<< "$effective"
done
if [[ $role == lab-bak ]]; then
  for expected in 'allowtcpforwarding local' 'permitopen 192.168.56.10:2222' 'permitlisten none'; do
    grep -Fx -- "$expected" <<< "$effective"
  done
  stat -c '%a %U:%G %n' /etc/ssh/sshd_config.d/90-bastion-admin.conf
  test "$(readlink -f /srv/backups)" = /srv/backup
else
  test ! -e /etc/ssh/sshd_config.d/90-bastion-admin.conf
fi
for unit in ssh ufw fail2ban auditd; do
  systemctl is-active "$unit"
  systemctl is-enabled "$unit"
done
ufw status verbose
ufw show added
fail2ban-client -t
test "$(fail2ban-client get sshd maxretry)" = 3
test "$(fail2ban-client get sshd findtime)" = 600
test "$(fail2ban-client get sshd bantime)" = 3600
test -z "$(fail2ban-client get sshd banip)"
auditctl -l | grep -Fx -- '-w /etc/passwd -p wa -k identity'
auditctl -l | grep -Fx -- '-w /etc/shadow -p wa -k identity'
test "$(auditctl -s | awk '$1=="enabled" {print $2}')" = 1
test "$(auditctl -s | awk '$1=="lost" {print $2}')" = 0
for target in /srv/data /srv/backup; do
  test "$(findmnt -rn -M "$target" -o FSTYPE)" = ext4
  findmnt -rn -M "$target" -o TARGET,SOURCE,FSTYPE,UUID
  stat -c '%a %U:%G %n' "$target"
done
visudo -c
test -z "$(systemctl --failed --no-legend --no-pager)"
echo 'PASS: policy SSH, services, jail, audit rules, mounts và sudoers'
```

Đọc UFW output theo bảng dưới, đối chiếu UUID với fstab/evidence riêng của máy; dòng PASS không tự kiểm tra mọi rule/UUID. Cổng không có listener không chứng minh firewall chặn, và audit rule hiện diện chưa thay thế probe sự kiện thật của M1-07.

| VM | Inbound được phép trên `enp0s8` | Mặc định |
|---|---|---|
| `lab-svc` | `.1 → .10:2222`; `.0/24 → .10:80,443`; `.11 → .10:2222` sau M1-09 | Deny incoming, allow outgoing, không route |
| `lab-bak` | `.1 → .11:2222`; `.10 → .11:2222` | Như trên; không mở web |

Thử policy TCP forwarding bằng khóa hợp lệ: `-W 192.168.56.10:22 lab-bak` phải báo `administratively prohibited`, không chỉ timeout. Không thử password sai khi chưa chuẩn bị demo fail2ban. Ghi hostname, thời gian guest/host, boot ID, kết quả và exit code; đồng hồ có thể lệch sau host sleep. Với bản cài mới, reboot từng máy rồi lặp lại kiểm tra từ phiên mới, không apply trước để che lỗi lưu bền.

## 9. Từ nền M1 đến ứng dụng đầy đủ

Thông số lấy từ [contracts](../contracts.md). Đây là **gate bàn giao**, chưa phải kết quả E2E của hai VM M1. Runbook các owner hiện cần được hoàn thiện cùng phần triển khai; không dùng tên file có sẵn nhưng rỗng làm bằng chứng đã có hướng dẫn.

| Thứ tự / owner | Đầu vào và việc cần hoàn tất | Điều kiện nghiệm thu trước khi nói hệ thống chạy |
|---|---|---|
| M4: DB | PostgreSQL trên `lab-svc`, DB `notesdb`, role `notes_app` quyền tối thiểu, bảng `notes(id, title, body, created_at)`; secret ngoài Git | Chỉ listen `127.0.0.1:5432`, kết nối bằng role ứng dụng, migrate/đọc/ghi thật |
| M3: app | Node.js/Express, user/group `app`, source/dependency, `/opt/notes-app/current`, env `/etc/notes-app/app.env` `0640 root:app`, unit `notes-app` | `systemctl` active/enabled, chỉ listen `127.0.0.1:8000`, `/healthz` và API đọc/ghi DB thật qua restart; stub không đủ |
| M2: web/TLS | Nginx, `app.lab`/`status.lab`, cert/key, mapping tên trên client, cổng 80/443 đã mở | `nginx -t`, 2 vhost, redirect HTTPS, TLS/headers và proxy tới app; placeholder chỉ chứng minh web |
| M4: backup/restore | Kiểm tra tài khoản hệ thống `backup` có sẵn trước khi cấp riêng; key service→backup, quyền `/srv/backups/notes`, SSH2222, timer02:00/retention7ngày | Backup chứa dữ liệu, rsync sang VM2, restore độc lập và checksum/API dữ liệu đạt; TCP banner chưa đủ |
| M5: tích hợp/vận hành | Review README/deploy manifest, triển khai theo dependency, health-check/alert/rollback và runbook demo | Smoke/E2E, restart/reboot, tình huống lỗi và phục hồi có bằng chứng |

Không mở 8000/5432/873 ra Host-only để làm phép thử đạt. `ops/bin/deploy.sh` không thay việc tạo user, cài runtime/DB, chuẩn bị secret hoặc schema. Có thể xem kế hoạch bằng `bash ops/bin/deploy.sh --dry-run`; chỉ deploy thật khi owner đã chốt đầu vào và rollback. Theo dõi [triển khai M5](01-trien-khai.md), [backup/restore M4](02-sao-luu-khoi-phuc.md) và [demo M5](03-demo.md); tại thời điểm soạn M1-10 ba file này còn rỗng.

Mã app/web có thể đã vào nhánh tích hợp nhưng chưa được cài vào hai VM này. Không đổi nội dung repo của owner khác để che thiếu nghiệm thu. Bàn giao M5 qua [đoạn README đề xuất](../15-m1-10-ban-giao-readme.md) và PR M1-10; owner review trước khi cập nhật tài liệu chung.

## 10. Checkpoint, phục hồi và hồ sơ bàn giao

Sau mỗi mốc đã đạt: ghi boot ID/kết quả, trong guest chạy `sudo systemctl poweroff`; trên host xác nhận `VMState="poweroff"` rồi tạo snapshot mới với tên đúng mốc. Không snapshot trong lúc có pending transaction hoặc ghi nhận saved state như shutdown sạch:

```powershell
& $VBoxManage showvminfo $vmRole --machinereadable
$checkpoint = 'bastion-ready' # Chọn mốc vừa nghiệm thu, không ghi đè tên đã có.
& $VBoxManage snapshot $vmRole list --machinereadable
# Chỉ chạy sau khi đã xác nhận poweroff và checkpoint mới chưa tồn tại:
& $VBoxManage snapshot $vmRole take $checkpoint --description 'Ghi mốc, commit và ngày kiểm tra thực tế'
```

Chuỗi M1: `base-clean` → `admin-ready` → `data-ready` → `firewall-ready` → `ssh-ready` → `fail2ban-ready` → `auditd-ready` → `lynis-ready` → `bastion-ready`. M1-10 là runbook, không tạo snapshot mới chỉ vì viết tài liệu.

**Trước khi làm mốc tiếp theo**, bật lại VM bằng `startvm`, đợi boot/SSH, mở phiên admin mới rồi `cd` về `/home/admin/linux-project-COMMIT_THUC_TE`. Biến shell từ phiên trước không tự tồn tại ở phiên mới; đặt lại role/IP/đường dẫn theo bước đang thực hiện. Sau checkpoint cuối, có thể giữ VM tắt khi chưa cần bàn giao chạy thử.

Khôi phục đúng phần thay đổi trước, theo runbook của mốc: tài khoản/đĩa không dùng cùng cơ chế với timer UFW/SSH; Lynis phục hồi file riêng; bastion gỡ đúng rule/fragment. Restore toàn bộ snapshot có thể làm mất dữ liệu và thay đổi mới của M2–M5, nên phải sao lưu phần cần giữ và thống nhất phạm vi trước. Xem [xử lý sự cố](04-xu-ly-su-co.md).

Hồ sơ bàn giao gồm commit nguồn, IP/NIC/port, tên VM và UUID hiện tại, mount/UUID filesystem, snapshot/UUID/thời gian, kết quả từng gate, backup config riêng và việc còn chờ owner. Credential trao đổi qua kênh riêng, không gửi vào PR. Chỉ commit ảnh/log đã rà soát; giữ private key, password/hash, env, VDI/OVA, raw report và helper vận hành ngoài Git. [M1-10 evidence](../evidence/01-system/2026-11-15-m1-10.md) tách rõ kiểm tra tài liệu/VM hiện có với lần dựng ISO mới chưa thực hiện.
