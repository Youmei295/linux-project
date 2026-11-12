# Kiến trúc hệ thống

## 1. Phạm vi M1-01

M1-01 dựng hai VM nền Ubuntu Server 22.04.5 LTS trên Oracle VirtualBox, đặt hostname, cấu hình NAT + Host-only và tạo snapshot `base-clean` sau khi kiểm tra. Người phụ trách: Nguyễn Ngọc Tuân (M1).

Tài liệu này mô tả cấu hình M1-01. Hai VM đã được kiểm tra ngày 12/11/2026 và có snapshot `base-clean`; xem [biên bản thực tế](evidence/01-system/2026-11-12-m1-01.md) và [checklist M1-01](04-m1-checklist-ngay-dau.md). Giới hạn còn lại là guest ping Windows chưa có phản hồi; SSH từ Windows và ping/TCP giữa hai VM đều đạt.

Nginx, ứng dụng, PostgreSQL, backup và các cấu hình gia cố bảo mật được triển khai ở các đầu việc tiếp theo. Snapshot `base-clean` của M1-01 chỉ đánh dấu nền Ubuntu và mạng đã kiểm tra; chưa chứng nhận hoàn thành toàn bộ Block 1.

## 2. Hai VM nền

| Thuộc tính | VM dịch vụ | VM sao lưu |
|---|---|---|
| Tên VM / hostname | `lab-svc` | `lab-bak` |
| Hệ điều hành | Ubuntu Server 22.04.5 LTS, amd64 | Ubuntu Server 22.04.5 LTS, amd64 |
| Cách tạo hệ điều hành | Cài Ubuntu Server minimized từ ISO | Clone đầy đủ đĩa nguồn đã tắt, sau đó đổi mạng và định danh |
| vCPU | 1 | 1 |
| RAM lúc cài từ ISO | 2048 MiB | Không cài ISO lần hai trong luồng này |
| RAM vận hành nền | 1024 MiB | 1024 MiB |
| Đĩa hệ điều hành | VDI cấp phát động, tối đa 20 GiB | VDI cấp phát động, tối đa 20 GiB |
| File đĩa trong thư mục VM | `lab-svc.vdi` | `lab-bak-base.vdi`, đĩa độc lập |
| Adapter 1 | NAT, DHCP | NAT, DHCP |
| Adapter 2 | Host-only, IP tĩnh `192.168.56.10/24` | Host-only, IP tĩnh `192.168.56.11/24` |
| Snapshot nghiệm thu | `base-clean` | `base-clean` |
| Vai trò về sau | Nginx, app, PostgreSQL | Nhận bản sao backup qua SSH |

Thư mục VM trên máy Windows: `D:\linux-project-vms`, nằm ngoài repo `D:\linux-project`. File VDI, OVA, snapshot và cấu hình cài đặt chứa thông tin đăng nhập được giữ ngoài Git. Hai VM cũ `Ubuntu Server 22.04` và `backup-vm` được giữ nguyên.

Máy host hiện có 8 GiB RAM và 4 CPU logic. Lần triển khai này cài `lab-svc` từ ISO, sau đó dùng `VBoxManage clonemedium` khi nguồn đã tắt để tạo một VDI độc lập cho VM mới `lab-bak`. Bản clone đã qua kiểm tra định danh và mạng sau reboot. Khi triển khai app/DB, cần đánh giá lại RAM theo tải thực tế. Dung lượng VDI cấp phát động tăng theo dữ liệu; snapshot cần thêm dung lượng trên ổ D.

Lần boot đầu của bản clone vẫn mang hostname/IP/định danh của nguồn. Giữ `lab-svc` tắt trong suốt bước chuẩn bị `lab-bak`: đổi mạng sang `.11` bằng `00-base.sh --hostname lab-bak --replace-installer-network --no-apply`, reset định danh bằng `03-clone-identity.sh --hostname lab-bak --yes`, rồi reboot ngay. Trước khi chạy đồng thời hai VM, xác nhận bản sao có hostname/IP riêng, machine-id, SSH host key và cloud-init instance ID khác nguồn; đồng thời kiểm tra UUID VDI và MAC của hai VM khác nhau.

## 3. Mạng nền

```text
                        Internet / kho gói Ubuntu
                                   ^
                                   | NAT ra ngoài
                      +------------+------------+
                      |                         |
                Adapter 1                 Adapter 1
                 lab-svc                   lab-bak
              192.168.56.10              192.168.56.11
                Adapter 2                 Adapter 2
                      |                         |
                      +------------+------------+
                                   |
                      VirtualBox Host-only /24
                                   |
                       Host Windows 192.168.56.1
```

- Adapter 1 nhận địa chỉ, DNS và default route qua NAT để VM truy cập kho gói. Không cần chuyển tiếp cổng NAT để host truy cập VM qua Host-only.
- Adapter 2 kết nối host với hai VM và hai VM với nhau. IP host dự kiến `192.168.56.1/24`; hai IP `.10` và `.11` phải chưa được thiết bị khác sử dụng.
- Adapter Host-only không đặt gateway mặc định hoặc DNS riêng; default route tiếp tục đi qua NAT.
- Tắt DHCP của mạng Host-only dùng cho lab hoặc bảo đảm dải cấp phát không chồng `.10` và `.11`.
- Cả hai VM phải gắn cùng một adapter Host-only trên Windows. Tên adapter lấy từ `VBoxManage list hostonlyifs`, không giả định máy Windows dùng tên `vboxnet0`.
- Không gắn Bridged trong cấu hình nền này. Mạng Host-only thuộc máy host hiện tại; mỗi thành viên có thể dùng cùng cặp IP khi chạy lab riêng trên máy mình.

## 4. Cấu hình trong repo

| Nguồn | Mục đích |
|---|---|
| `infra/vm/New-LabVM.ps1` | Tạo một VM mới, kiểm tra ISO, chuẩn bị cài Ubuntu tự động; từ chối ghi đè VM có sẵn |
| `infra/vm/autoinstall.yaml.tpl` | Mẫu cài Ubuntu Server minimized, mạng, tài khoản admin và SSH; được render ngoài repo |
| `infra/bootstrap/00-base.sh` | Đặt hostname, ánh xạ hosts và cấu hình NAT/Host-only theo tên VM |
| `infra/bootstrap/03-clone-identity.sh` | Chỉ dùng cho clone mới `lab-bak`: reset machine-id, SSH host key và tạo cloud-init instance ID mới qua NoCloud trước reboot |
| `infra/vm/netplan/01-lab.yaml` | Mẫu Netplan cho `lab-svc`; cần đối chiếu tên interface thực tế |
| `infra/vm/hosts` | Ánh xạ tên lab dùng khi cấu hình guest |
| `infra/inventory/hosts.ini` | Danh sách VM, IP và vai trò phục vụ triển khai |
| `docs/contracts.md` | Các thông số giao tiếp của hệ thống hoàn chỉnh |

Trong guest, kiểm tra `ip -br link` trước khi gọi script. Hai tên interface mặc định dự kiến là `enp0s3` cho NAT và `enp0s8` cho Host-only; nếu máy dùng tên khác, truyền đúng tên bằng tham số. Script tạo `/etc/netplan/99-notes-lab.yaml` và kiểm tra cấu hình Netplan đã gộp trước khi áp dụng.

Với bản clone, `--replace-installer-network` sao lưu rồi thay thế đúng hai file Netplan của installer/cloud-init nếu có: `00-installer-config.yaml` và `50-cloud-init.yaml`. Các file Netplan khác vẫn được giữ; cần kiểm tra cấu hình đã gộp để IP `.10` của nguồn không còn trên NIC Host-only của bản sao. `--no-apply` chuẩn bị file, giữ kết nối hiện tại tới khi reboot. Script reset định danh không tự reboot và không chạy lại sau khi đã thành công.

Luồng cài tự động tạo tài khoản `admin` với quyền sudo và SSH bằng khóa trên cổng `2222`, đúng contracts; mật khẩu chỉ phục vụ console/sudo. Private key và mật khẩu trên máy này nằm trong `D:\linux-project-vms\secrets`, thư mục giới hạn quyền truy cập. Đây là truy cập tối thiểu để kiểm tra VM; chưa thay thế nghiệm thu tài khoản, SSH hardening đầy đủ và UFW ở M1-02/04/05. Script `00-base.sh` chỉ cấu hình mạng/hostname, không tự đổi SSH.

## 5. Luồng dịch vụ dự kiến ở các bước sau

Các thành phần dưới đây là thiết kế theo [contracts](contracts.md), chưa phải kết quả triển khai của M1-01.

```text
Browser / curl trên host
  | HTTP 80 -> HTTPS 443
  v
lab-svc: Nginx
  |-- app.lab -> Node.js / Express 127.0.0.1:8000
  |                  |
  |                  v
  |             PostgreSQL 127.0.0.1:5432
  |
  +-- status.lab -> trang trạng thái

lab-svc: /var/backups/notes
  |
  | rsync qua SSH (cổng đích theo hợp đồng sau hardening)
  v
lab-bak: /srv/backups/notes
```

| Thành phần dự kiến | Owner | Ghi chú |
|---|---|---|
| Firewall, tài khoản, SSH hardening, auditd, fail2ban, Lynis | M1 | Nghiệm thu theo các đầu việc M1 tiếp theo |
| Nginx, 2 virtual host, HTTPS | M2 | Cổng 80/443 trên `lab-svc` |
| Node.js / Express, service `notes-app` | M3 | Chỉ nghe `127.0.0.1:8000` |
| PostgreSQL, backup/restore/rsync | M4 | DB chỉ nghe `127.0.0.1:5432`; không mở ra Host-only |
| Deploy, health-check, cảnh báo, menu | M5 | Dùng tên service/port đã chốt trong contracts |

## 6. Điều kiện nghiệm thu nền

Hai VM boot được từ đĩa sau khi tháo ISO, hostname và IP vẫn đúng sau reboot, truy cập được host và VM còn lại qua Host-only, có default route/DNS qua NAT. Bản clone phải có định danh riêng và dùng đĩa độc lập. Chỉ tạo và ghi nhận `base-clean` sau khi các kiểm tra này đạt, hai guest đã shutdown sạch.

Lưu output có hostname và thời điểm kiểm tra vào `docs/evidence/01-system/`; kèm thông số VM và danh sách snapshot từ VirtualBox. Không lưu mật khẩu, private key, nội dung unattended installer hoặc VM image vào evidence. Hướng dẫn xuất/import OVA tiếp theo ở [docs/05](05-chia-se-vm-virtualbox.md).
