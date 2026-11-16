# M1-10 — Nội dung hạ tầng bàn giao cho M5

Người bàn giao: **Nguyễn Ngọc Tuân (M1)**. Tài liệu này cung cấp nội dung để M5 cập nhật `README.md` theo [file ownership](06-file-ownership.md); việc gửi nội dung không có nghĩa README đã được cập nhật hoặc PR đã merge.

Đầu ra chính của M1-10 là [runbook cài đặt từ đầu](runbooks/00-cai-dat-tu-dau.md). Runbook nối các bước M1-01–M1-09 thành quy trình có điều kiện đầu vào, kiểm tra và bàn giao tích hợp. Kết quả đã thực thi của từng mục nằm trong bảng dưới; không dùng các kết quả lịch sử này để khẳng định đã cài lại toàn bộ từ VM trắng trong M1-10.

## 1. Phạm vi đã có bằng chứng

| Mục | Nội dung bàn giao | Bằng chứng / đầu ra |
|---|---|---|
| M1-01 | Hai VM Ubuntu Server 22.04.5; NAT + Host-only, IP và định danh riêng; snapshot `base-clean` | [Biên bản M1-01](evidence/01-system/2026-11-12-m1-01.md) |
| M1-02 | `admin` non-root, SSH bằng khóa, sudo yêu cầu mật khẩu | [Biên bản M1-02](evidence/02-security/2026-11-12-m1-02.md) |
| M1-03 | `/srv/data` và `/srv/backup` là ext4, mount bằng UUID và còn sau reboot | [Biên bản M1-03](evidence/01-system/2026-11-12-m1-03.md) |
| M1-04 | UFW deny incoming/routed, allow outgoing; rule giới hạn theo nguồn/đích/interface | [Biên bản M1-04](evidence/02-security/2026-11-13-m1-04.md); delta bastion ở M1-09 |
| M1-05 | SSH `2222`, chỉ khóa, cấm root login, `MaxAuthTries 3`, `LoginGraceTime 30` | [Biên bản M1-05](evidence/02-security/2026-11-13-m1-05.md) |
| M1-06 | Jail SSH `maxretry=3`, `findtime=600`, `bantime=3600`; đã demo ban và gỡ ban thật | [Biên bản M1-06](evidence/02-security/2026-11-13-m1-06.md) |
| M1-07 | Audit `/etc/passwd`, `/etc/shadow` bằng `-p wa -k identity`; sự kiện thật trước/sau boot mới | [Biên bản M1-07](evidence/02-security/2026-11-13-m1-07.md) |
| M1-08 | Lynis trên cả hai VM: `69 → 70`, `254` test; sửa ba finding, còn warning `PKGS-7392` | [Biên bản M1-08](evidence/02-security/2026-11-14-m1-08.md) |
| M1-09 | Sơ đồ traffic; ProxyJump host → `lab-bak` → `lab-svc`; thử các forwarding bị cấm, rollback và reboot | [Biên bản M1-09](evidence/01-system/2026-11-15-m1-09.md), [kiến trúc](architecture.md) |
| M1-10 | Quy trình cài đặt từ VM trắng và nội dung hạ tầng gửi M5 | [Runbook cài đặt](runbooks/00-cai-dat-tu-dau.md), [kiểm tra M1-10](evidence/01-system/2026-11-15-m1-10.md) và tài liệu này |

Các biên bản ghi cả giới hạn và lượt thử chưa đạt. Điểm Lynis là số đo M1-08, không phải điểm đo mới của M1-09/M1-10. Audit `wa` theo dõi ý định ghi và thao tác thuộc tính, không theo dõi đọc; probe không ghi nội dung tài khoản. Demo fail2ban đã thử ban/gỡ ban, chưa chờ đủ một giờ để nghiệm thu tự hết hạn.

## 2. Đoạn đề xuất chèn vào README

Các đường dẫn trong khối sau tính từ **README ở gốc repo**, có thể sao chép nguyên khối nội dung Markdown sau khi M5 review. Trạng thái VM mô tả mốc M1-09 đã có evidence; kết quả kiểm tra mới hơn cần dẫn biên bản tương ứng.

```markdown
## Hạ tầng Linux — Nguyễn Ngọc Tuân (M1)

Hai VM Ubuntu Server 22.04.5 đã có bằng chứng nghiệm thu M1-01–M1-09. Runbook M1-10 tập hợp quy trình dựng nền từ VM trắng và các bước bàn giao tích hợp.

| Thuộc tính | `lab-svc` | `lab-bak` |
|---|---|---|
| Host-only | `192.168.56.10/24` | `192.168.56.11/24` |
| NAT ra Internet | `enp0s3` | `enp0s3` |
| Host-only interface | `enp0s8` | `enp0s8` |
| SSH quản trị | `admin`, cổng `2222`, khóa | `admin`, cổng `2222`, khóa |
| Mount ext4 bằng UUID | `/srv/data`, `/srv/backup` | `/srv/data`, `/srv/backup` |
| Vai trò nền | VM dịch vụ | VM nhận backup dự kiến, kiêm bastion |

UFW đang chặn mặc định traffic vào và routed. Trên `lab-svc`, SSH chỉ nhận từ host `192.168.56.1` và bastion `.11`; web `80/443` cho mạng lab. Trên `lab-bak`, SSH chỉ nhận từ host `.1` và máy service `.10`. Không mở app `8000`, PostgreSQL `5432` hay rsync daemon `873` ra LAN.

Quản trị dùng khóa SSH, cấm root/password login, sudo vẫn yêu cầu mật khẩu. Jail fail2ban SSH dùng 3 lần lỗi trong 10 phút, ban 1 giờ. Auditd theo dõi ghi/thuộc tính của `/etc/passwd` và `/etc/shadow`. Lynis M1-08 ghi nhận `69 → 70` trên từng VM sau khi sửa ba finding; vẫn còn cảnh báo cần theo dõi.

ProxyJump tùy chọn dùng luồng host → `lab-bak:2222` → `lab-svc:2222`, private key ở host và không forward agent. Giữ đường SSH trực tiếp từ host để phục hồi; đây không phải mô hình buộc mọi quản trị đi qua bastion. Snapshot nghiệm thu M1-09 là `bastion-ready` trên cả hai VM.

- [Cài đặt từ đầu và bàn giao tích hợp](docs/runbooks/00-cai-dat-tu-dau.md)
- [Sơ đồ mạng, chiều traffic và phạm vi triển khai](docs/architecture.md)
- [Cấu hình SSH client mẫu](infra/inventory/ssh_config.example)
- [Bảng M1-01–M1-10 và liên kết evidence](docs/15-m1-10-ban-giao-readme.md)
- [Bằng chứng ProxyJump, rollback và reboot M1-09](docs/evidence/01-system/2026-11-15-m1-09.md)

Các bằng chứng trên xác nhận phần hạ tầng Linux. Việc có mã nguồn web/app trong repo hoặc rule UFW `80/443` không chứng minh Nginx, app, PostgreSQL, backup/restore đã được triển khai và nghiệm thu E2E trên hai VM này. M2–M5 tiếp tục tích hợp theo runbook và ghi evidence riêng.
```

## 3. Những chỗ M5 cần đối chiếu khi tổng hợp

- **Trạng thái đầu README:** câu “các file app/DB/web/backup hiện là placeholder” đã quá rộng. Repo có mã Nginx/TLS và Node.js/Express; cần phân biệt mã nguồn đã có với dịch vụ đã triển khai trên VM và kết quả tích hợp đã đo.
- **Dòng `app/` trong cây thư mục:** đối chiếu `origin/main` tại `f2ce1059e49db9b6a761921cd13c616737d4867c`, mã là **Node.js/Express**: [package.json](https://github.com/Youmei295/linux-project/blob/f2ce1059e49db9b6a761921cd13c616737d4867c/app/package.json), [server.js](https://github.com/Youmei295/linux-project/blob/f2ce1059e49db9b6a761921cd13c616737d4867c/app/src/server.js), [notes-app.service](https://github.com/Youmei295/linux-project/blob/f2ce1059e49db9b6a761921cd13c616737d4867c/app/systemd/notes-app.service). `/api/notes` vẫn trả dữ liệu stub; `main` đã có Jest/Supertest, không còn lệnh test placeholder như nền nhánh M1-09. Có test app chưa chứng minh lưu PostgreSQL hoặc triển khai E2E trên hai VM. M3 xác nhận lựa chọn công nghệ và cập nhật hợp đồng/ADR liên quan trước khi mô tả app hoàn chỉnh.
- **README và mục lục docs:** thêm liên kết runbook M1-10 và bảng evidence ở trên; không sao chép credential, raw log hoặc đường dẫn private key thật vào nội dung công khai.
- **Tài nguyên:** mức `1 vCPU / 1024 MiB` mỗi VM đã dùng cho nghiệm thu nền. Khi thêm app/DB, đánh giá RAM theo tải thực tế; không coi cấu hình nền là cam kết đủ cho mọi bài demo.

## 4. Điểm bàn giao cho bước tích hợp

| Người nhận | Phần M1 đã chuẩn bị | Việc cần người nhận xác nhận |
|---|---|---|
| M2 | IP `lab-svc`, UFW cho web `80/443`, jail SSH tách riêng | Triển khai Nginx/TLS/hai vhost, kiểm tra config và curl, phối hợp jail web |
| M3 | `lab-svc`, SSH admin/sudo, nền mount và policy bảo mật | Triển khai app/systemd/env, xác nhận công nghệ và API thật; app chỉ nghe loopback theo hợp đồng |
| M4 | Mount dữ liệu; `.10 → .11:2222` được phép; `/srv/backups` trên `lab-bak` trỏ tới `/srv/backup` | Tạo tài khoản/quyền nhận backup, DB loopback, xác thực SSH riêng, rsync/retention/timer và restore drill |
| M5 | Runbook cài đặt, kiến trúc, inventory/SSH mẫu, evidence từng mục | Ghép README, điều phối deploy/health-check/demo và ghi kết quả E2E sau khi tích hợp |

Thông tin vận hành nền: service `ssh`, `ufw`, `fail2ban`, `auditd`; SSH/fail2ban dùng journal, audit log ở `/var/log/audit/audit.log`. Lynis là lượt scan có chủ đích; timer tự chạy đã được tắt trong nghiệm thu M1-08, không mô tả như dịch vụ giám sát liên tục. M5 xác nhận unit/path của các thành phần ứng dụng với owner tương ứng trước khi thêm vào health-check.

Giữ nguyên marker/digest của các mục trước. Sau khi thêm bastion, script UFW M1-04 có thể từ chối do delta có chủ ý; dùng quy trình kiểm tra/rollback M1-09 thay vì sửa marker để ép kết quả đạt. Hướng dẫn chi tiết và giới hạn đã ghi trong [runbook bastion](14-m1-09-bastion.md).
