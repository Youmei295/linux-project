# Lệnh tạo kết quả để chụp minh chứng M5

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
