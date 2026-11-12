# M1-03 — Phân vùng dữ liệu và backup

Người phụ trách: **Nguyễn Ngọc Tuân (M1)**. Mục này thêm đĩa dữ liệu riêng cho từng VM, tạo filesystem ext4 và mount bền vững tại `/srv/data`, `/srv/backup` bằng UUID trong `/etc/fstab`.

Nhánh `feat/m1-storage-mounts` kế thừa M1-01/02 đã vào `main` qua PR #5 (bao gồm PR #7). PR M1-03 nhắm vào `main`; chỉ thay đổi storage của M1. Kết quả thực thi ghi tại [biên bản M1-03](evidence/01-system/2026-11-12-m1-03.md).

## 1. Bố trí đĩa

Mỗi VM có **một VDI mới, cấp phát động, tối đa 12 GiB** bên cạnh đĩa OS hiện có. Dung lượng danh định chính xác: `12884901888` byte. Chỉ thao tác đĩa mới đã đối chiếu tên, serial và kích thước.

| Đĩa / phân vùng | `lab-svc` | `lab-bak` |
|---|---|---|
| Đĩa OS hiện tại | Giữ nguyên | Giữ nguyên |
| VDI dữ liệu mới | 12 GiB, UUID VDI riêng | 12 GiB, UUID VDI riêng |
| Partition table | GPT | GPT |
| Phân vùng 1 | ext4, khoảng 4 GiB → `/srv/data` | ext4, khoảng 4 GiB → `/srv/data` |
| Phân vùng 2 | ext4, phần còn lại khoảng 8 GiB → `/srv/backup` | ext4, phần còn lại khoảng 8 GiB → `/srv/backup` |
| Mount root | `root:root`, `0755` | `root:root`, `0755` |
| Đường dẫn tương thích backup | Không cần alias | `/srv/backups` → `/srv/backup` |
| Thư mục chờ bàn giao M4 | Không tạo ở bước này | `notes` dưới backup, `root:root 0700` |

Dung lượng `df` nhỏ hơn dung lượng phân vùng do metadata và phần dự trữ filesystem. Hai phân vùng trên cùng một đĩa không thay thế bản sao ngoài VM; logic backup/restore và rsync giữa hai VM vẫn thuộc M4.

Alias trên `lab-bak` giữ hợp đồng đích `backup@192.168.56.11:/srv/backups/notes` mà không đổi `docs/contracts.md`. Thư mục `notes` chỉ là placeholder bảo vệ bằng quyền `root:root 0700`, chưa chứng minh rsync với user `backup` hoạt động. Quyền sở hữu thư mục con dành cho ứng dụng hoặc user `backup` sẽ được M3/M4 cấp riêng; trước khi tạo tài khoản backup, M4 cần kiểm tra `getent passwd backup` vì hệ điều hành có thể đã có tài khoản hệ thống cùng tên.

## 2. Chuẩn bị và xác định đúng đĩa

- [ ] Xác nhận hai VM truy cập được qua SSH theo M1-02.
- [ ] Giữ nguyên các snapshot `base-clean` và `admin-ready`.
- [ ] Tắt sạch guest trước khi gắn thêm VDI; mỗi VM nhận đĩa mới riêng ngoài repo.
- [ ] Đối chiếu cấu hình storage trong VirtualBox để không thay attachment của đĩa OS.
- [ ] Boot guest, ghi `lsblk` trước khi chạy script; nhận diện rõ đĩa chứa `/` và đĩa mới.
- [ ] Xác nhận đĩa đích trống, chưa có partition/filesystem/mount hay dữ liệu cần giữ.

Trên host Windows, script `infra/vm/Add-LabDataDisk.ps1` tạo VDI mới tại `<VmRoot>\<Name>\<Name>-data.vdi` và gắn vào **SATA port 2**, giữ đĩa OS ở port 0 và DVD ở port 1. Script yêu cầu VM tắt, UUID VM khớp, cổng đích trống và đường dẫn VDI chưa tồn tại; `-CheckOnly` chỉ kiểm tra trước khi tạo.

Ví dụ cho lần tạo mới, sau khi đối chiếu UUID VM:

```powershell
.\infra\vm\Add-LabDataDisk.ps1 -Name lab-svc `
  -ExpectedVmId 5b7818bc-7855-4109-b083-33386f877d4f -CheckOnly
```

Bỏ `-CheckOnly` để tạo khi các điều kiện đạt; `lab-bak` dùng UUID VM `46b5fe81-424f-4be6-96f2-96af1f29731e`. Hai VDI của lần triển khai này đã được tạo/gắn theo [biên bản](evidence/01-system/2026-11-12-m1-03.md), nên không chạy lại bước tạo. Script cố ý từ chối đường dẫn/attachment đã tồn tại; quá trình phân vùng trong guest được nghiệm thu riêng.

Nếu tạo VDI thành công nhưng gắn đĩa thất bại, script giữ VDI để kiểm tra và sẽ từ chối tạo đè khi chạy lại. Đối chiếu `showvminfo` và `showmediuminfo` trước khi xử lý thủ công; không xóa một đĩa chưa rõ trạng thái để ép chạy lại.

Trong guest, dùng các lệnh đọc để lấy thông tin:

```bash
lsblk -o NAME,PATH,SIZE,TYPE,FSTYPE,MOUNTPOINTS,SERIAL
findmnt /
ls -l /dev/disk/by-id/
sudo udevadm info --query=property --name=/dev/sdb
sudo blockdev --getsize64 /dev/sdb
```

`/dev/sdb` ở ví dụ chỉ là tên tạm thường gặp. Chọn đường dẫn `/dev/disk/by-id/...` của **đĩa mới đã xác minh** để áp dụng. `--expected-serial` lấy nguyên giá trị `ID_SERIAL` của udev, ví dụ tiền tố `VBOX_HARDDISK_...`; không lấy nhầm chuỗi serial ngắn trong `lsblk`. Lưu thông tin đĩa riêng cho từng VM, không dùng serial của VM kia.

## 3. Áp dụng script

Chép `infra/bootstrap/02-disk-mount.sh` vào guest. Xem `--help`, điền đường dẫn/serial thực tế rồi chạy `--dry-run`. Ví dụ dưới có placeholder cần thay trước khi chạy:

```bash
sudo bash infra/bootstrap/02-disk-mount.sh \
  --disk /dev/disk/by-id/ata-VBOX_HARDDISK_THAY_BANG_ID_THAT \
  --expected-serial VBOX_HARDDISK_THAY_BANG_ID_THAT \
  --expected-bytes 12884901888 \
  --initialize-empty-disk \
  --dry-run
```

Trên **`lab-bak`**, thêm `--backup-alias` vào cùng lệnh để quản lý `/srv/backups` → `/srv/backup`. Sau khi đối chiếu kết quả dry-run, bỏ `--dry-run` để khởi tạo đĩa mới.

`--initialize-empty-disk` xác nhận cho phép tạo GPT và format trên đĩa đích trống đã xác minh. Script phải từ chối đĩa OS, sai serial/kích thước, dữ liệu có sẵn chưa được nó quản lý hoặc cấu hình đích gây xung đột. Nếu bị từ chối, kiểm tra nguyên nhân; không dùng lệnh xóa signature/format thủ công để ép script tiếp tục.

Script tạo hai filesystem, dùng UUID cho fstab và đặt mount root `root:root 0755`. Trạng thái quản lý lưu tại `/var/lib/notes-lab/disk-mount.state`, owner `root:root`, quyền `0600`, chứa serial/UUID để lần chạy sau nhận đúng đĩa. Chỉ đĩa đã khởi tạo có marker khớp mới được xử lý theo nhánh chạy lại; dữ liệu bên trong phải được giữ nguyên.

Script dùng lock tạm trong `/run/lock` để không có hai lần chạy đồng thời. Dry-run không phân vùng, format, mount hay sửa fstab; nó chỉ tạo lock này. Khi áp dụng, fstab gốc được giữ tại `/var/backups/notes-bootstrap/disk-mount-*/fstab`. Nếu lỗi xảy ra sau khi một filesystem đã mount, script giữ fstab đã kiểm tra và báo trạng thái để xử lý; không tự unmount hoặc xóa dữ liệu. Lần khởi tạo bị gián đoạn trước khi có marker phải được kiểm tra thủ công, không format lại để ép chạy tiếp.

`--backup-alias` chỉ tạo symlink, không tạo thư mục `notes`. Trên `lab-bak`, sau khi xác nhận `/srv/backup` đã mount đúng và đường dẫn `/srv/backup/notes` chưa tồn tại, người vận hành tạo placeholder bằng `sudo install -d -o root -g root -m 0700 /srv/backup/notes`. Nếu đường dẫn đã tồn tại, kể cả symlink, dừng để kiểm tra; không ghi đè hoặc đổi quyền dữ liệu sẵn có.

## 4. Kiểm tra mount, UUID và quyền

Chạy trên cả hai guest:

```bash
date --iso-8601=seconds
hostname
lsblk -o NAME,PATH,SIZE,TYPE,FSTYPE,UUID,MOUNTPOINTS
sudo blkid
cat /etc/fstab
findmnt /srv/data
findmnt /srv/backup
df -h / /srv/data /srv/backup
stat -c '%a %U:%G %n' /srv/data /srv/backup
```

Trên `lab-bak`, kiểm tra thêm:

```bash
readlink -f /srv/backups
findmnt --target /srv/backups
sudo stat -c '%a %U:%G %n' /srv/backup/notes
```

Điều kiện đạt: mỗi mount trỏ đúng filesystem ext4 trên VDI mới; UUID trong fstab khớp `blkid`; `/` vẫn trên đĩa OS cũ; mount root có owner `root:root` và mode `755`. Alias của `lab-bak` phải dẫn tới filesystem `/srv/backup`; placeholder `notes` chỉ có trên `lab-bak`, quyền `root:root 700`.

Kiểm tra **không dùng sudo**, trong phiên `admin`: tạo một file thử tên riêng trực tiếp dưới mỗi mount root phải bị từ chối quyền. Nếu ghi được, ghi nhận lỗi và rà soát owner/mode/ACL trước nghiệm thu. Không thử trên file có sẵn; không coi quyền sudo của `admin` là quyền ghi trực tiếp của tài khoản.

## 5. Tính bền vững và chạy lại

- [ ] Dùng sudo tạo marker kiểm tra có tên riêng, chưa tồn tại, trên từng filesystem; lưu đường dẫn và checksum.
- [ ] Ghi UUID và fstab trước khi chạy lại script.
- [ ] Chạy lại cùng lệnh với cùng đĩa/serial; script nhận marker quản lý, không format lại hoặc nhân đôi dòng fstab.
- [ ] Kiểm tra UUID, checksum marker dữ liệu và quyền mount root vẫn nguyên vẹn.
- [ ] Reboot từng guest rồi đăng nhập lại bằng SSH.
- [ ] Chạy lại `lsblk`, `blkid`, `findmnt`, `df -h` và đối chiếu fstab/UUID/marker; không chạy mount thủ công để che lỗi tự mount.
- [ ] Kiểm tra alias trên `lab-bak` và thử quyền ghi trực tiếp của `admin` sau reboot.
- [ ] Lưu kết quả cho cả hai VM trước khi kết luận M1-03 đạt.

Sau khi toàn bộ kiểm tra đạt, shutdown sạch từng guest rồi tạo snapshot mới **`data-ready`**. Lưu UUID và thời gian snapshot; giữ nguyên `base-clean` và `admin-ready`. Việc tạo snapshot không thay cho kiểm tra dữ liệu sống sau reboot.

## 6. Bằng chứng cần bàn giao

[Biên bản M1-03](evidence/01-system/2026-11-12-m1-03.md) ghi serial/UUID VDI, partition/filesystem UUID, mount points, fstab, quyền file, lỗi và lần kiểm tra lại, kết quả chạy lại/reboot và snapshot. Log thô giữ ngoài repo; chỉ lưu bản tóm tắt đã lọc mật khẩu, khóa và dữ liệu nhạy cảm.

Bàn giao cho M4 đường dẫn `/srv/backup` cùng alias `/srv/backups` trên `lab-bak`, dung lượng thực còn trống và quyền mount root. Việc tạo user/thư mục backup riêng, lịch chạy, retention và restore được thực hiện ở phần M4.
