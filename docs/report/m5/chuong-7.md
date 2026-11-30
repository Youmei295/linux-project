# Chương 7 — Tự động hóa, giám sát và cảnh báo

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
