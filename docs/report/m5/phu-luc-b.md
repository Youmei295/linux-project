# Phụ lục B — Lệnh kiểm tra và tái tạo nhanh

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
