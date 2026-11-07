# 05 — Chia sẻ VM VirtualBox cho thành viên khác

> Mục tiêu: M1 dựng VM một lần, đóng gói thành **OVA**, gửi cho M2–M5 import và dùng ngay.
> OVA chỉ dùng để chia sẻ nội bộ; **không** đưa file OVA vào gói nộp (nặng, dễ lẫn secret).

---

## 1. Cách khuyến nghị: export OVA

OVA là một file duy nhất chứa:

- cấu hình máy ảo (CPU, RAM, network, disk);
- toàn bộ đĩa hệ điều hành;
- trạng thái hiện tại của VM.

Thành viên khác chỉ cần **File → Import Appliance** là có VM.

### Nên export 2 OVA riêng hay 1 OVA gộp?

| Cách | Ưu điểm | Nhược điểm | Khuyến nghị |
|---|---|---|---|
| 1 OVA gồm cả `lab-svc` + `lab-bak` | Import một lần, luôn đi cùng cặp | File rất lớn, khó gửi/nhận | Dùng khi cả nhóm cần nguyên cặp |
| 2 OVA riêng | Dễ gửi, dễ cập nhật từng VM | Phải import 2 lần | **Khuyến nghị** |

---

## 2. Chuẩn bị trước khi export

### 2.1. Dọn VM

Chạy trong guest:

```bash
# Xóa cache package
sudo apt clean

# Giảm log
sudo journalctl --vacuum-size=50M

# Xóa lịch sử shell
history -c
rm -f ~/.bash_history
```

Nếu muốn giảm dung lượng đĩa:

```bash
# Với ổ hỗ trợ TRIM
sudo fstrim -av

# Hoặc ghi zero để file ảnh nén tốt hơn (tốn thời gian)
sudo dd if=/dev/zero of=/zero.fill bs=1M status=progress
sudo rm -f /zero.fill
```

### 2.2. Xử lý bí mật

Nếu export **bản đã cấu hình app/DB**:

- Xóa hoặc thay `/etc/notes-app/app.env` bằng file mẫu.
- Xóa backup, log, file `.dump`, `.tar.gz`.
- Không để private key TLS trong VM nếu không cần.
- Xóa `~/.ssh/authorized_keys` của M1 nếu không muốn giữ quyền truy cập.
- Không đưa mật khẩu thật vào tài liệu gửi kèm.

> Nên export bản **`base-clean`** (đã có mạng, user, disk, SSH) trước khi cài app/DB. Bản này sạch secret và nhẹ hơn.

### 2.3. Tắt VM đúng cách

```bash
sudo shutdown -h now
```

Không export khi VM đang chạy hoặc đang suspend.

### 2.4. Snapshot

- OVA chỉ lấy **trạng thái hiện tại**, không giữ danh sách snapshot.
- Nếu cần export từ một snapshot: clone VM từ snapshot đó rồi export bản clone.
- Nếu không cần snapshot cũ, có thể xóa/merge để giảm dung lượng.

---

## 3. Lệnh export

Kiểm tra tên VM:

```bash
VBoxManage list vms
```

Export từng VM:

```bash
VBoxManage export "lab-svc" \
  -o lab-svc.ova \
  --ovf20 \
  --manifest

VBoxManage export "lab-bak" \
  -o lab-bak.ova \
  --ovf20 \
  --manifest
```

Hoặc export gộp cả hai:

```bash
VBoxManage export "lab-svc" "lab-bak" \
  -o lab-2vm.ova \
  --ovf20 \
  --manifest
```

Tạo checksum:

```bash
sha256sum lab-svc.ova lab-bak.ova > SHA256SUMS
```

Nếu file quá lớn, chia nhỏ:

```bash
split -b 1900M lab-svc.ova lab-svc.ova.part-
```

Bên nhận ghép lại:

```bash
cat lab-svc.ova.part-* > lab-svc.ova
sha256sum -c SHA256SUMS
```

---

## 4. Hướng dẫn thành viên import

### 4.1. Import bằng giao diện

1. Mở VirtualBox.
2. **File → Import Appliance**.
3. Chọn `lab-svc.ova`.
4. Vào **Expert Mode**:
   - Bật **Reinitialize the MAC address of all network cards**.
   - Kiểm tra số CPU/RAM nếu máy yếu.
5. **Import**.
6. Làm tương tự với `lab-bak.ova`.

### 4.2. Import bằng CLI

```bash
VBoxManage import lab-svc.ova --vsys 0 --vmname lab-svc
VBoxManage import lab-bak.ova --vsys 0 --vmname lab-bak
```

Với OVA gộp:

```bash
VBoxManage import lab-2vm.ova \
  --vsys 0 --vmname lab-svc \
  --vsys 1 --vmname lab-bak
```

### 4.3. Cấu hình mạng sau import

OVA giữ adapter nhưng **tên mạng Host-only có thể không tồn tại** trên máy mới.

1. **File → Host Network Manager**.
2. Tạo `vboxnet0` nếu chưa có:
   - IPv4: `192.168.56.1`
   - Mask: `255.255.255.0`
   - DHCP: tùy chọn (khuyến nghị tắt nếu dùng IP tĩnh).
3. Vào **Settings → Network** của từng VM:
   - Adapter 1: NAT.
   - Adapter 2: Host-only Adapter → `vboxnet0`.
4. Khởi động VM, kiểm tra:

```bash
ip -br a
```

Nếu IP tĩnh không lên, sửa `/etc/netplan/*.yaml` cho đúng tên interface/subnet rồi:

```bash
sudo netplan apply
```

> Nếu mỗi thành viên chạy cả 2 VM trên máy riêng, dùng cùng IP `192.168.56.10/11` vẫn được vì mạng Host-only của mỗi máy là tách biệt.
> Nếu muốn các máy kết nối nhau, phải dùng chung một mạng (Bridged/Host-only có routing) và đặt IP khác nhau.

---

## 5. Việc phải làm sau import (quan trọng)

Vì đây là bản clone, nên reset các định danh để tránh trùng lặp.

### 5.1. Đổi SSH host key

```bash
sudo rm -f /etc/ssh/ssh_host_*
sudo ssh-keygen -A
sudo systemctl restart ssh
```

Trên máy host, xóa host key cũ nếu có:

```bash
ssh-keygen -R '[192.168.56.10]:2222'
```

### 5.2. Reset machine-id

```bash
sudo rm -f /etc/machine-id
sudo systemd-machine-id-setup
```

### 5.3. Thêm SSH key của từng thành viên

Nếu SSH đã tắt mật khẩu và chưa có key, dùng **VirtualBox console** để đăng nhập.

Trên máy host:

```bash
ssh-keygen -t ed25519 -C "ten-thanh-vien"
```

Trong guest (qua console):

```bash
mkdir -p ~/.ssh
chmod 700 ~/.ssh
nano ~/.ssh/authorized_keys
chmod 600 ~/.ssh/authorized_keys
```

Dán public key vào, lưu lại. Sau đó test từ host:

```bash
ssh -p 2222 admin@192.168.56.10
```

### 5.4. Đổi mật khẩu tạm / tắt password SSH

Nếu bản OVA đang cho phép password để tiện bàn giao:

1. Mỗi người đổi mật khẩu:

   ```bash
   passwd
   ```

2. Thêm SSH key và test thành công.
3. Siết lại SSH:

   ```bash
   sudo sed -i 's/^PasswordAuthentication.*/PasswordAuthentication no/' \
     /etc/ssh/sshd_config.d/99-hardening.conf
   sudo sshd -t
   sudo systemctl reload ssh
   ```

Luôn giữ một phiên SSH đang mở khi reload để tránh tự khóa.

---

## 6. Lỗi thường gặp

| Lỗi | Nguyên nhân | Cách xử lý |
|---|---|---|
| Import xong không có mạng | Host-only network chưa tạo hoặc sai tên | Tạo `vboxnet0`, chọn lại Adapter 2 |
| IP tĩnh không lên | MAC/interface đổi sau import | Kiểm tra `ip -br a`, sửa netplan theo tên interface mới |
| Hai VM trùng MAC | Không chọn reinitialize MAC | Xóa VM, import lại và bật reinitialize |
| SSH báo host key changed | Host key của bản clone vẫn giữ | `ssh-keygen -R ...` trên host, reset host key trong guest |
| Không SSH được | Chưa có key, password auth đã tắt | Dùng console VM để thêm key |
| OVA quá lớn | Chưa dọn cache/log/zero disk | Dọn như mục 2.1, export lại |
| Import lỗi phiên bản | OVA tạo bằng VirtualBox quá mới | Export với `--ovf10` hoặc cập nhật VirtualBox |
| VM chạy chậm | RAM/CPU để thấp | Tăng RAM/CPU trong Settings sau import |

---

## 7. Các cách khác (khi OVA không phù hợp)

### 7.1. Vagrant box — tái lập tốt hơn

Nếu cả nhóm dùng Vagrant:

```bash
vagrant package --base lab-svc --output lab-svc.box
```

Chia sẻ `lab-svc.box` + `Vagrantfile`. Thành viên chạy:

```bash
vagrant box add lab-svc lab-svc.box
vagrant up
```

Ưu điểm: dựng lại nhanh, dễ version hóa. Nhược điểm: cần cài Vagrant, tốn thời gian setup ban đầu.

### 7.2. Dùng chung một VM từ xa

Nếu không muốn mỗi người giữ một bản:

- M1 giữ VM trên máy mình.
- Các thành viên SSH qua Tailscale/ZeroTier hoặc SSH tunnel.
- Dùng khi họp nhóm/demo, không thay thế việc mỗi người tự chạy thử.

### 7.3. Shared folder

Chỉ dùng để chuyển file giữa host và guest:

- **Devices → Shared Folders → Shared Folder Settings**.
- Cần Guest Additions.
- Không dùng shared folder để chia sẻ cả hệ điều hành; code/config nên đi qua Git.

### 7.4. Copy thư mục VM (`.vbox` + `.vdi`)

Không khuyến nghị:

- đường dẫn tuyệt đối dễ sai;
- dễ trùng UUID/MAC;
- người nhận phải sửa cấu hình thủ công.

---

## 8. Checklist bàn giao VM

- [ ] VM đã shutdown sạch.
- [ ] Đã xóa cache/log/lịch sử shell.
- [ ] Đã xử lý `app.env`, backup, private key.
- [ ] Export OVA thành công.
- [ ] Có `SHA256SUMS`.
- [ ] Đã test import trên máy khác (hoặc VM khác) ít nhất một lần.
- [ ] Gửi kèm hướng dẫn: import, Host-only network, SSH key, reset host key.
- [ ] Ghi rõ phiên bản VirtualBox đã dùng.
- [ ] Không đưa OVA vào repo/gói nộp.
