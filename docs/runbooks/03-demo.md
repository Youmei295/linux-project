# Runbook 03 — Kịch bản demo 12–15 phút

**Người phụ trách:** M5
**Môi trường:** 2 VM `lab-svc` (`192.168.56.10`) và `lab-bak` (`192.168.56.11`)
**Thời lượng:** 12–15 phút, không tính chuẩn bị
**Snapshot trước demo:** `pre-demo`

> Mọi lệnh chạy trên `lab-svc` trừ khi ghi rõ `lab-bak` hoặc **host**.
> Thay `[EMAIL_NHAN]` bằng địa chỉ nhận cảnh báo thật.

## 0. Phân bổ demo theo máy

| Máy | Nội dung demo | Terminal |
|---|---|---|
| **lab-svc** (`192.168.56.10`) | Hệ thống/UFW, E2E web→app→DB, fail2ban/auditd/Lynis, backup/restore local, menu, cảnh báo, rotate log, deploy rollback, shellcheck, timer | A |
| **lab-bak** (`192.168.56.11`) | Chỉ SSH 2222, UFW không mở web/DB, fail2ban SSH, file backup `/srv/backups/notes`, kiểm tra checksum bằng user `backup` | B |
| **host** | Snapshot, hộp thư cảnh báo, GitHub Actions | — |

Mở sẵn 2 terminal:

```text
Terminal A: ssh -p 2222 admin@192.168.56.10   # lab-svc
Terminal B: ssh -p 2222 admin@192.168.56.11   # lab-bak
```

## 1. Chuẩn bị trước demo

### 1.1. [host] Snapshot

Trên host:

```powershell
VBoxManage snapshot lab-svc take pre-demo
VBoxManage snapshot lab-bak take pre-demo
```

### 1.2. [lab-svc] Kiểm tra nhanh

```bash
ssh -p 2222 admin@192.168.56.10
cd /home/admin/linux-project
hostname -s

systemctl is-active notes-app nginx postgresql
systemctl list-timers --all --no-pager --full 'notes-*'
curl -kfsS -H 'Host: app.lab' https://127.0.0.1/healthz
sudo /usr/local/bin/notes-healthcheck; echo "rc=$?"
```

Kỳ vọng: `lab-svc`, các service `active`, healthcheck `rc=0`.

### 1.3. [lab-svc] Kiểm tra phụ trợ

```bash
sudo grep ALERT_EMAIL /etc/notes-ops/thresholds.conf
sudo fail2ban-client status sshd

sudo ssh -i /root/.ssh/notes_backup_ed25519 -p 2222 \
  -o BatchMode=yes -o UserKnownHostsFile=/root/.ssh/known_hosts_backup \
  backup@192.168.56.11 'hostname'
```

Mở sẵn trên host: hộp thư `[EMAIL_NHAN]`, GitHub Actions, terminal dự phòng.

### 1.4. [lab-bak] Kiểm tra nhanh

Trên **Terminal B**:

```bash
hostname -s
sudo ufw status verbose
sudo fail2ban-client status sshd
sudo ls -lh /srv/backups/notes
```

Kỳ vọng: `lab-bak`; UFW chỉ mở 2222 từ `.1` và `.10`; jail `sshd` active;
thư mục backup có file `.tar.gz` + `.sha256`.

## 2. Lịch trình

| Thời gian | Nội dung | Máy | Người |
|---:|---|---|---|
| 1–2' | Hệ thống, UFW, dịch vụ, cổng | lab-svc | M1 |
| 2–3' | E2E: 2 vhost, TLS, GET/POST, DB | lab-svc | M2, M3 |
| 2' | fail2ban, auditd, Lynis + kiểm tra lab-bak | lab-svc, lab-bak | M1, M2 |
| 2–3' | backup, checksum, rsync, restore | lab-svc → lab-bak | M4 |
| 3–4' | menu, alert, rotate, rollback, shellcheck | lab-svc + host | M5 |
| 1' | Kết luận, Q&A | ALL | M5 + ALL |

## 3. [lab-svc] Hệ thống và bảo mật — 1–2 phút

**Mục đích:** chứng minh 2 VM, cổng, UFW đúng thiết kế.

```bash
hostname -s
ip -br a
systemctl is-active notes-app nginx postgresql
ss -ltnp | grep -E ':(80|443|8000|5432)\b'
sudo ufw status verbose
```

Kỳ vọng:

- `lab-svc`, `enp0s8 = 192.168.56.10/24`.
- 80/443 mở; 8000/5432 chỉ `127.0.0.1`.
- UFW deny incoming, allow outgoing; 2222/80/443 đúng nguồn.

**Lời thoại:**

> “DB và app chỉ nghe loopback; Nginx là điểm vào duy nhất cho HTTP/HTTPS.”

## 4. [lab-svc] E2E: web → app → DB — 2–3 phút

### 4.1. Redirect và 2 vhost

```bash
curl -kI -H 'Host: app.lab' http://127.0.0.1/ | head -5
curl -kI -H 'Host: status.lab' http://127.0.0.1/ | head -5
curl -kfsS -H 'Host: app.lab' https://127.0.0.1/healthz
curl -kfsS -H 'Host: status.lab' https://127.0.0.1/ | head -5
```

Kỳ vọng: `301` và `Location: https://app.lab/` hoặc `status.lab`; HTTPS trả 200.

### 4.2. TLS

```bash
openssl x509 -in /etc/ssl/certs/lab-web.crt -noout \
  -subject -dates -ext subjectAltName
```

Kỳ vọng: SAN có `app.lab`, `status.lab`, `192.168.56.10`.

### 4.3. Đọc và ghi DB

```bash
curl -kfsS -H 'Host: app.lab' https://127.0.0.1/api/notes

curl -kfsS -X POST \
  -H 'Host: app.lab' \
  -H 'Content-Type: application/json' \
  -d '{"title":"Demo E2E","body":"Ghi qua Nginx, TLS, app, PostgreSQL"}' \
  https://127.0.0.1/api/notes

sudo -u postgres psql -d notesdb -c \
  "SELECT id, title, created_at FROM notes ORDER BY id DESC LIMIT 3;"
```

Kỳ vọng: GET trả JSON; POST trả `201`; DB thấy dòng mới.

### 4.4. App bị kill và tự restart

```bash
pid=$(systemctl show -p MainPID --value notes-app)
echo "PID trước: $pid"

sudo kill -9 "$pid"
sleep 6

systemctl is-active notes-app
journalctl -u notes-app -n 12 --no-pager

# chờ app listen lại rồi mới gọi qua Nginx (tránh 502 tạm thời)
curl -kfsS --retry 5 --retry-delay 1 \
  -H 'Host: app.lab' https://127.0.0.1/healthz
```

Kỳ vọng: `active`, journal có `status=9/KILL`, sau đó app lên lại và
`/healthz` trả JSON. Nếu ngay sau `sleep 6` còn 502, dùng `--retry` hoặc chờ thêm
vài giây; app có thể chưa kịp listen lại.

## 5. [lab-svc] fail2ban, auditd, Lynis — 2 phút

### 5.1. fail2ban

```bash
sudo fail2ban-client status sshd
sudo fail2ban-client set sshd banip 203.0.113.10
sudo fail2ban-client status sshd
sudo nft list set inet f2b-table addr-set-sshd
sudo fail2ban-client set sshd unbanip 203.0.113.10
sudo fail2ban-client status sshd
```

**Mục đích:** chứng minh ban/unban và `nftables`.

Nếu muốn mô phỏng dò SSH thật, chạy từ `lab-bak`:

```bash
for i in 1 2 3 4; do
  ssh -o PreferredAuthentications=password -o PubkeyAuthentication=no \
      -o StrictHostKeyChecking=no -p 2222 baduser@192.168.56.10 \
      >/dev/null 2>&1 || true
done
```

Sau đó trên `lab-svc`:

```bash
sudo fail2ban-client status sshd
sudo fail2ban-client set sshd unbanip 192.168.56.11
```

### 5.2. auditd

```bash
sudo touch /etc/passwd
sudo ausearch -k identity -i -ts recent | tail -n 8
```

Nếu không có event mới:

```bash
sudo ausearch -k identity -i | tail -n 8
```

### 5.3. [lab-svc] Lynis — phải đứng trong repo

**Chạy trên Terminal A (`lab-svc`).** Nếu đang ở `~` (`/home/admin`), lệnh sẽ báo
`No such file or directory`. Luôn `cd` vào repo trước:

```bash
cd /home/admin/linux-project
grep -E 'hardening_index|warning_count|suggestion_count' \
  security/lynis/baseline.txt security/lynis/after.txt
```

Kỳ vọng: `69 → 70`, suggestion `44 → 41`, còn `PKGS-7392`.

### 5.4. [lab-bak] Kiểm tra vai trò backup/bastion

Trên **Terminal B** (`lab-bak`):

```bash
hostname -s
sudo ufw status verbose
sudo fail2ban-client status sshd
ss -ltnp | grep 2222

ss -ltnp | grep -E ':(80|443|8000|5432)\b' \
  || echo "PASS: lab-bak không chạy web/app/DB"
```

Kỳ vọng:

- `lab-bak`.
- UFW chỉ mở 2222 từ `192.168.56.1` và `192.168.56.10`; **không** mở 80/443.
- Chỉ có SSH nghe 2222; không có 80/443/8000/5432.
- Jail `sshd` active.

**Lời thoại:**

> “lab-bak không cài Nginx, Node hay PostgreSQL; chỉ nhận backup qua SSH và làm bastion.”

## 6. [lab-svc] Backup và restore — 2–3 phút

**Mục đích:** chứng minh backup thật, checksum, rsync, restore toàn vẹn.

### 6.1. [lab-svc] Backup

```bash
cd /tmp
before=$(sudo -u postgres psql -d notesdb -tAc 'SELECT count(*) FROM notes;')
echo "Số dòng trước backup: $before"

sudo /opt/notes-ops/backup/backup.sh
sudo ls -lh /var/backups/notes | tail -3
sudo find /var/backups/notes -maxdepth 1 -name '*.sha256' -exec cat {} +
```

Kỳ vọng: tạo `.tar.gz` + `.sha256`, rsync sang `lab-bak`, retention chạy.

### 6.2. [lab-bak] Kiểm tra bản offsite — KHÔNG chạy trên lab-svc

**Chuyển sang Terminal B (`lab-bak`). Không chạy lệnh này trên `lab-svc`** —
`lab-svc` không có thư mục `/srv/backups/notes`.

```bash
hostname -s   # phải ra lab-bak

sudo ls -lh /srv/backups/notes
sudo -u backup sh -c 'cd /srv/backups/notes && sha256sum -c notes-*.sha256'
```

Kỳ vọng:

```text
lab-bak
... notes-YYYYMMDD-HHMMSS.tar.gz
... notes-YYYYMMDD-HHMMSS.tar.gz.sha256
notes-YYYYMMDD-HHMMSS.tar.gz: OK
```

Ghi chú:

- Nếu bạn thấy `ls: cannot access '/srv/backups/notes': No such file or directory`
  thì gần như chắc chắn đang đứng ở `lab-svc`, không phải `lab-bak`.
- User `admin` không `cd` trực tiếp được `/srv/backups/notes` vì thư mục thuộc
  `backup:backup` mode `0750`; dùng `sudo -u backup` hoặc `sudo bash -c`.

Cách thay thế từ **Terminal A** (`lab-svc`) — chỉ dùng nếu không muốn chuyển terminal:

```bash
sudo ssh -i /root/.ssh/notes_backup_ed25519 -p 2222 \
  -o UserKnownHostsFile=/root/.ssh/known_hosts_backup \
  backup@192.168.56.11 \
  'hostname; ls -lh /srv/backups/notes; cd /srv/backups/notes && sha256sum -c notes-*.sha256'
```

Kỳ vọng: dòng đầu là `lab-bak`, checksum `OK`.

### 6.3. [lab-svc] Xoá dữ liệu

```bash
sudo -u postgres psql -d notesdb -c "
DELETE FROM notes
WHERE id = (SELECT id FROM notes ORDER BY id LIMIT 1)
RETURNING id, title;
"

sudo -u postgres psql -d notesdb -c 'SELECT count(*) AS sau_khi_xoa FROM notes;'
```

Kỳ vọng: `sau_khi_xoa = before - 1`.

### 6.4. [lab-svc] Restore

```bash
sudo systemctl stop notes-health.timer
sudo /opt/notes-ops/backup/restore.sh --latest --yes
sudo systemctl start notes-health.timer

sudo -u postgres psql -d notesdb -c 'SELECT count(*) AS sau_restore FROM notes;'
```

Kỳ vọng: `sau_restore = before`; app active.

### 6.5. [lab-svc] Kiểm tra API

```bash
systemctl is-active notes-app
curl -kfsS -H 'Host: app.lab' https://127.0.0.1/api/notes
```

## 7. [lab-svc] Tự động hóa — 3–4 phút

### 7.1. Menu

```bash
cd /home/admin/linux-project
sudo bash ops/bin/menu.sh
```

Chọn `4` Health-check, sau đó `0` thoát.

### 7.2. Healthcheck vượt ngưỡng + email

```bash
sudo systemctl stop notes-health.timer
sudo rm -f /var/lib/notes-lab/health.last
sudo systemctl stop nginx

sudo /usr/local/bin/notes-healthcheck; echo "rc=$?"

sudo systemctl start nginx
sudo systemctl start notes-health.timer
```

Kỳ vọng: `FAIL service=nginx`, `port=80/443`, `rc=1`, dòng `Đã gửi cảnh báo qua msmtp`.

Mở hộp thư `[EMAIL_NHAN]` **trên host** để chứng minh.

### 7.3. Rotate log

```bash
sudo /usr/local/bin/notes-rotate-logs \
  -f /var/log/nginx/access.log -n 7

sudo ls -lh /var/log/nginx/access.log*
```

Kỳ vọng: file `.gz` mới, file gốc 0 byte.

### 7.4. Deploy rollback

```bash
cd /home/admin/linux-project

tmp=$(mktemp -d)
cp -a web/nginx/. "$tmp/"
printf '\nthis_is_broken;\n' >> "$tmp/nginx.conf"

sudo WEB_SRC="$tmp" bash ops/bin/deploy.sh
echo "deploy_rc=$?"
rm -rf "$tmp"

sleep 3
systemctl is-active notes-app nginx
curl -kfsS -H 'Host: app.lab' https://127.0.0.1/healthz
```

Kỳ vọng:

```text
nginx: [emerg] unknown directive "this_is_broken"
Deploy lỗi, bắt đầu rollback...
Rollback hoàn tất
deploy_rc=1
active
active
{"status":"ok","framework":"nodejs"}
```

### 7.5. Shellcheck

```bash
cd /home/admin/linux-project
shellcheck $(find . -name '*.sh' -size +0c) && echo "SHELLCHECK PASS"
```

Kỳ vọng: `SHELLCHECK PASS`.

### 7.6. Timer

```bash
systemctl list-timers --all --no-pager --full 'notes-*'
```

Kỳ vọng: `notes-health.timer`, `notes-backup.timer` active và **có NEXT**.
Nếu `notes-health.timer` có NEXT `n/a`, kiểm tra/restart timer trước khi demo:

```bash
sudo systemctl restart notes-health.timer
systemctl list-timers --all --no-pager --full 'notes-health.timer'
```

## 8. [ALL] Kết luận — 1 phút

Tóm tắt:

- 2 VM, Nginx/TLS, Node.js/Express, PostgreSQL.
- Bảo mật: UFW, SSH key-only, fail2ban, auditd, Lynis.
- Backup/restore có checksum, rsync sang VM2.
- Tự động hóa: menu, deploy rollback, healthcheck alert, rotate log, timer.
- Hạn chế: TLS tự ký, chưa HA, backup cùng Host-only, email phụ thuộc msmtp.

## 9. Phương án dự phòng

| Sự cố | Xử lý |
|---|---|
| Email không gửi | Trình bày fallback log, giải thích msmtp; dùng ảnh đã chụp |
| lab-bak SSH lỗi | Bỏ rsync, demo backup local + restore; nêu evidence offsite |
| Rollback lỗi | Dừng, dùng snapshot `pre-demo` |
| Restore lỗi | Không xoá thêm; dùng snapshot |
| Quên mật khẩu sudo | Dùng terminal đã đăng nhập; không đóng phiên |

## 10. Checklist trước khi bắt đầu

- [ ] Snapshot `pre-demo`.
- [ ] 2 terminal SSH sẵn sàng.
- [ ] Hộp thư `[EMAIL_NHAN]` mở.
- [ ] GitHub Actions mở.
- [ ] `ALERT_EMAIL` đúng.
- [ ] Không có fail2ban ban `.1`/`.10`.
- [ ] Backup SSH sang `lab-bak` hoạt động.
- [ ] `notes-health.timer`, `notes-backup.timer` active.
- [ ] SQL count hiện tại đã ghi lại.
