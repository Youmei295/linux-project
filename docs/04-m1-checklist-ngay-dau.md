# 04 — M1-01: dựng hai VM nền

Người phụ trách: **Nguyễn Ngọc Tuân (M1)**. Đầu ra của mục này là hai VM Ubuntu Server 22.04.5 LTS có hostname, NAT + Host-only, IP tĩnh và snapshot `base-clean` sau kiểm tra. Xem [kiến trúc](architecture.md) và [phân công M1-01](01-phan-cong-thanh-vien.md).

## 1. Trạng thái nghiệm thu

Đã kiểm tra ngày **12/11/2026**, xem [biên bản và UUID snapshot](evidence/01-system/2026-11-12-m1-01.md). Hai VM đang tắt sạch. Ping từ guest tới Windows chưa có phản hồi; truy cập SSH từ Windows và ping/TCP giữa hai VM đã đạt.

| Hạng mục | `lab-svc` | `lab-bak` |
|---|---|---|
| Ubuntu boot từ VDI sau tháo ISO | Đạt | Đạt |
| Hostname đúng | Đạt | Đạt |
| Host-only `.10` / `.11` đúng sau reboot | Đạt | Đạt |
| Đĩa, MAC, machine-id, SSH host key, cloud-init instance ID riêng | Đạt | Đạt |
| NAT có default route và phân giải DNS | Đạt | Đạt |
| SSH từ host; ping/TCP tới VM còn lại | Đạt | Đạt |
| Snapshot `base-clean` tồn tại | Đạt | Đạt |

## 2. Chuẩn bị trên Windows

- [x] Kiểm tra VirtualBox chạy được; ghi phiên bản và danh sách VM hiện có.
- [x] Dùng ISO `ubuntu-22.04.5-live-server-amd64.iso`; đối chiếu SHA-256 với bản công bố của Ubuntu trước khi cài.
- [x] Kiểm tra dung lượng trống trên ổ D và bộ nhớ trống trước khi khởi động VM.
- [x] Dùng thư mục VM ngoài repo `D:\linux-project-vms`.
- [x] Kiểm tra tên `lab-svc`, `lab-bak` chưa trùng VM khác; không ghi đè hoặc xóa VM có sẵn.
- [x] Chọn một adapter Host-only có host IP `192.168.56.1/24`; xác nhận `.10` và `.11` không xung đột.
- [x] Tắt DHCP Host-only hoặc bảo đảm dải DHCP không cấp `.10` và `.11`.

Cấu hình cho mỗi VM: 1 vCPU, RAM nền 1024 MiB, VDI cấp phát động 20 GiB, Adapter 1 NAT, Adapter 2 Host-only. `lab-svc` dùng 2048 MiB RAM khi cài Ubuntu Server minimized từ ISO. Luồng triển khai lần này tạo `lab-bak` bằng clone đầy đủ đĩa nguồn đã tắt, tránh cài và cập nhật Ubuntu lần thứ hai.

### Tạo VM bằng PowerShell

Chuẩn bị khóa SSH Ed25519 và file chứa mật khẩu admin ngoài repo, giới hạn ACL cho tài khoản Windows của người vận hành. Không đưa các giá trị này vào Git hoặc log. Trên máy đang triển khai, các file nằm ở `D:\linux-project-vms\secrets`.

Từ thư mục repo, chạy để tạo `lab-svc`; `-CheckOnly` chỉ kiểm tra đầu vào. Script kiểm tra SHA-256 ISO, IP có phản hồi hay không và từ chối tên VM/thư mục đã tồn tại. Cần tự bảo đảm không có thiết bị tắt nguồn khác dùng cùng IP khi bật trở lại.

```powershell
.\infra\vm\New-LabVM.ps1 -Name lab-svc `
  -IsoPath "$env:USERPROFILE\Downloads\ubuntu-22.04.5-live-server-amd64.iso" `
  -SshPublicKeyPath 'D:\linux-project-vms\secrets\id_ed25519.pub' `
  -PasswordFile 'D:\linux-project-vms\secrets\admin-password.txt'

$VBoxManage = 'C:\Program Files\Oracle\VirtualBox\VBoxManage.exe'
& $VBoxManage startvm lab-svc --type headless
```

Trình cài tự tắt VM khi hoàn tất. Không đưa output thô của `VBoxManage unattended install` vào log vì công cụ này có thể in mật khẩu; wrapper đã chặn output đó. Script cũng hỗ trợ tên `lab-bak` nếu chọn cài ISO độc lập; trong lần triển khai này chỉ dùng VM đích mới đã tạo và gắn đĩa clone theo mục 3, không khởi động trình cài thứ hai.

Sau khi cài thành công, tháo đĩa cài và boot từ VDI (xem trạng thái bằng `VBoxManage showvminfo` trước):

```powershell
& $VBoxManage storageattach lab-svc --storagectl SATA --port 1 --device 0 --type dvddrive --medium emptydrive
& $VBoxManage modifyvm lab-svc --boot1 disk --boot2 none --memory 1024
& $VBoxManage startvm lab-svc --type headless
ssh -i D:\linux-project-vms\secrets\id_ed25519 -p 2222 admin@192.168.56.10
```

Đợi `cloud-init status --wait` hoàn tất trước khi kiểm tra. Khóa host SSH cần được xác nhận ở lần kết nối đầu. Kiểm tra nguồn trước khi shutdown để clone; không chạy lệnh reset định danh trên `lab-svc`.

## 3. Tạo `lab-bak` từ đĩa nguồn đã tắt

Luồng này dùng **hai VM mới của project** trong `D:\linux-project-vms`. Giữ nguyên hai VM cũ `Ubuntu Server 22.04` và `backup-vm`. Các lệnh dưới đây mô tả quy trình; chỉ ghi nhận đã thực hiện sau khi có output thật.

### Chuẩn bị nguồn và đĩa độc lập

Trong `lab-svc`, đợi cài đặt/cloud-init hoàn tất và lưu giá trị định danh để đối chiếu:

```bash
cloud-init status --wait
hostnamectl
cat /etc/machine-id
ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub
cat /var/lib/cloud/data/instance-id
sudo shutdown -h now
```

Trên Windows, xác nhận `lab-svc` và VM đích mới `lab-bak` đều ở trạng thái `poweroff`. Đối chiếu đường dẫn đĩa thực tế trong `showvminfo`; ví dụ dưới áp dụng trước khi tạo snapshot nguồn, khi đĩa gắn là `lab-svc.vdi`:

```powershell
$VBoxManage = 'C:\Program Files\Oracle\VirtualBox\VBoxManage.exe'
& $VBoxManage showvminfo lab-svc --machinereadable
& $VBoxManage showvminfo lab-bak --machinereadable

$CloneDisk = 'D:\linux-project-vms\lab-bak\lab-bak-base.vdi'
if (Test-Path -LiteralPath $CloneDisk) { throw 'Dia clone da ton tai; dung de kiem tra, khong ghi de.' }
& $VBoxManage clonemedium disk 'D:\linux-project-vms\lab-svc\lab-svc.vdi' $CloneDisk --format VDI --variant Standard
if ($LASTEXITCODE -ne 0) { throw 'Clone that bai; khong gan hoac boot dia dich.' }
& $VBoxManage storageattach lab-bak --storagectl SATA --port 0 --device 0 --type hdd --medium $CloneDisk
& $VBoxManage storageattach lab-bak --storagectl SATA --port 1 --device 0 --type dvddrive --medium emptydrive
& $VBoxManage modifyvm lab-bak --boot1 disk --boot2 none --memory 1024 --macaddress1 auto --macaddress2 auto
& $VBoxManage showmediuminfo disk $CloneDisk
```

`clonemedium` tạo một VDI đầy đủ có UUID riêng. VM đích dùng đĩa `lab-bak-base.vdi`; không gắn đồng thời đĩa gốc `lab-svc.vdi` cho VM đích. Nếu VM đích đã có đĩa rỗng do bước chuẩn bị, thay attachment bằng bản clone và giữ nguyên file cũ để kiểm tra; không xóa VM hay đĩa có sẵn bằng quy trình này.

- [x] Nguồn đã shutdown sạch, chưa có tác vụ cài đặt/cập nhật đang chạy.
- [x] Clone thành công vào đường dẫn mới; UUID VDI và MAC hai NIC khác VM nguồn.
- [x] VM đích dùng đúng đĩa clone, đã tháo toàn bộ media cài đặt và boot từ đĩa.
- [x] Gắn hai VM vào cùng Host-only adapter; bật kết nối cáp cả hai NIC.

### Đổi mạng và định danh trên bản clone

**Giữ `lab-svc` tắt.** Boot riêng `lab-bak`; lần đầu nó còn hostname/IP của nguồn (`lab-svc`, `.10`). Xác nhận đang thao tác VM `lab-bak` bằng console VirtualBox hoặc trạng thái VM trên host trước khi chạy script.

Chép hai script bootstrap vào guest hoặc dùng bản repo sẵn có. Đợi `cloud-init status --wait` trả `done`; kiểm tra `ip -br link` và các file Netplan hiện tại. Chạy từ thư mục gốc repo trong bản clone:

```bash
sudo bash infra/bootstrap/00-base.sh \
  --hostname lab-bak --replace-installer-network --no-apply --dry-run

sudo bash infra/bootstrap/00-base.sh \
  --hostname lab-bak --replace-installer-network --no-apply

sudo netplan get
```

Đối chiếu cấu hình đã gộp: NIC Host-only chỉ được có `192.168.56.11/24`, không còn `.10`. Nếu tên NIC khác `enp0s3`/`enp0s8`, truyền các tham số interface như mục 4. `--replace-installer-network` sao lưu rồi loại bỏ đúng hai file cũ `00-installer-config.yaml` và `50-cloud-init.yaml` nếu có; kiểm tra các thay đổi thủ công trong chúng trước. Các file Netplan khác vẫn cần đối chiếu.

Khi mạng đã chuẩn bị đúng, tiếp tục trong **bản clone**:

```bash
if sudo bash infra/bootstrap/03-clone-identity.sh --hostname lab-bak --yes; then
  sudo systemctl reboot
fi
```

Script giữ tài khoản, `authorized_keys`, cấu hình SSH và Netplan; tạo SSH host key và NoCloud instance ID mới, xóa machine-id để boot tiếp theo sinh lại. Script không tự reboot. Reboot ngay sau khi thành công; không chạy lại script reset hoặc khởi động nguồn trong khoảng chuyển tiếp này. Nếu script báo lỗi, giữ nguồn tắt và xử lý lỗi trước.

Sau reboot, kết nối tới `admin@192.168.56.11:2222`, đối chiếu fingerprint SSH mới với kết quả script reset đã in trước reboot hoặc lấy từ console. Các lệnh kiểm tra có thể chạy qua SSH bằng khóa. Đợi cloud-init hoàn tất và so sánh với các giá trị nguồn đã lưu:

```bash
cloud-init status --wait
hostnamectl
ip -br addr
cat /etc/machine-id
ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub
cat /var/lib/cloud/data/instance-id
```

- [x] Hostname đã là `lab-bak`; NIC Host-only chỉ có `.11/24` sau reboot.
- [x] Machine-id, fingerprint SSH host key và cloud-init instance ID khác nguồn.
- [x] SSH bằng khóa tới `.11:2222` hoạt động; dữ liệu xác thực không xuất hiện trong evidence.
- [x] Chỉ khởi động lại `lab-svc` sau khi các kiểm tra bản clone trên đạt.

Đối chiếu giá trị trong `/var/lib/cloud/data/instance-id`, không yêu cầu hai VM cùng loại datasource. Nguồn của lần triển khai này dùng datasource `None`, instance ID `iid-datasource-none`; script reset chuẩn bị NoCloud với instance ID mới cho bản clone.

Việc chuẩn hóa tài khoản quản trị/sudo/SSH key, mount dữ liệu và gia cố SSH/UFW thuộc các đầu việc M1 tiếp theo. Không đánh dấu hoàn thành những việc đó chỉ vì đã cài được Ubuntu.

## 4. Áp dụng mạng và hostname trong guest

Luồng autoinstall đã đặt hostname và hai NIC. Script dưới đây phục vụ áp dụng lại/chuẩn hóa cấu hình hoặc cài thủ công. Lấy các file bootstrap vào guest rồi chạy qua **console VirtualBox** nếu đổi mạng; việc đổi mạng có thể ngắt phiên SSH.

Kiểm tra tên interface trước:

```bash
ip -br link
ip -br addr
ip route
```

Với `lab-svc`, nếu NAT là `enp0s3` và Host-only là `enp0s8`:

```bash
sudo bash infra/bootstrap/00-base.sh \
  --hostname lab-svc \
  --nat-interface enp0s3 \
  --host-only-interface enp0s8 \
  --dry-run

sudo bash infra/bootstrap/00-base.sh \
  --hostname lab-svc \
  --nat-interface enp0s3 \
  --host-only-interface enp0s8
```

Script chọn `192.168.56.10/24` cho `lab-svc` và `192.168.56.11/24` cho `lab-bak`. Thay các tên interface nếu kết quả kiểm tra của guest khác ví dụ. Bản clone mới phải dùng đầy đủ quy trình mục 3 với `--replace-installer-network --no-apply` và reset định danh trước reboot; chỉ đổi `--hostname` chưa đủ để tách nó khỏi nguồn.

- [x] Xem `--dry-run`, xác nhận đúng hostname/IP/interface trước khi áp dụng.
- [x] Áp dụng bootstrap thành công trên từng VM.
- [x] Kiểm tra cấu hình đã gộp bằng `sudo netplan get`; chỉ NAT có default route.
- [x] Reboot từng guest rồi kiểm tra lại, không chỉ kiểm tra ngay sau `netplan apply`.

`--no-apply` dành cho chuẩn bị cấu hình trước lần boot tiếp theo; nếu dùng chế độ này, vẫn phải hoàn thành các kiểm tra sau khi guest boot thật.

## 5. Kiểm tra và lưu bằng chứng

Chạy trong **cả hai** guest sau reboot:

```bash
date --iso-8601=seconds
hostnamectl
cat /etc/os-release
ip -br addr
ip route
sudo netplan get
ping -c 3 192.168.56.1
getent ahostsv4 archive.ubuntu.com
```

Kiểm tra kết nối giữa hai VM khi cả hai đang chạy:

```bash
# Trong lab-svc
ping -c 3 192.168.56.11

# Trong lab-bak
ping -c 3 192.168.56.10
```

Trên Windows, chạy PowerShell để kiểm tra host tới guest:

```powershell
Test-Connection -ComputerName 192.168.56.10 -Count 3
Test-Connection -ComputerName 192.168.56.11 -Count 3
```

- [x] `hostnamectl` trả đúng tên của từng VM.
- [x] `/etc/os-release` xác nhận Ubuntu 22.04 LTS cài từ ISO 22.04.5 đã chọn.
- [x] Host-only giữ `.10/24` và `.11/24` sau reboot; NAT nhận địa chỉ và default route.
- [x] Hai VM có VDI/MAC và định danh guest riêng theo đối chiếu ở mục 3.
- [x] Phân giải DNS qua NAT thành công; kiểm tra thêm truy cập kho gói nếu mạng ngoài cho phép.
- [x] Windows ping/SSH tới hai guest và ping/TCP giữa guest đều đạt. Guest ping Windows chưa có phản hồi, nguyên nhân chưa xác minh; đã ghi giới hạn trong biên bản.
- [x] Lưu output có hostname, thời gian và chú thích vào `docs/evidence/01-system/`.

Không đưa mật khẩu, private key, dữ liệu unattended hoặc thông tin đăng nhập vào output bằng chứng. Biên bản ghi đúng nguồn gốc: `lab-svc` cài từ ISO, `lab-bak` clone đầy đủ đĩa offline rồi đổi định danh; không mô tả bản clone như một lần cài ISO độc lập.

## 6. Snapshot `base-clean`

Sau khi các kiểm tra nền đạt, tắt sạch guest. Tạo snapshot qua VirtualBox hoặc `VBoxManage`; đường dẫn lệnh trên Windows có thể cần điều chỉnh theo nơi cài:

```powershell
$VBoxManage = 'C:\Program Files\Oracle\VirtualBox\VBoxManage.exe'
& $VBoxManage snapshot 'lab-svc' take 'base-clean' --description 'M1-01: Ubuntu va mang nen da nghiem thu'
& $VBoxManage snapshot 'lab-bak' take 'base-clean' --description 'M1-01: Ubuntu va mang nen da nghiem thu'
& $VBoxManage snapshot 'lab-svc' list --machinereadable
& $VBoxManage snapshot 'lab-bak' list --machinereadable
```

- [x] Hai guest đã shutdown sạch trước khi chụp.
- [x] Snapshot `base-clean` tồn tại cho đúng từng VM; ghi UUID, ngày tạo và phạm vi kiểm tra vào evidence.
- [x] Không tạo snapshot cùng tên lần nữa để che kết quả cũ; nếu đã tồn tại thì kiểm tra snapshot hiện có trước.
- [x] Cập nhật bảng trạng thái ở đầu tài liệu theo bằng chứng thực tế.

Snapshot này là mốc M1-01. Sau khi hoàn thành các bước tài khoản, disk mount và hardening, ghi mốc nghiệm thu riêng để phân biệt với nền ban đầu.

## 7. Bàn giao sau M1-01

Gửi nhóm hostname, IP, phiên bản OS/VirtualBox, tài nguyên VM, kết quả kiểm tra và cách truy cập; chuyển thông tin đăng nhập qua kênh riêng. Đóng gói OVA và hướng dẫn import theo [docs/05](05-chia-se-vm-virtualbox.md) sau khi xác định bản bàn giao, dọn thông tin nhạy cảm và thử import. Việc export/import thành công cần được ghi nhận riêng; có snapshot chưa chứng minh OVA đã được tạo hoặc đã dùng được trên máy khác.
