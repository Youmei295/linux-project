# Hướng dẫn chụp minh chứng cho báo cáo M5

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
