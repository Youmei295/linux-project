# M5 — Báo cáo tổng hợp (bản nháp)

> Tổng hợp từ các file trong thư mục này. Không sửa trực tiếp file này; sửa file nguồn rồi tạo lại.

---

## Chương 1 — Tổng quan và hạ tầng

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

---

## Chương 7 — Tự động hóa, giám sát và cảnh báo

**Người viết:** M5 — `[ĐIỀN: Họ tên, MSSV]`
**Trạng thái:** `[~]` bản nháp, còn placeholder
**Vị trí ghép:** `docs/report/03-van-hanh-tu-dong-hoa.md`

---

## 7.1. Menu CLI

Bộ công cụ vận hành có một điểm vào duy nhất là `ops/bin/menu.sh`. Menu điều phối tới năm công cụ:
deploy, backup, restore, health-check và rotate log. Người dùng có thể chạy menu tương tác hoặc
gọi trực tiếp từng lệnh:

```bash
sudo bash ops/bin/menu.sh
sudo bash ops/bin/menu.sh healthcheck
sudo bash ops/bin/menu.sh backup --dry-run
sudo bash ops/bin/menu.sh restore --latest
sudo bash ops/bin/menu.sh rotate-log -f /var/log/nginx/access.log
```

Thiết kế đáng chú ý:

- Không truyền tham số: mở menu tương tác.
- Có tham số: chạy trực tiếp và **trả đúng mã lỗi** của công cụ con.
- Chọn restore: menu hỏi file backup, cho phép Enter để dùng bản mới nhất (`--latest`).
- Chọn rotate log: menu hỏi đường dẫn file log trước khi gọi công cụ.
- Lựa chọn sai không làm thoát chương trình; menu cảnh báo và hiển thị lại.
- Kiểm tra file công cụ tồn tại và có quyền thực thi trước khi gọi.

`[HÌNH 7.1 — Menu tương tác]`
Gợi ý file: `docs/evidence/04-automation/m5-01-menu.png`
Chú thích: “Hình 7.1 — Menu CLI hiển thị 5 chức năng và lựa chọn thoát.”

`[HÌNH 7.2 — Menu xử lý lựa chọn sai]`
Gợi ý file: `docs/evidence/04-automation/m5-02-menu-invalid.png`
Chú thích: “Hình 7.2 — Chọn `9` không làm crash; menu cảnh báo và quay lại.”

Cách chụp:

```bash
cd /home/admin/linux-project
sudo bash ops/bin/menu.sh
# chụp màn hình menu
# chọn 9 -> chụp cảnh báo
# chọn 4 -> chụp healthcheck
# chọn 0 -> thoát
```

`[BỔ SUNG: nếu muốn, chụp thêm menu.sh --help và menu.sh healthcheck chạy trực tiếp.]`

---

## 7.2. Deploy và rollback

`ops/bin/deploy.sh` triển khai app, web, systemd unit và bộ ops runtime theo một thứ tự an toàn:

1. Kiểm tra quyền root, lệnh cần thiết, `EnvironmentFile`, user `app`.
2. Backup app, Nginx, static, unit, ops và trạng thái timer hiện tại vào
   `/var/backups/notes/deploy/<timestamp>/`.
3. Copy app vào `/opt/notes-app/current`, chown `app:app`, chạy `npm ci --omit=dev`.
4. Copy Nginx config, snippets, 2 vhost; tạo symlink; copy trang status.
5. Cài systemd unit, `daemon-reload`, `enable`.
6. `nginx -t`; restart `notes-app`; reload Nginx; health-check `/healthz`.
7. Chạy smoke nếu dùng `--smoke`.
8. Cài ops runtime (`common.sh`, backup/restore/rsync, health/notify/rotate, config) và
   4 unit `notes-backup`/`notes-health`; enable hai timer.
9. Nếu bất kỳ bước nào lỗi: rollback app/web/unit/ops/timer về trạng thái trước đó.

Các chế độ:

```bash
sudo bash ops/bin/deploy.sh --dry-run
sudo bash ops/bin/deploy.sh
sudo bash ops/bin/deploy.sh --smoke
```

Điểm cần lưu ý khi demo:

- Deploy thành công sẽ ghi đè `/etc/notes-ops/thresholds.conf` từ repo; `ALERT_EMAIL` trở về
  `root@localhost`. Nếu vừa deploy, phải sửa lại email trước khi demo cảnh báo.
- Rollback không khôi phục dữ liệu PostgreSQL; chỉ khôi phục app/web/unit/ops.
- Backup rollback nằm trong `/var/backups/notes/deploy/<timestamp>/`.

`[HÌNH 7.3 — Deploy dry-run]`
Gợi ý file: `docs/evidence/04-automation/m5-03-deploy-dryrun.png`
Chú thích: “Hình 7.3 — Kế hoạch deploy, không thay đổi hệ thống.”

`[HÌNH 7.4 — Deploy rollback khi Nginx config lỗi]`
Gợi ý file: `docs/evidence/04-automation/m5-04-deploy-rollback.png`
Chú thích: “Hình 7.4 — `nginx -t` fail, deploy tự rollback, notes-app vẫn active.”

Cách chụp rollback (snapshot trước):

```bash
cd /home/admin/linux-project

tmp=$(mktemp -d)
cp -a web/nginx/. "$tmp/"
printf '\nthis_is_broken;\n' >> "$tmp/nginx.conf"

sudo WEB_SRC="$tmp" bash ops/bin/deploy.sh
echo "rc=$?"
rm -rf "$tmp"

systemctl is-active notes-app
curl -kfsS -H 'Host: app.lab' https://127.0.0.1/healthz
```

`[SỐ LIỆU: thời gian deploy/rollback thực tế, nếu muốn nêu.]`

---

## 7.3. Health-check và cảnh báo

`ops/bin/healthcheck.sh` kiểm tra trạng thái thực của hệ thống:

| Nhóm | Nội dung | Ngưỡng/cấu hình |
|---|---|---|
| CPU load | Load average 1 phút | `LOAD_THRESHOLD=2.0` |
| RAM | Phần trăm RAM đã dùng | `RAM_THRESHOLD=85` |
| Disk | Phần trăm dùng của `/` | `DISK_THRESHOLD=80` |
| Service | `nginx`, `notes-app`, `postgresql` | `ops/conf/services.conf` |
| Port | `80`, `443`, `8000`, `5432` | `ops/conf/services.conf` |
| PostgreSQL | `pg_isready` tới `DB_HOST:DB_PORT` | `127.0.0.1:5432` |

Khi có lỗi, script ghi log, gửi cảnh báo qua `notify.sh`, và trả mã `1`. Cảnh báo có cooldown
`ALERT_COOLDOWN_SECONDS=900` để không gửi lặp; trạng thái lưu tại `/var/lib/notes-lab/health.last`.

`notify.sh` thử theo thứ tự:

1. `msmtp` (email thật).
2. `mail`.
3. Ghi fallback vào `/var/log/notes-alerts.log` (hoặc `/tmp` nếu không ghi được).

Timer:

- `notes-health.timer`: chạy sau boot 2 phút, sau đó mỗi 5 phút.
- `notes-health.service`: `Type=oneshot`, chạy `/usr/local/bin/notes-healthcheck`.

`[HÌNH 7.5 — Healthcheck pass]`
Gợi ý file: `docs/evidence/04-automation/m5-05-healthcheck-pass.png`
Chú thích: “Hình 7.5 — Đủ 3 service, 4 port và PostgreSQL, rc=0.”

`[HÌNH 7.6 — Healthcheck fail và email cảnh báo]`
Gợi ý file: `docs/evidence/04-automation/m5-06-healthcheck-alert.png`
Chú thích: “Hình 7.6 — Dừng Nginx: healthcheck rc=1 và gửi email tới `[ĐIỀN: email đã che]`.”

Cách chụp:

```bash
sudo systemctl stop notes-health.timer
sudo rm -f /var/lib/notes-lab/health.last
sudo systemctl stop nginx
sudo /usr/local/bin/notes-healthcheck; echo "rc=$?"
sudo systemctl start nginx
sudo systemctl start notes-health.timer
```

Chụp thêm hộp thư nhận cảnh báo:

`[HÌNH 7.7 — Email cảnh báo]`
Gợi ý file: `docs/evidence/04-automation/m5-07-email-alert.png`
Chú thích: “Hình 7.7 — Email từ msmtp, tiêu đề `[Notes] Health-check failed`.”

`[BỔ SUNG: nếu demo không có email thật, nêu rõ fallback file log và lý do.]`

---

## 7.4. Xoay vòng log

`ops/bin/rotate-logs.sh` xoay một file log được chọn:

- Copy file hiện tại sang `<log>.<timestamp>`.
- Truncate file gốc để service tiếp tục ghi.
- Nén `.gz`.
- Giữ `N` thế hệ (`-n`, mặc định `LOG_RETENTION=7`).
- Xóa các thế hệ cũ hơn.
- Hỗ trợ `--dry-run` và `--help`.

Ví dụ:

```bash
sudo /usr/local/bin/notes-rotate-logs \
  -f /var/log/nginx/access.log -n 7
```

`[HÌNH 7.8 — Rotate log và danh sách thế hệ]`
Gợi ý file: `docs/evidence/04-automation/m5-08-rotate-log.png`
Chú thích: “Hình 7.8 — access.log được xoay, nén `.gz`, file gốc về 0 byte.”

Cách chụp:

```bash
sudo /usr/local/bin/notes-rotate-logs -f /var/log/nginx/access.log -n 7
sudo ls -lh /var/log/nginx/access.log*
```

`[SỐ LIỆU: số thế hệ còn lại sau khi chạy, nếu muốn nêu.]`

---

## 7.5. Shellcheck và CI

Toàn bộ script Bash trong repo giữ quy ước:

- Có shebang `#!/usr/bin/env bash`.
- `set -euo pipefail`.
- `trap` ERR/EXIT cho công cụ runtime.
- Có `--help`, `getopts` khi có tham số.
- Ghi log rõ từng bước.

CI GitHub Actions chạy:

- `shellcheck` toàn bộ `*.sh` không rỗng.
- `bash -n` toàn bộ script.
- `markdownlint` toàn bộ Markdown.
- Jest cho app; pytest nếu có.

Kết quả:

`[SỐ LIỆU: số script đã kiểm tra, ví dụ 20 script; shellcheck 0 lỗi.]`
`[BỔ SUNG: nếu còn cảnh báo SC2015 ở infra/bootstrap/01-users-sudo.sh, ghi rõ đó là info có sẵn từ M1 và lý do chấp nhận.]`

`[HÌNH 7.9 — Shellcheck output]`
Gợi ý file: `docs/evidence/04-automation/m5-09-shellcheck.png`
Chú thích: “Hình 7.9 — Shellcheck sạch trên bộ công cụ.”

`[HÌNH 7.10 — CI xanh trên GitHub Actions]`
Gợi ý file: `docs/evidence/04-automation/m5-10-ci.png`
Chú thích: “Hình 7.10 — Workflow CI Lint/Test chạy thành công trên `main`.”

Cách chụp:

```bash
sudo apt-get install -y shellcheck
cd /home/admin/linux-project
shellcheck $(find . -name '*.sh' -size +0c)
```

`[BỔ SUNG: dán link commit/PR và thời điểm chạy CI.]`

`[HÌNH 7.11 — Hai timer đang hoạt động]`
Gợi ý file: `docs/evidence/04-automation/m5-11-timers.png`
Chú thích: “Hình 7.11 — `notes-health.timer` và `notes-backup.timer` active; lần chạy kế tiếp hiển thị trong `systemctl list-timers`.”

Cách chụp:

```bash
systemctl list-timers --all --no-pager 'notes-*'
```

---

## 7.6. Bảng tổng hợp từng script

| Script | Mục đích | Tham số chính | Xử lý lỗi | Log/cảnh báo | Evidence |
|---|---|---|---|---|---|
| `ops/bin/menu.sh` | Menu CLI điều phối 5 công cụ | `deploy`, `backup`, `restore`, `healthcheck`, `rotate-log`, `--help` | `set -euo pipefail`, trap, kiểm tra file/tham số, trả mã lỗi | Log từng thao tác | `m5-01`, `m5-02` |
| `ops/bin/deploy.sh` | Deploy app/web/unit/ops, test → reload → rollback | `--dry-run`, `--smoke`, `--help` | Trap, rollback app/web/unit/ops/timer | Log từng bước, backup path | `m5-03`, `m5-04` |
| `ops/bin/healthcheck.sh` | CPU/RAM/disk/service/port/DB | `--no-alert`, `--help` | Trap, ngưỡng cấu hình, exit 1 khi fail | `notify.sh`, log, cooldown | `m5-05`, `m5-06` |
| `ops/bin/notify.sh` | Gửi cảnh báo | `-s`, `-m`, `-t`, `--help` | Fallback msmtp → mail → file | File log fallback | `m5-07` |
| `ops/bin/rotate-logs.sh` | Xoay/nén/retention log | `-f`, `-n`, `--dry-run`, `--help` | Trap, kiểm tra file/tham số | Log | `m5-08` |
| `ops/lib/common.sh` | Thư viện log/trap/lock | Không phải CLI | Trap ERR/EXIT, `require_root`, `require_cmd`, `with_lock` | Log chung | Mã nguồn |
| `ops/backup/backup.sh` | Backup DB + web + rsync | `--db`, `--web`, `--no-rsync`, `--dry-run`, `--help` | Trap, `flock`, kiểm tra đĩa | Log + journald | Chương 6 (M4) |
| `ops/backup/restore.sh` | Restore DB/web | `-f`, `--latest`, `--test-db`, `--yes`, `--dry-run`, `--help` | Trap, checksum trước restore | Log + journald | Chương 6 (M4) |

`[BỔ SUNG: nếu có script của M1/M2/M3 trong bảng, ghi rõ owner và link evidence tương ứng.]`

---

## Checklist chương 7

- [ ] Chụp menu + nhập sai + healthcheck từ menu.
- [ ] Chụp deploy dry-run.
- [ ] Chụp deploy rollback (snapshot trước).
- [ ] Chụp healthcheck pass.
- [ ] Chụp healthcheck fail + email.
- [ ] Chụp rotate log.
- [ ] Chụp shellcheck output.
- [ ] Chụp CI xanh.
- [ ] Điền số script/số lỗi shellcheck thực tế.
- [ ] Cập nhật bảng 7.6 nếu script thay đổi.

---

## Chương 8 — Demo và kết luận

**Người viết:** M5 — `[ĐIỀN: Họ tên, MSSV]`
**Trạng thái:** `[~]` bản nháp, còn placeholder
**Vị trí ghép:** `docs/report/05-ket-luan.md`

---

## 8.1. Kịch bản demo 12–15 phút

### Chuẩn bị trước demo

- Snapshot `pre-demo` cho cả hai VM.
- Hai VM đang chạy, SSH `admin` hoạt động.
- Terminal 1 trên `lab-svc`, Terminal 2 trên `lab-bak`, trình duyệt/curl trên host.
- Kiểm tra nhanh:

```bash
systemctl is-active notes-app nginx postgresql
systemctl list-timers --all --no-pager 'notes-*'
curl -kfsS -H 'Host: app.lab' https://127.0.0.1/healthz
curl -kfsS -H 'Host: status.lab' https://127.0.0.1/ | head -2
sudo /usr/local/bin/notes-healthcheck; echo "rc=$?"
sudo ls -lh /var/backups/notes | tail -3
```

- Chuẩn bị sẵn 1 email test; không hiển thị app password.
- **Không chạy deploy thành công sát giờ demo** nếu chưa sửa lại `ALERT_EMAIL` sau deploy.

### Phân vai

| Thời lượng | Nội dung | Người trình bày | Máy |
|---:|---|---|---|
| 1–2' | Mở hệ thống, UFW, dịch vụ | M1 | `lab-svc` |
| 2–3' | Luồng web → app → DB, 2 vhost, GET/POST | M2, M3 | `lab-svc` + host |
| 2' | fail2ban ban, auditd, Lynis | M1, M2 | `lab-svc`/`lab-bak` |
| 2–3' | Backup → checksum → rsync; hủy dữ liệu → restore | M4 | `lab-svc` → `lab-bak` |
| 1–2' | Menu, healthcheck alert, rotate log, rollback, shellcheck | M5 | `lab-svc` |
| 1' | Kết luận, hạn chế, hướng phát triển | M5 | — |

### Kịch bản lệnh chi tiết

#### 1. Hệ thống và bảo mật (1–2 phút)

```bash
hostname -s
systemctl is-active notes-app nginx postgresql
sudo ufw status verbose
ss -ltnp | grep -E ':(80|443|8000|5432)\b'
```

Nói: chỉ mở 22/2222 cho quản trị, 80/443 cho web; DB/app chỉ loopback.

#### 2. Luồng đầu-cuối (2–3 phút)

```bash
curl -kI -H 'Host: app.lab' https://127.0.0.1/
curl -kI -H 'Host: status.lab' https://127.0.0.1/
curl -kfsS -H 'Host: app.lab' https://127.0.0.1/healthz
curl -kfsS -H 'Host: app.lab' https://127.0.0.1/api/notes
curl -kfsS -X POST -H 'Host: app.lab' -H 'Content-Type: application/json' \
  -d '{"title":"Demo","body":"E2E"}' https://127.0.0.1/api/notes
```

Sau đó:

```bash
sudo -u postgres psql -d notesdb -c "SELECT id,title FROM notes ORDER BY id DESC LIMIT 3;"
```

#### 3. Bảo mật (2 phút)

- fail2ban SSH: demo ban thật theo runbook M1 (nếu đã chuẩn bị).
- auditd:

```bash
sudo ausearch -k identity -i | tail -n 20
```

- Lynis: nêu điểm `69 → 70`, 3 mục đã sửa, cảnh báo còn lại.

#### 4. Backup và restore (2–3 phút)

```bash
sudo /opt/notes-ops/backup/backup.sh
sudo ls -lh /var/backups/notes
sudo cat /var/backups/notes/*.sha256

sudo ssh -i /root/.ssh/notes_backup_ed25519 -p 2222 \
  -o UserKnownHostsFile=/root/.ssh/known_hosts_backup \
  backup@192.168.56.11 'ls -lh /srv/backups/notes'
```

Hủy dữ liệu có kiểm soát:

```bash
sudo -u postgres psql -d notesdb -c "
  DELETE FROM notes WHERE id = (SELECT id FROM notes ORDER BY id LIMIT 1);
  SELECT count(*) FROM notes;
"
```

Restore:

```bash
sudo systemctl stop notes-health.timer
sudo /opt/notes-ops/backup/restore.sh --latest --yes
sudo systemctl start notes-health.timer
sudo -u postgres psql -d notesdb -c 'SELECT count(*) FROM notes;'
```

`[SỐ LIỆU: số dòng trước/sau khi demo, ví dụ 4 → 3 → 4.]`

#### 5. Tự động hóa (1–2 phút)

```bash
sudo bash ops/bin/menu.sh
sudo systemctl stop nginx
sudo rm -f /var/lib/notes-lab/health.last
sudo /usr/local/bin/notes-healthcheck; echo "rc=$?"
sudo systemctl start nginx

sudo /usr/local/bin/notes-rotate-logs -f /var/log/nginx/access.log -n 7
sudo ls -lh /var/log/nginx/access.log*
```

Rollback (nếu đã chuẩn bị sẵn, không cần chạy lại nếu sát giờ):

```bash
tmp=$(mktemp -d)
cp -a web/nginx/. "$tmp/"
printf '\nthis_is_broken;\n' >> "$tmp/nginx.conf"
sudo WEB_SRC="$tmp" bash ops/bin/deploy.sh
rm -rf "$tmp"
```

#### 6. Kết luận (1 phút)

- Hệ thống chạy E2E, bảo mật, backup/restore, tự động hóa.
- Hạn chế: self-signed, chưa HA, email phụ thuộc msmtp, backup cùng Host-only.
- Hướng phát triển: monitoring tập trung, CI/CD, mã hóa backup, CA nội bộ, HA.

### Phương án dự phòng

- Nếu một bước demo lỗi: dừng, giải thích, dùng snapshot `pre-demo` để quay lại.
- Nếu email không gửi: trình bày fallback log và giải thích kênh msmtp đã cấu hình.
- Nếu `lab-bak` lỗi: vẫn demo backup local + restore; nêu phần offsite từ evidence.
- Không cài lại hệ thống trong lúc demo.

`[HÌNH 8.1 — Ảnh demo tổng thể]`
Gợi ý file: `docs/evidence/05-report-qa/demo-*.png`
Chú thích: “Hình 8.1 — Buổi demo trực tiếp: [ĐIỀN: nội dung ảnh].”

---

## 8.2. Kết luận

### Kết quả theo tiêu chí đề

| Tiêu chí | Trọng số | Kết quả | Minh chứng |
|---|---:|---|---|
| Hệ thống chạy được | 30% | `[ĐIỀN: E2E, 2 vhost, app + DB]` | Chương 1, 2, 4, 8 |
| Bảo mật | 20% | `[ĐIỀN: UFW, SSH, fail2ban, auditd, Lynis]` | Chương 3 |
| Sao lưu & khôi phục | 20% | `[ĐIỀN: backup + rsync + restore 4/4]` | Chương 6 |
| Tự động hóa | 15% | `[ĐIỀN: menu, deploy rollback, healthcheck, rotate, shellcheck]` | Chương 7 |
| Báo cáo & vấn đáp | 15% | `[ĐIỀN: báo cáo 6–12 trang, Q&A]` | Báo cáo + Phụ lục D |

### Hạn chế

- Chứng chỉ TLS tự ký nên trình duyệt cảnh báo; phù hợp lab nhưng không dùng production.
- Chưa có HA; `lab-svc` là single point of failure.
- Backup offsite nằm trong cùng mạng Host-only, chưa phải disaster recovery thật.
- Cảnh báo phụ thuộc cấu hình msmtp; nếu SMTP lỗi thì chỉ còn fallback file.
- Một số script của M1/M2/M3 chưa đồng nhất hoàn toàn chuẩn `getopts`/`--help` như bộ ops.

### Hướng phát triển

- Thêm monitoring tập trung (Prometheus/Grafana hoặc Loki) và dashboard.
- CI/CD tự động deploy lên VM lab; kiểm thử smoke sau deploy.
- Mã hóa bản backup trước khi rsync; quản lý khóa tập trung.
- Dùng CA nội bộ thay self-signed; tự động gia hạn.
- Tách DB/app ra máy riêng hoặc dựng cụm HA; backup sang vị trí ngoài mạng lab.

### Bài học

`[BỔ SUNG: 2–3 bài học thực tế, ví dụ: kiểm tra user hệ thống có sẵn trước khi đặt SSH key; fail2ban có thể ban nhầm khi cấu hình key; deploy phải rollback cả quyền file tĩnh; luôn snapshot trước drill.]`

---

## Checklist chương 8

- [ ] Điền phân vai và thời lượng thực tế.
- [ ] Điền số liệu backup/restore thực tế.
- [ ] Chèn ảnh demo có chú thích.
- [ ] Điền kết quả 5 tiêu chí.
- [ ] Rà lại hạn chế/hướng phát triển cho khớp báo cáo.

---

## Phụ lục B — Lệnh kiểm tra và tái tạo nhanh

**Người viết:** M5 — `[ĐIỀN: Họ tên, MSSV]`
**Trạng thái:** `[~]`
**Vị trí ghép:** cuối báo cáo, trước Phụ lục C/D.

> Chỉ giữ lệnh đã chạy thật trên hệ thống. Không dán mật khẩu, app password,
> private key hoặc hash mật khẩu vào phụ lục.

---

## B.1. Trên `lab-svc` — trạng thái hệ thống

```bash
hostname -s
systemctl is-active notes-app nginx postgresql
systemctl list-timers --all --no-pager 'notes-*'

ss -ltnp | grep -E ':(80|443|8000|5432)\b'
```

Kỳ vọng:

```text
lab-svc
active
active
active
notes-health.timer
notes-backup.timer
127.0.0.1:8000
127.0.0.1:5432
0.0.0.0:80
0.0.0.0:443
```

`[SỐ LIỆU: dán output thật hoặc ảnh m5-11-timers.png.]`

## B.2. Kiểm tra web, TLS và ứng dụng

```bash
sudo nginx -t

curl -kI -H 'Host: app.lab' https://127.0.0.1/
curl -kI -H 'Host: status.lab' https://127.0.0.1/

curl -kfsS -H 'Host: app.lab' https://127.0.0.1/healthz
curl -kfsS -H 'Host: app.lab' https://127.0.0.1/api/notes
```

Kỳ vọng:

- `nginx -t` OK.
- `app.lab` trả 200/301 hợp lệ; `status.lab` 200.
- `/healthz` trả `{"status":"ok","framework":"nodejs"}`.
- `/api/notes` trả JSON array.

## B.3. Kiểm tra CSDL

```bash
cd /tmp

sudo -u postgres psql -d notesdb -c '\dt'
sudo -u postgres psql -d notesdb -c 'SELECT count(*) FROM notes;'
sudo -u postgres psql -d notesdb -c '\du notes_app'

PGPASSWORD='[ĐIỀN: mật khẩu lab]' psql -h 127.0.0.1 -U notes_app -d notesdb \
  -c 'SELECT count(*) FROM notes;'
```

Kỳ vọng: bảng `notes`, role `notes_app` không có quyền admin, truy vấn qua TCP localhost OK.

## B.4. Kiểm tra bảo mật

```bash
sudo ufw status verbose
sudo sshd -T | grep -E '^(port|permitrootlogin|passwordauthentication|maxauthtries|logingracetime) '

sudo fail2ban-client status sshd
sudo fail2ban-client get sshd maxretry
sudo fail2ban-client get sshd findtime
sudo fail2ban-client get sshd bantime

sudo auditctl -l | grep identity
sudo ausearch -k identity -i | tail -n 20

sudo lynis show details 2>/dev/null | head
```

`[SỐ LIỆU: dán 3–7 dòng quan trọng, không dán toàn bộ log.]`

## B.5. Backup và restore

```bash
# Trạng thái backup
sudo ls -lh /var/backups/notes
sudo find /var/backups/notes -maxdepth 1 -name '*.sha256' -exec cat {} +

# Kiểm tra đường truyền/SSH mà không tạo file
sudo /opt/notes-ops/backup/backup.sh --dry-run

# Restore vào DB tạm (không phá DB thật)
sudo /opt/notes-ops/backup/restore.sh --latest --test-db notesdb_check --yes
cd /tmp
sudo -u postgres psql -d notesdb_check -c 'SELECT count(*) FROM notes;'
```

## B.6. Kiểm tra bản offsite trên `lab-bak`

Lệnh gõ trên `lab-svc`:

```bash
sudo ssh -i /root/.ssh/notes_backup_ed25519 -p 2222 \
  -o BatchMode=yes -o IdentitiesOnly=yes \
  -o UserKnownHostsFile=/root/.ssh/known_hosts_backup \
  backup@192.168.56.11 \
  'hostname; ls -lh /srv/backups/notes; cd /srv/backups/notes && sha256sum -c notes-*.sha256'
```

Kỳ vọng: `lab-bak`, file backup + checksum, `OK`.

## B.7. Bộ công cụ vận hành

```bash
sudo bash ops/bin/menu.sh --help
sudo bash ops/bin/menu.sh healthcheck
sudo /usr/local/bin/notes-healthcheck; echo "rc=$?"

sudo /usr/local/bin/notes-rotate-logs -f /var/log/nginx/access.log -n 7
sudo ls -lh /var/log/nginx/access.log*
```

## B.8. Shellcheck và CI

```bash
cd /home/admin/linux-project
shellcheck $(find . -name '*.sh' -size +0c)
```

`[SỐ LIỆU: số script, số lỗi/cảnh báo.]`

## B.9. Tái tạo nhanh từ repo

```bash
cd /home/admin/linux-project
git fetch origin
git switch main
git pull --ff-only

sudo bash web/nginx/apply.sh --dry-run
sudo bash web/nginx/apply.sh

sudo bash ops/bin/deploy.sh --dry-run
sudo bash ops/bin/deploy.sh
```

`[BỔ SUNG: nêu các bước chuẩn bị DB/user/env nếu người đọc dựng từ VM trắng; tham chiếu runbook 00.]`

---

## Checklist phụ lục B

- [ ] Mỗi lệnh đã chạy thật, không chép từ tài liệu.
- [ ] Có ghi máy chạy cho lệnh SSH/remote.
- [ ] Không có mật khẩu/app password/private key.
- [ ] Output dài đã rút gọn hoặc đưa vào evidence.

---

## Hướng dẫn chụp minh chứng cho báo cáo M5

**Người viết:** M5 — `[ĐIỀN: Họ tên, MSSV]`
**Phạm vi:** Chương 1, Chương 7, Chương 8, Phụ lục B.
**Thư mục lưu:** `docs/evidence/04-automation/` (M5), dùng lại evidence M1–M4 khi đã có.

---

## 1. Nguyên tắc chung

1. Mỗi ảnh phải thấy **prompt + hostname + lệnh + kết quả**, không chỉ kết quả.
2. Ảnh phải có **chú thích**: máy nào, lệnh nào, thời điểm, kết quả.
3. Không chụp:
   - mật khẩu, app password, `DATABASE_URL` đầy đủ;
   - private key, `authorized_keys` chứa key thật;
   - nội dung `/etc/msmtprc`.
4. Nếu cần chứng minh file nhạy cảm, chỉ chụp `ls -l` (quyền/owner), không chụp nội dung.
5. Output dài: lưu file `.txt` bằng `tee`, trong báo cáo chỉ trích 3–7 dòng.
6. Tên file theo mẫu `m5-XX-ten-ngan.png` hoặc `.txt`.
7. Mỗi ảnh nên có độ phân giải đủ đọc; phóng terminal trước khi chụp.
8. Ghi lại **thời điểm chụp** vào `README.md` của thư mục evidence.

## 2. Cấu trúc thư mục

```text
docs/evidence/04-automation/
├── README.md
├── m5-01-menu.png
├── m5-02-menu-invalid.png
├── m5-14-menu-healthcheck.png
├── m5-03-deploy-dryrun.png
├── m5-15-deploy-success.png
├── m5-04-deploy-rollback.png
├── m5-05-healthcheck-pass.png
├── m5-06-healthcheck-alert.png
├── m5-07-email-alert.png
├── m5-11-timers.png
├── m5-08-rotate-log.png
├── m5-09-shellcheck.png
└── m5-10-ci.png
```

## 3. Chương 1 — Tái sử dụng evidence M1

Không cần chụp lại toàn bộ. Lấy từ các thư mục đã có:

| Hình | Nội dung | Nguồn |
|---|---|---|
| 1.1 | Sơ đồ 2 VM | `docs/architecture.md` (chụp/export sơ đồ) |
| 1.2 | Hostname + IP | Chụp mới trên `lab-svc` |
| 1.3 | Mount `/srv/data`, `/srv/backup` | Chụp mới trên `lab-svc` |
| 1.4 | SSH/UFW (nếu cần) | `docs/evidence/02-security/2026-11-13_lab-svc_*.png` |

### E1.2 — Hostname và IP

```bash
hostname -s
ip -br a
```

Ảnh: `docs/evidence/04-automation/m5-12-hostname-ip.png`
Chú thích: “Hình 1.2 — `lab-svc`, `enp0s3` NAT và `enp0s8` 192.168.56.10/24.”

### E1.3 — Mount dữ liệu

```bash
findmnt -rn -M /srv/data   -o TARGET,SOURCE,FSTYPE,UUID
findmnt -rn -M /srv/backup -o TARGET,SOURCE,FSTYPE,UUID
grep -E 'srv/(data|backup)' /etc/fstab
```

Ảnh: `m5-13-mounts.png`
Chú thích: “Hình 1.3 — Hai phân vùng ext4 mount bằng UUID, có entry fstab.”

---

## 4. Chương 7 — Minh chứng bắt buộc

### M5-01 — Menu tương tác

```bash
cd /home/admin/linux-project
sudo bash ops/bin/menu.sh
```

Chụp màn hình menu đầy đủ 5 mục + `0) Thoát`.

Ảnh: `m5-01-menu.png`
Chú thích: “Hình 7.1 — Menu CLI điều phối 5 công cụ.”

### M5-02 — Menu xử lý nhập sai

Trong menu, chọn `9`.

Chụp dòng `Lựa chọn không hợp lệ: 9` và menu hiện lại (không crash).

Ảnh: `m5-02-menu-invalid.png`

### M5-03 — Menu gọi healthcheck

Trong menu, chọn `4`.

Chụp output healthcheck và quay lại menu.

Ảnh: `m5-14-menu-healthcheck.png`

### M5-04 — Deploy dry-run

```bash
sudo bash ops/bin/deploy.sh --dry-run
```

Ảnh: `m5-03-deploy-dryrun.png`
Chú thích: “Hình 7.3 — Kế hoạch deploy, không thay đổi file/dịch vụ.”

### M5-05 — Deploy thành công

```bash
sudo bash ops/bin/deploy.sh 2>&1 | tee /tmp/m5-deploy.log
echo "rc=${PIPESTATUS[0]}"
```

Chụp đoạn cuối:

```text
Deploy v0 thành công
rc=0
```

Ảnh: `m5-15-deploy-success.png`

Lưu ý: deploy thành công ghi đè `ALERT_EMAIL`; sau deploy phải sửa lại:

```bash
sudo sed -i 's|^ALERT_EMAIL=.*|ALERT_EMAIL="[ĐIỀN: email thật]"|' /etc/notes-ops/thresholds.conf
```

### M5-06 — Deploy rollback

Snapshot trước, rồi:

```bash
cd /home/admin/linux-project

tmp=$(mktemp -d)
cp -a web/nginx/. "$tmp/"
printf '\nthis_is_broken;\n' >> "$tmp/nginx.conf"

sudo WEB_SRC="$tmp" bash ops/bin/deploy.sh 2>&1 | tee /tmp/m5-rollback.log
echo "rc=${PIPESTATUS[0]}"
rm -rf "$tmp"

systemctl is-active notes-app
curl -kfsS -H 'Host: app.lab' https://127.0.0.1/healthz
```

Chụp:

- dòng `nginx: ... test failed`;
- dòng `Deploy lỗi, bắt đầu rollback...`;
- `Rollback hoàn tất`;
- `notes-app` active và `/healthz` 200.

Ảnh: `m5-04-deploy-rollback.png`
Chú thích: “Hình 7.4 — Cấu hình Nginx cố tình lỗi, deploy rollback, dịch vụ vẫn chạy.”

### M5-07 — Healthcheck pass

```bash
sudo /usr/local/bin/notes-healthcheck; echo "rc=$?"
```

Chụp đủ 3 service + 4 port + PostgreSQL + `rc=0`.

Ảnh: `m5-05-healthcheck-pass.png`

### M5-08 — Healthcheck fail + cảnh báo

```bash
sudo systemctl stop notes-health.timer
sudo rm -f /var/lib/notes-lab/health.last
sudo systemctl stop nginx
sudo /usr/local/bin/notes-healthcheck; echo "rc=$?"
sudo systemctl start nginx
sudo systemctl start notes-health.timer
```

Chụp:

- `FAIL: service=nginx không active`
- `FAIL: port=80/443 không listening`
- `rc=1`
- dòng `notes-notify ... Đã gửi cảnh báo qua msmtp`

Ảnh: `m5-06-healthcheck-alert.png`

### M5-09 — Email cảnh báo

Mở hộp thư người nhận, chụp tiêu đề và nội dung ngắn.

Ảnh: `m5-07-email-alert.png`
Chú thích: “Hình 7.7 — Email cảnh báo từ msmtp; địa chỉ người nhận đã che một phần nếu cần.”

Không chụp mật khẩu/app password.

### M5-10 — Timer

```bash
systemctl list-timers --all --no-pager 'notes-*'
```

Ảnh: `m5-11-timers.png`
Chú thích: “Hình 7.5 — notes-health.timer và notes-backup.timer đang active.”

### M5-11 — Rotate log

```bash
sudo /usr/local/bin/notes-rotate-logs -f /var/log/nginx/access.log -n 7
sudo ls -lh /var/log/nginx/access.log*
```

Chụp cả lệnh và danh sách `.gz`.

Ảnh: `m5-08-rotate-log.png`

### M5-12 — Shellcheck

```bash
sudo apt-get install -y shellcheck
cd /home/admin/linux-project
shellcheck $(find . -name '*.sh' -size +0c) 2>&1 | tee /tmp/m5-shellcheck.log
echo "rc=${PIPESTATUS[0]}"
```

Chụp:

- lệnh chạy;
- kết quả (nếu sạch: không output, `rc=0`);
- nếu còn `SC2015` ở `infra/bootstrap/01-users-sudo.sh`, chụp rõ và ghi chú “info có sẵn từ M1”.

Ảnh: `m5-09-shellcheck.png`

### M5-13 — CI xanh

Mở GitHub → repo → **Actions** → workflow gần nhất trên `main`.
Chụp danh sách job `Lint` và `Test` đều xanh.

Ảnh: `m5-10-ci.png`
Chú thích: “Hình 7.10 — CI shellcheck/bash -n/markdownlint và test app chạy thành công.”

---

## 5. Chương 8 — Ảnh demo

| Ảnh | Nội dung | Cách lấy |
|---|---|---|
| 8.1 | Toàn cảnh demo | Chụp màn hình buổi demo |
| 8.2 | Luồng web/API | Chụp terminal `curl` 2 vhost + POST/GET |
| 8.3 | Backup → restore | Chụp `backup.sh`, `restore.sh`, `SELECT count(*)` |
| 8.4 | Cảnh báo | Chụp healthcheck fail + email |
| 8.5 | Rollback | Chụp deploy lỗi → rollback |

Lưu tại `docs/evidence/05-report-qa/` hoặc `04-automation/`, ghi rõ trong Phụ lục C.

---

## 6. Mẫu `README.md` cho thư mục evidence

```markdown
# Evidence M5 — Tự động hóa

Chụp ngày: `[ĐIỀN: dd/mm/yyyy]` trên `lab-svc` / `lab-bak`.

| Mã | Nội dung | File | Ghi chú |
|---|---|---|---|
| M5-01 | Menu tương tác | `m5-01-menu.png` | 5 chức năng |
| M5-02 | Menu nhập sai | `m5-02-menu-invalid.png` | Chọn 9, không crash |
| M5-03 | Menu healthcheck | `m5-14-menu-healthcheck.png` | Chọn 4 |
| M5-04 | Deploy dry-run | `m5-03-deploy-dryrun.png` | Không thay đổi |
| M5-05 | Deploy thành công | `m5-15-deploy-success.png` | rc=0 |
| M5-06 | Deploy rollback | `m5-04-deploy-rollback.png` | nginx -t fail |
| M5-07 | Healthcheck pass | `m5-05-healthcheck-pass.png` | rc=0 |
| M5-08 | Healthcheck fail | `m5-06-healthcheck-alert.png` | rc=1, email |
| M5-09 | Email cảnh báo | `m5-07-email-alert.png` | msmtp 250 |
| M5-10 | Timer | `m5-11-timers.png` | 2 timer active |
| M5-11 | Rotate log | `m5-08-rotate-log.png` | .gz + retention |
| M5-12 | Shellcheck | `m5-09-shellcheck.png` | 0 lỗi / ghi chú |
| M5-13 | CI | `m5-10-ci.png` | Lint + Test xanh |
```

---

## 7. Checklist trước khi chốt

- [ ] Mỗi ảnh có hostname và lệnh, không chỉ output.
- [ ] Không lộ mật khẩu/app password/private key.
- [ ] Ảnh healthcheck fail có `rc=1` và email.
- [ ] Ảnh rollback có `nginx -t` fail + rollback + app active.
- [ ] Ảnh timer có cả `notes-health.timer` và `notes-backup.timer`.
- [ ] Ảnh shellcheck có mã lệnh và kết quả.
- [ ] Ảnh CI có tên workflow và trạng thái xanh.
- [ ] Đã cập nhật `README.md` evidence.
- [ ] Đã đối chiếu số liệu trong Chương 1/7/8 với ảnh.

---

## Lệnh tạo kết quả để chụp minh chứng M5

**Máy chạy:** `lab-svc`, trừ khi ghi rõ `lab-bak` hoặc host.
**Thư mục lưu ảnh:** `docs/evidence/04-automation/`
**Lưu ý:** trước mỗi ảnh nên `clear` để màn hình sạch, và chụp cả **prompt + lệnh + kết quả**.

---

## 0. Chuẩn bị

```bash
ssh -p 2222 admin@192.168.56.10
hostname -s
cd /home/admin/linux-project

mkdir -p docs/evidence/04-automation
```

Kiểm tra hệ thống đang ổn trước khi chụp:

```bash
systemctl is-active notes-app nginx postgresql
systemctl list-timers --all --no-pager 'notes-*'

curl -kfsS -H 'Host: app.lab' https://127.0.0.1/healthz
curl -kfsS -H 'Host: status.lab' https://127.0.0.1/ | head -3

sudo /usr/local/bin/notes-healthcheck; echo "rc=$?"
```

Nếu có mục nào fail, sửa trước khi chụp.

---

## 1. Menu — M5-01, M5-02, M5-03

```bash
cd /home/admin/linux-project
sudo bash ops/bin/menu.sh
```

Thứ tự thao tác:

1. Chụp màn hình menu đầy đủ → `m5-01-menu.png`.
2. Chọn `9` → chụp cảnh báo `Lựa chọn không hợp lệ` → `m5-02-menu-invalid.png`.
3. Chọn `4` healthcheck → chụp output và menu quay lại → `m5-14-menu-healthcheck.png`.
4. Chọn `0` thoát.

Ảnh cần thấy rõ prompt `admin@lab-svc`, lệnh `sudo bash ops/bin/menu.sh`, và nội dung menu.

---

## 2. Deploy dry-run — M5-04

```bash
cd /home/admin/linux-project
sudo bash ops/bin/deploy.sh --dry-run
```

Chụp toàn bộ phần kế hoạch:

```text
App: ... -> /opt/notes-app/current
Nginx: ... -> /etc/nginx
Ops: ... -> /opt/notes-ops, /usr/local/bin, ...
Timers: notes-backup.timer notes-health.timer
Dry-run: true
```

Ảnh: `m5-03-deploy-dryrun.png`

---

## 3. Deploy thành công — M5-05 (tùy chọn)

Chỉ chạy nếu cần ảnh deploy thành công. **Deploy sẽ ghi đè `ALERT_EMAIL`**, phải sửa lại sau.

```bash
cd /home/admin/linux-project
sudo bash ops/bin/deploy.sh 2>&1 | tee /tmp/m5-deploy.log
echo "rc=${PIPESTATUS[0]}"
```

Chụp đoạn cuối:

```bash
tail -n 15 /tmp/m5-deploy.log
systemctl is-active notes-app nginx
```

Kỳ vọng:

```text
Deploy v0 thành công
rc=0
```

Sửa lại email ngay:

```bash
sudo sed -i 's|^ALERT_EMAIL=.*|ALERT_EMAIL="youmei.ats@gmail.com"|' \
  /etc/notes-ops/thresholds.conf
sudo grep ALERT_EMAIL /etc/notes-ops/thresholds.conf
```

Ảnh: `m5-15-deploy-success.png`

---

## 4. Deploy rollback — M5-06

**Trên host:** snapshot trước.

```powershell
VBoxManage snapshot lab-svc take pre-rollback-evidence
```

**Trên `lab-svc`:**

```bash
cd /home/admin/linux-project

tmp=$(mktemp -d)
cp -a web/nginx/. "$tmp/"
printf '\nthis_is_broken;\n' >> "$tmp/nginx.conf"

sudo WEB_SRC="$tmp" bash ops/bin/deploy.sh 2>&1 | tee /tmp/m5-rollback.log
echo "rc=${PIPESTATUS[0]}"
rm -rf "$tmp"
```

Chụp các dòng:

```text
nginx: ... test failed
Deploy lỗi, bắt đầu rollback...
Rollback hoàn tất
```

Kiểm tra sau rollback:

```bash
systemctl is-active notes-app nginx
curl -kfsS -H 'Host: app.lab' https://127.0.0.1/healthz
```

Ảnh: `m5-04-deploy-rollback.png`

---

## 5. Healthcheck pass — M5-07

```bash
sudo /usr/local/bin/notes-healthcheck; echo "rc=$?"
```

Chụp đủ:

```text
OK load=...
OK RAM=...%
OK disk=/ ...%
OK service=nginx
OK service=notes-app
OK service=postgresql
OK port=80/443/8000/5432 listening
OK PostgreSQL 127.0.0.1:5432
Health-check OK
rc=0
```

Ảnh: `m5-05-healthcheck-pass.png`

---

## 6. Healthcheck fail + email — M5-08, M5-09

Tạm dừng timer để không gửi trùng:

```bash
sudo systemctl stop notes-health.timer
sudo rm -f /var/lib/notes-lab/health.last
```

Gây lỗi:

```bash
sudo systemctl stop nginx
sudo /usr/local/bin/notes-healthcheck; echo "rc=$?"
```

Chụp ngay terminal:

```text
FAIL: service=nginx không active
FAIL: port=80 không listening
FAIL: port=443 không listening
notes-notify ... Đã gửi cảnh báo qua msmtp tới ...
rc=1
```

Khôi phục:

```bash
sudo systemctl start nginx
sudo systemctl start notes-health.timer
```

Ảnh terminal: `m5-06-healthcheck-alert.png`

Mở hộp thư `youmei.ats@gmail.com`, chụp tiêu đề/nội dung:

Ảnh: `m5-07-email-alert.png`

Không chụp mật khẩu/app password.

---

## 7. Timer — M5-10

```bash
systemctl list-timers --all --no-pager 'notes-*'
```

Kỳ vọng thấy:

```text
notes-health.timer   notes-health.service
notes-backup.timer   notes-backup.service
```

Ảnh: `m5-11-timers.png`

Không dùng `systemctl list-timers` không có `--no-pager` để tránh màn hình `(END)`.

---

## 8. Rotate log — M5-11

```bash
sudo /usr/local/bin/notes-rotate-logs -f /var/log/nginx/access.log -n 7
sudo ls -lh /var/log/nginx/access.log*
```

Chụp cả lệnh và danh sách:

```text
access.log              0 ...
access.log.20261128-*.gz ...
```

Ảnh: `m5-08-rotate-log.png`

Nếu muốn thấy retention xóa file cũ, tạo file giả cũ hơn 7 ngày rồi chạy lại:

```bash
sudo touch -d '10 days ago' /var/log/nginx/access.log.oldtest.gz
sudo /usr/local/bin/notes-rotate-logs -f /var/log/nginx/access.log -n 7
ls -lh /var/log/nginx/access.log.oldtest.gz 2>/dev/null || echo "đã xóa file cũ"
```

Chỉ làm nếu cần minh chứng retention.

---

## 9. Shellcheck — M5-12

Cài nếu chưa có:

```bash
sudo apt-get install -y shellcheck
```

Chạy toàn repo:

```bash
cd /home/admin/linux-project
shellcheck $(find . -name '*.sh' -size +0c) 2>&1 | tee /tmp/m5-shellcheck.log
echo "rc=${PIPESTATUS[0]}"
```

Nếu output sạch, chụp màn hình không có lỗi + `rc=0`.

Nếu còn `SC2015` ở `infra/bootstrap/01-users-sudo.sh`:

- Chụp riêng dòng đó;
- Ghi chú: “info có sẵn từ M1, không thuộc script M5”.

Ảnh: `m5-09-shellcheck.png`

---

## 10. CI xanh — M5-13

Trên trình duyệt:

1. Mở repo GitHub.
2. **Actions**.
3. Chọn workflow gần nhất trên `main`.
4. Chụp cả job `Lint` và `Test` xanh.

Ảnh: `m5-10-ci.png`

Nếu CI chưa chạy lại sau commit mới nhất, có thể chờ hoặc chụp run gần nhất và ghi rõ commit.

---

## 11. Chương 1 — hostname, IP, mount

```bash
hostname -s
ip -br a
```

Ảnh: `m5-12-hostname-ip.png`

```bash
findmnt -rn -M /srv/data   -o TARGET,SOURCE,FSTYPE,UUID
findmnt -rn -M /srv/backup -o TARGET,SOURCE,FSTYPE,UUID
grep -E 'srv/(data|backup)' /etc/fstab
```

Ảnh: `m5-13-mounts.png`

---

## 12. Sau khi chụp — kiểm tra lại

```bash
systemctl is-active notes-app nginx postgresql
systemctl is-active notes-health.timer notes-backup.timer
curl -kfsS -H 'Host: app.lab' https://127.0.0.1/healthz
curl -kfsS -H 'Host: status.lab' https://127.0.0.1/ | head -3
sudo /usr/local/bin/notes-healthcheck; echo "rc=$?"
```

Nếu vừa deploy lại, nhớ sửa `ALERT_EMAIL`.

Cập nhật `docs/evidence/04-automation/README.md` với danh sách ảnh và thời điểm chụp.

---

## 13. Bảng tên file nhanh

| Mã | Ảnh |
|---|---|
| M5-01 | `m5-01-menu.png` |
| M5-02 | `m5-02-menu-invalid.png` |
| M5-03 | `m5-14-menu-healthcheck.png` |
| M5-04 | `m5-03-deploy-dryrun.png` |
| M5-05 | `m5-15-deploy-success.png` |
| M5-06 | `m5-04-deploy-rollback.png` |
| M5-07 | `m5-05-healthcheck-pass.png` |
| M5-08 | `m5-06-healthcheck-alert.png` |
| M5-09 | `m5-07-email-alert.png` |
| M5-10 | `m5-11-timers.png` |
| M5-11 | `m5-08-rotate-log.png` |
| M5-12 | `m5-09-shellcheck.png` |
| M5-13 | `m5-10-ci.png` |
| Ch1 | `m5-12-hostname-ip.png`, `m5-13-mounts.png` |
