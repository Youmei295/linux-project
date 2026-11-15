# Kiến trúc hệ thống

Người phụ trách hạ tầng: **Nguyễn Ngọc Tuân (M1)**. Hai VM Ubuntu Server 22.04.5 LTS chạy trên Oracle VirtualBox, dùng NAT để truy cập Internet và Host-only để quản trị, trao đổi nội bộ.

## 1. Trạng thái triển khai

M1-01 đến M1-09 đã có bằng chứng nghiệm thu trên hai VM. M1-09 bổ sung sơ đồ chiều traffic và dùng `lab-bak` làm bastion cho `ProxyJump`; kết nối thật, rollback và kiểm tra sau khởi động lại đã đạt. [Biên bản M1-09](evidence/01-system/2026-11-15-m1-09.md) ghi đầu ra, snapshot và các hiện tượng client/BIOS gặp trong quá trình thử.

| Phần việc | Trạng thái đã kiểm chứng | Bằng chứng |
|---|---|---|
| M1-01: hai VM, hostname, NAT + Host-only | IP và định danh riêng, boot từ đĩa, snapshot `base-clean` | [M1-01](evidence/01-system/2026-11-12-m1-01.md) |
| M1-02: quản trị non-root | User `admin`, SSH bằng khóa, sudo yêu cầu mật khẩu | [M1-02](evidence/02-security/2026-11-12-m1-02.md) |
| M1-03: dữ liệu | `/srv/data` và `/srv/backup` mount ext4 bằng UUID, còn sau reboot | [M1-03](evidence/01-system/2026-11-12-m1-03.md) |
| M1-04: UFW | Deny incoming/routed, allow outgoing; mở theo nguồn, đích, interface | [M1-04](evidence/02-security/2026-11-13-m1-04.md) |
| M1-05: SSH | Cổng `2222`, key-only, root login bị tắt, giới hạn lần thử và thời gian đăng nhập | [M1-05](evidence/02-security/2026-11-13-m1-05.md) |
| M1-06: fail2ban | Jail SSH có demo ban thật; `3` lần lỗi / `10m`, ban `1h` | [M1-06](evidence/02-security/2026-11-13-m1-06.md) |
| M1-07: auditd | Watch `/etc/passwd`, `/etc/shadow` với `wa`, key `identity`; có sự kiện thực tế | [M1-07](evidence/02-security/2026-11-13-m1-07.md) |
| M1-08: Lynis | Cả hai VM `69 → 70`, `254` test; sửa ba finding, còn cảnh báo `PKGS-7392` | [M1-08](evidence/02-security/2026-11-14-m1-08.md) |
| M1-09: sơ đồ và bastion | ProxyJump host → `lab-bak` → `lab-svc`; giới hạn TCP forwarding, rollback và kiểm tra sau reboot đạt | [M1-09](evidence/01-system/2026-11-15-m1-09.md) |

Nginx, ứng dụng, PostgreSQL, lịch backup và restore dữ liệu ứng dụng vẫn là phần dự kiến cần M2–M4 triển khai. Rule UFW cho web/backup không chứng minh các dịch vụ đó đã chạy. Snapshot nền và các mốc hardening cũng không thay thế nghiệm thu toàn bộ Block 1 hoặc demo E2E.

## 2. Hai VM và lưu trữ

| Thuộc tính | VM dịch vụ | VM sao lưu / bastion |
|---|---|---|
| Tên VM / hostname | `lab-svc` | `lab-bak` |
| Hệ điều hành | Ubuntu Server 22.04.5 LTS, amd64 | Ubuntu Server 22.04.5 LTS, amd64 |
| Cách tạo hệ điều hành | Cài Ubuntu Server minimized từ ISO | Clone đầy đủ đĩa nguồn đã tắt, đổi mạng và định danh |
| vCPU / RAM vận hành nền | `1` / `1024 MiB` | `1` / `1024 MiB` |
| Đĩa hệ điều hành | VDI cấp phát động, tối đa `20 GiB` | VDI độc lập, tối đa `20 GiB` |
| Đĩa dữ liệu bổ sung | `12 GiB`: `/srv/data` `4 GiB`, `/srv/backup` `8 GiB` | `12 GiB`: `/srv/data` `4 GiB`, `/srv/backup` `8 GiB` |
| Mount dữ liệu | ext4, UUID riêng trong `/etc/fstab` | ext4, UUID riêng trong `/etc/fstab` |
| Adapter 1 / `enp0s3` | NAT, DHCP, default route và DNS | NAT, DHCP, default route và DNS |
| Adapter 2 / `enp0s8` | Host-only `192.168.56.10/24` | Host-only `192.168.56.11/24` |
| SSH quản trị | `admin`, TCP `2222`, khóa từ host | `admin`, TCP `2222`, khóa từ host |
| Vai trò dịch vụ dự kiến | Nginx, app, PostgreSQL | Nhận backup qua SSH; kiêm bastion M1-09 |

Trên `lab-bak`, `/srv/backups` là symlink đến `/srv/backup`, giữ đường dẫn nhận backup `/srv/backups/notes` của [contracts](contracts.md). M1-03 chuẩn bị mount và quyền nền; M4 còn phải tạo tài khoản, thư mục và quyền dành cho backup.

Thư mục VM trên Windows là `D:\linux-project-vms`, nằm ngoài repo `D:\linux-project`. VDI, OVA, snapshot, credential và log thô được giữ ngoài Git. Hai VM cũ `Ubuntu Server 22.04` và `backup-vm` được giữ nguyên. Chuỗi snapshot đến M1-09 là `base-clean` → `admin-ready` → `data-ready` → `firewall-ready` → `ssh-ready` → `fail2ban-ready` → `auditd-ready` → `lynis-ready` → `bastion-ready`; UUID và thời điểm nằm trong từng biên bản.

Host có `8 GiB` RAM và `4` CPU logic. Lúc cài ISO, `lab-svc` dùng `2048 MiB`; cấu hình nền sau cài giảm còn `1024 MiB` mỗi VM. Demo ProxyJump cần cả hai VM cùng chạy. Khi triển khai app/DB, cần đánh giá RAM theo tải thực tế; VDI cấp phát động và snapshot cùng dùng dung lượng ổ D.

## 3. Mạng và chiều traffic

Mũi tên biểu diễn phía khởi tạo kết nối; traffic trả lời đi trong kết nối đã thiết lập. Đường qua bastion là phần bổ sung M1-09.

```mermaid
flowchart LR
    host["Windows host<br/>192.168.56.1<br/>Giữ private key"]
    subgraph hostonly["VirtualBox Host-only 192.168.56.0/24"]
        bak["lab-bak<br/>192.168.56.11<br/>SSH 2222 / bastion M1-09"]
        svc["lab-svc<br/>192.168.56.10<br/>SSH 2222 / VM dịch vụ"]
    end
    internet["Internet / kho gói Ubuntu"]
    host -->|"SSH 2222: hop 1"| bak
    bak -->|"TCP 2222: hop 2 của ProxyJump"| svc
    host -.->|"SSH 2222 trực tiếp để phục hồi"| svc
    svc -->|"NAT ra ngoài: enp0s3"| internet
    bak -->|"NAT ra ngoài: enp0s3"| internet
```

Adapter Host-only không có gateway mặc định hoặc DNS riêng. Hai VM dùng cùng adapter Host-only của VirtualBox; DHCP Host-only không được cấp chồng `.10` và `.11`. Không dùng Bridged và không tạo NAT port forwarding. Địa chỉ NAT trên từng VM có thể trùng nhau vì nằm trong hai mạng NAT riêng; địa chỉ Host-only phải khác nhau.

| Nguồn khởi tạo | Đích | Mục đích và trạng thái |
|---|---|---|
| Host `192.168.56.1` | `lab-bak:2222` trên `enp0s8` | Quản trị trực tiếp; hop đầu ProxyJump |
| Host `192.168.56.1` | `lab-svc:2222` trên `enp0s8` | SSH trực tiếp giữ lại để phục hồi |
| `lab-bak` `.11` | `lab-svc` `.10:2222` trên `enp0s8` | Rule bổ sung M1-09 cho hop thứ hai |
| Host-only `192.168.56.0/24` | `lab-svc:80,443` trên `enp0s8` | UFW đã cho phép; chờ M2 triển khai web |
| `lab-svc` `.10` | `lab-bak` `.11:2222` trên `enp0s8` | UFW đã cho phép cho backup; chờ M4 triển khai tài khoản, rsync và restore |
| Hai VM | Internet qua NAT | Cài/cập nhật gói, DNS và kết nối đi ra theo policy UFW |

UFW giữ mặc định deny incoming/routed, allow outgoing. Không mở `8000`, `5432` hoặc rsync daemon `873` ra Host-only; thiết kế backup dùng rsync qua SSH `2222`. Luồng ProxyJump tạo kết nối TCP từ tiến trình SSH trên `lab-bak` đến `lab-svc`, không cần bật IP forwarding hoặc thêm `ufw route allow`.

## 4. Bastion M1-09

Trên host, alias `lab-svc` dùng `ProxyJump lab-bak`; alias `lab-svc-direct` đi thẳng đến `.10`. Mẫu nằm ở [`infra/inventory/ssh_config.example`](../infra/inventory/ssh_config.example), cách cài và demo trong [runbook M1-09](14-m1-09-bastion.md).

Client trên host xác thực riêng với hai SSH server và kiểm tra host key của cả hai. Private key ở host, không chép vào `lab-bak`, không bật agent forwarding. `lab-svc` nhìn thấy nguồn TCP là `192.168.56.11`; SSH server trên `lab-bak` nhìn thấy host `192.168.56.1`. [OpenSSH mô tả ProxyJump](https://manpages.ubuntu.com/manpages/jammy/man5/ssh_config.5.html) là kết nối qua jump host rồi chuyển tiếp TCP đến đích.

Chỉ `lab-bak` nhận fragment `90-bastion-admin.conf`: cho `admin` dùng `AllowTcpForwarding local`, giới hạn `PermitOpen 192.168.56.10:2222`, đặt `PermitListen none`. SSH key-only, tắt root login và tắt agent forwarding từ M1-05 vẫn phải còn hiệu lực. Kiểm tra bằng `sshd -t`, `sshd -T -C` và kết nối thật trước/sau reboot.

`admin` vẫn có shell và sudo, còn đường SSH trực tiếp từ host đến cả hai VM. Vì vậy bastion phục vụ học và demo một đường truy cập qua hai hop, không tạo vùng mạng cô lập hay bắt buộc mọi quản trị đi qua bastion. Hạn chế forwarding của sshd cũng không khóa mọi cách chuyển tiếp mà user có shell/sudo có thể tự chạy; xem [sshd_config(5)](https://manpages.ubuntu.com/manpages/jammy/man5/sshd_config.5.html).

## 5. Luồng ứng dụng và backup dự kiến

Các thành phần dưới đây theo [contracts](contracts.md), chưa có nghiệm thu dịch vụ trong M1-01–09:

```mermaid
flowchart LR
    browser["Browser / curl"]
    subgraph svc["lab-svc 192.168.56.10 — dịch vụ dự kiến"]
        nginx["Nginx 80/443<br/>app.lab + status.lab"]
        app["Node.js / Express<br/>127.0.0.1:8000"]
        db["PostgreSQL<br/>127.0.0.1:5432"]
        backup["Dump + nội dung web<br/>/var/backups/notes"]
        nginx -->|"app.lab"| app
        app --> db
        db -->|"pg_dump dự kiến"| backup
    end
    bak["lab-bak<br/>/srv/backups/notes"]
    browser -->|"HTTP 80 / HTTPS 443"| nginx
    backup -->|"rsync qua SSH 2222 dự kiến"| bak
```

| Thành phần | Owner | Bàn giao cần hoàn thiện |
|---|---|---|
| Nginx, hai virtual host, HTTPS | M2 | Cổng `80/443`, TLS và site status |
| Node.js / Express, `notes-app` | M3 | Chỉ nghe `127.0.0.1:8000`, API và systemd unit |
| PostgreSQL, backup/restore/rsync | M4 | DB chỉ nghe `127.0.0.1:5432`; tài khoản backup riêng, retention và restore thật |
| Deploy, health-check, cảnh báo, menu | M5 | Tích hợp dịch vụ theo tên/port trong contracts; không suy ra E2E từ scaffold/toolkit |

Đường SSH backup `.10 → .11` độc lập với đường bastion `.11 → .10`. Khóa quản trị trên host không phải khóa backup tự động của M4. Thay đổi các giá trị đã chốt cần PR và owner bị ảnh hưởng review.

## 6. Cấu hình trong repo và cách tái hiện

| Nguồn | Mục đích |
|---|---|
| `infra/vm/New-LabVM.ps1`, `autoinstall.yaml.tpl` | Tạo VM mới và chuẩn bị cài Ubuntu; không ghi đè VM có sẵn |
| `infra/bootstrap/00-base.sh` | Đặt hostname, hosts và NAT/Host-only theo tên VM |
| `infra/bootstrap/03-clone-identity.sh` | Chỉ dùng một lần cho clone mới: reset định danh và SSH host key trước reboot |
| `infra/bootstrap/01-users-sudo.sh`, `02-disk-mount.sh` | Quản trị non-root và mount dữ liệu |
| `infra/vm/netplan/01-lab.yaml`, `infra/vm/hosts` | Mẫu mạng và ánh xạ hostname; đối chiếu interface thực tế |
| `infra/inventory/hosts.ini` | Danh sách IP/vai trò; inventory không tự triển khai bastion |
| `infra/inventory/ssh_config.example` | Mẫu SSH client trên host, gồm ProxyJump và đường trực tiếp |
| `security/ssh/sshd_config.d/90-bastion-admin.conf` | Ngoại lệ forwarding M1-09, chỉ cài trên `lab-bak` |
| `security/ssh/sshd_config.d/99-hardening.conf` | Chính sách xác thực SSH M1-05 trên cả hai VM |
| `security/firewall/`, `security/fail2ban/`, `security/auditd/`, `security/lynis/` | Policy và hướng dẫn các mốc bảo mật |

Khi dựng lại từ đầu, giữ `lab-svc` tắt trong lần boot đầu của clone `lab-bak`, đổi IP sang `.11` và reset định danh rồi reboot. Chỉ chạy đồng thời khi hostname/IP, machine-id, SSH host key, cloud-init instance ID, UUID VDI và MAC đã khác nguồn. Xem [checklist M1-01](04-m1-checklist-ngay-dau.md) và [hướng dẫn chia sẻ VM](05-chia-se-vm-virtualbox.md).

Lưu bằng chứng có hostname, thời gian, boot ID và kết quả thực tế vào `docs/evidence/`. Giữ snapshot các mốc trước, shutdown sạch trước khi tạo snapshot nghiệm thu mới. Không đưa private key, mật khẩu, bản installer có credential hoặc VM image vào repo.
