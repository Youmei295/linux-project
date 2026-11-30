# Chương 1 — Tổng quan và hạ tầng

**Người viết:** M5 — `[ĐIỀN: Họ tên, MSSV]`
**Trạng thái:** `[~]` bản nháp, còn placeholder
**Vị trí ghép:** `docs/report/00-tong-quan.md`

---

## 1.1. Mục tiêu và phạm vi

Đồ án xây dựng một hệ thống ghi chú (Notes App) hoàn chỉnh trên hạ tầng Linux gồm **hai máy ảo**:
`lab-svc` đóng vai trò máy dịch vụ và `lab-bak` đóng vai trò máy nhận bản sao lưu. Hệ thống được
triển khai theo ba thành phần bắt buộc của đề: (1) Hạ tầng, Web và Bảo mật; (2) Ứng dụng và CSDL;
(3) Vận hành và Tự động hóa.

Phạm vi kỹ thuật gồm:

- Hai VM Ubuntu Server 22.04.5 LTS, mạng NAT + Host-only, IP tĩnh.
- Nginx làm reverse proxy cho hai virtual host `app.lab` và `status.lab`, TLS tự ký, redirect HTTP → HTTPS.
- Ứng dụng Node.js/Express chạy bằng systemd, đọc/ghi PostgreSQL qua role quyền tối thiểu.
- Bộ công cụ Bash: menu, deploy/rollback, backup/restore, health-check, cảnh báo, xoay vòng log.
- Backup tự động bằng systemd timer, rsync sang VM2, có checksum và retention.
- Gia cố bảo mật: UFW, SSH key-only, fail2ban, auditd, Lynis.

Bảng đối chiếu phạm vi với đề bài:

| Mục đề | Nội dung | Nơi trình bày |
|---|---|---|
| 1.1–1.3 | Môi trường, phân công, sản phẩm nộp | 1.3, Phụ lục B/C |
| 2.1–2.2 | Hệ thống, gia cố bảo mật | 1.4, Chương 3 |
| 2.3 | Sao lưu và khôi phục | Chương 6 |
| 2.4 | Tự động hóa, cảnh báo, shellcheck | Chương 7 |
| 3.1–3.3 | Kiến trúc, web, demo | 1.2, Chương 2, Chương 8 |
| 4.1–4.2 | Ứng dụng, CSDL, systemd | Chương 4, 5 |
| 5.1–5.2 | Bộ công cụ Bash, demo | Chương 7, 8 |
| 6 | TLS/HTTPS | Chương 2 |
| 11 | `/srv` mount, ≥2 VM | 1.4 |

`[BỔ SUNG: nêu ngắn gọn lý do nhóm chọn đề tài và mục tiêu học tập nếu giảng viên yêu cầu.]`

---

## 1.2. Kiến trúc tổng thể

Hệ thống có một luồng xử lý chính và một luồng vận hành:

```text
Người dùng / curl
      │ 80/443
      ▼
lab-svc (192.168.56.10)
  Nginx: app.lab, status.lab
      │ proxy_pass 127.0.0.1:8000
      ▼
  notes-app (systemd, Node.js/Express)
      │ DATABASE_URL
      ▼
  PostgreSQL 127.0.0.1:5432 (notesdb, role notes_app)

  /var/backups/notes ── rsync qua SSH 2222 ──► lab-bak (192.168.56.11)
                                                   /srv/backups/notes
```

Vai trò từng máy:

| Máy | Vai trò | Thành phần chính |
|---|---|---|
| `lab-svc` | Máy dịch vụ | Nginx, `notes-app`, PostgreSQL, bộ công cụ ops, backup local |
| `lab-bak` | Máy nhận backup / bastion | SSH 2222, user `backup`, `/srv/backups/notes`, fail2ban/auditd |
| Máy host | Quản trị | VirtualBox, SSH client, snapshot, trình duyệt/curl |

`[HÌNH 1.1 — Sơ đồ kiến trúc 2 VM và luồng request/backup]`
Gợi ý file: `docs/evidence/01-system/` hoặc chụp lại sơ đồ trong `docs/architecture.md`.
Chú thích: “Hình 1.1 — Luồng curl → Nginx → notes-app → PostgreSQL; backup đi từ lab-svc sang lab-bak qua SSH/rsync.”

Các đặc điểm thiết kế đáng nêu:

- Ứng dụng và CSDL **chỉ nghe loopback** (`127.0.0.1`), không mở trực tiếp ra mạng lab.
- Nginx là điểm vào duy nhất cho HTTP/HTTPS; `status.lab` tách khỏi ứng dụng để kiểm tra web độc lập.
- Backup được đẩy sang VM2 để không phụ thuộc cùng một máy với dữ liệu chính.
- Toàn bộ thao tác vận hành đi qua Bash toolkit, có log và rollback.

`[BỔ SUNG: nếu nhóm dùng ProxyJump/bastion, thêm 1–2 câu và hình từ evidence M1-09.]`

---

## 1.3. Phân công thành viên

`[ĐIỀN: họ tên và MSSV thật của 5 thành viên]`

| Mã | Họ tên | MSSV | Vai trò | Phần báo cáo chính |
|---|---|---|---|---|
| M1 | `[ĐIỀN]` | `[ĐIỀN]` | Hạ tầng, mạng, UFW, SSH, fail2ban SSH, auditd, Lynis | Chương 3, Phụ lục A |
| M2 | `[ĐIỀN]` | `[ĐIỀN]` | Nginx, 2 vhost, TLS, bảo mật web, fail2ban web | Chương 2 |
| M3 | `[ĐIỀN]` | `[ĐIỀN]` | Ứng dụng Node.js/Express, systemd, env | Chương 4 |
| M4 | `[ĐIỀN]` | `[ĐIỀN]` | PostgreSQL, role, backup/restore, rsync, timer | Chương 5, 6 |
| M5 | `[ĐIỀN]` | `[ĐIỀN]` | Menu, deploy/rollback, health-check, alert, rotate log, CI, repo | Chương 1, 7, 8 |

Ánh xạ 5 thành viên lên 3 thành phần bắt buộc:

| Thành phần đề bài | Thành viên | Chương |
|---|---|---|
| 1 — Hạ tầng, Web & Bảo mật | M1, M2 | 1, 2, 3 |
| 2 — Ứng dụng & CSDL | M3, M4 | 4, 5 |
| 3 — Vận hành & Tự động hóa | M4, M5 | 6, 7 |

Cách phối hợp:

- Mỗi vùng thư mục có owner chính theo `docs/06-file-ownership.md`; thay đổi qua PR nhỏ.
- M1 là technical lead, chốt hợp đồng và điều phối tích hợp; M5 là repo maintainer/release manager.
- Bằng chứng của ai người đó giữ; M5 tổng hợp Chương 7 và đóng gói.

`[BỔ SUNG: chèn 1 câu về số buổi họp/sync nếu cần.]`

---

## 1.4. Hạ tầng và hệ điều hành

Thông số hạ tầng:

| Thuộc tính | `lab-svc` | `lab-bak` |
|---|---|---|
| Hệ điều hành | Ubuntu Server 22.04.5 LTS | Ubuntu Server 22.04.5 LTS |
| Hostname | `lab-svc` | `lab-bak` |
| IP Host-only | `192.168.56.10/24` (`enp0s8`) | `192.168.56.11/24` (`enp0s8`) |
| NAT | `enp0s3` (DHCP) | `enp0s3` (DHCP) |
| SSH | Cổng `2222`, key-only, không root | Cổng `2222`, key-only, không root |
| Tài khoản quản trị | `admin` (non-root, sudo cần mật khẩu) | `admin` (non-root, sudo cần mật khẩu) |
| `/srv/data`, `/srv/backup` | ext4, mount qua `/etc/fstab` bằng UUID | ext4, mount qua `/etc/fstab` bằng UUID |
| Snapshot | `base-clean`, `[ĐIỀN: bastion-ready/pre-demo]` | `base-clean`, `[ĐIỀN]` |
| vCPU / RAM | `[ĐIỀN: xác nhận từ VM, baseline 1 vCPU/1024 MiB]` | `[ĐIỀN]` |
| Dung lượng `/` | `[ĐIỀN: ví dụ 20 GB, còn ~13 GB trống]` | `[ĐIỀN]` |

Các điểm đã kiểm chứng:

- `hostname -s` trả đúng tên máy; `ip -br a` có IP Host-only đúng.
- `sudo sshd -T` cho `port 2222`, `permitrootlogin no`, `passwordauthentication no`.
- `findmnt /srv/data` và `/srv/backup` là ext4, có UUID trong `/etc/fstab`.
- UFW mặc định deny incoming, allow outgoing; chỉ mở SSH/web theo nguồn.
- Không có file transaction `pending` của UFW/SSH; `systemctl --failed` rỗng.

`[HÌNH 1.2 — hostnamectl + ip -br a trên lab-svc]`
Gợi ý file: `docs/evidence/04-automation/m5-12-hostname-ip.png`
Chú thích: “Hình 1.2 — Hostname và hai interface NAT/Host-only của lab-svc.”

`[HÌNH 1.3 — Kết quả findmnt /srv/data /srv/backup]`
Gợi ý file: `docs/evidence/04-automation/m5-13-mounts.png`
Chú thích: “Hình 1.3 — Hai phân vùng dữ liệu/backup mount bằng UUID, còn sau reboot.”

`[BỔ SUNG: ảnh/trình bày sshd -T và ufw status verbose nếu Chương 3 chưa dùng.]`

---

## 1.5. Các bước xây dựng và quyết định then chốt

Thứ tự triển khai thực tế:

1. Tạo 2 VM, cài Ubuntu 22.04, đặt hostname, cấu hình NAT + Host-only, IP tĩnh.
2. Tạo tài khoản `admin`, SSH key, gia cố SSH, UFW nền, snapshot `base-clean`.
3. Mount `/srv/data`, `/srv/backup` qua `/etc/fstab`, kiểm tra sau reboot.
4. Cài Nginx, sinh cert tự ký, cấu hình 2 vhost, mở 443.
5. Cài PostgreSQL, tạo role `notes_app`, schema/seed, chỉ nghe localhost.
6. Tạo user `app`, `EnvironmentFile`, systemd unit, deploy app qua `deploy.sh`.
7. Cài bộ ops, timer backup/health, kiểm thử backup/restore/alert/rotate.
8. Gia cố bổ sung: fail2ban, auditd, Lynis; chạy smoke E2E và rollback drill.
9. Đóng gói báo cáo, README, script, config; snapshot `pre-demo`.

Các quyết định chính:

| Quyết định | Lựa chọn | Lý do | Tài liệu |
|---|---|---|---|
| Distro | Ubuntu Server 22.04.5 LTS | Ổn định, phù hợp đề, hệ sinh thái apt/systemd | ADR-0001 |
| Web server | Nginx | Reverse proxy gọn, cấu hình 2 vhost rõ, TLS đơn giản | ADR-0002 |
| Ứng dụng | Node.js/Express | Phù hợp đề, ít mã, dễ đọc/ghi PostgreSQL | `docs/contracts.md` |
| CSDL | PostgreSQL | Role/quyền tối thiểu, `pg_dump/pg_restore` mạnh | ADR-0003 |
| TLS | Self-signed | VM lab Host-only, không có tên miền công khai cho ACME | ADR-0004 |
| Backup | `pg_dump -Fc` + tar + rsync + timer | Đủ DB/web, có checksum/retention, tự động | ADR-0005 |
| Tự động hóa | Bash + systemd timer | Đúng yêu cầu đề, dễ kiểm chứng, không cần agent ngoài | Chương 7 |

`[BỔ SUNG: nêu 1–2 khó khăn thực tế và cách xử lý, ví dụ: user backup có sẵn home /var/backups; fail2ban ban nhầm khi thử key; đã sửa bằng usermod/unban.]`

---

## Checklist chương 1

- [ ] Điền tên/MSSV 5 thành viên.
- [ ] Chèn Hình 1.1 sơ đồ kiến trúc.
- [ ] Chèn Hình 1.2 hostname/IP.
- [ ] Chèn Hình 1.3 mount `/srv`.
- [ ] Điền cấu hình CPU/RAM/disk thật.
- [ ] Đối chiếu lại bảng mục đề 1.1–11.
