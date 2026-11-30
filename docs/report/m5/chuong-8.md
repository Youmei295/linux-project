# Chương 8 — Demo và kết luận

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
