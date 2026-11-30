---
title: "Báo cáo đồ án Linux & Ứng dụng"
subtitle: "Phần M4 — PostgreSQL, sao lưu và khôi phục"
author: "Đỗ Quốc Đại — [ĐIỀN: MSSV]"
date: "2026-11-30"
lang: vi
---

<!-- markdownlint-disable MD025 -->

# Chương 5 — PostgreSQL

**Người viết:** M4 — Đỗ Quốc Đại
**Trạng thái:** bản nháp, đối chiếu evidence Block 2–4

## 5.1. Mô hình dữ liệu

CSDL dùng PostgreSQL 14, database `notesdb`, bảng `notes`:

| Cột | Kiểu | Ràng buộc | Ý nghĩa |
|---|---|---|---|
| `id` | `SERIAL` | PK | Khóa chính tự tăng |
| `title` | `VARCHAR(255)` | `NOT NULL` | Tiêu đề ghi chú |
| `body` | `TEXT` | — | Nội dung |
| `created_at` | `TIMESTAMPTZ` | default `CURRENT_TIMESTAMP` | Thời điểm tạo |

Ngoài bảng, có index `idx_notes_created_at` trên `created_at` để tối ưu truy vấn sắp xếp mới nhất.
Dữ liệu seed gồm 3 dòng mẫu, dùng để kiểm thử API và backup/restore.

`[HÌNH 5.1 — Dữ liệu mẫu 3 dòng]`
![Dữ liệu mẫu](docs/evidence/03-backup-restore/seed-3-dong.png){width=16cm}

`[HÌNH 5.2 — Role notes_app đọc dữ liệu qua TCP localhost]`
![notes_app SELECT](docs/evidence/03-backup-restore/notes-app-select.png){width=16cm}

Schema và seed nằm trong:

```text
database/postgres/init/02-schema.sql
database/postgres/init/03-seed.sql
```

## 5.2. Role và quyền tối thiểu

Role ứng dụng:

```sql
CREATE ROLE notes_app WITH LOGIN PASSWORD '***'
  NOSUPERUSER NOCREATEDB NOCREATEROLE;
```

Quyền được cấp:

```sql
GRANT CONNECT ON DATABASE notesdb TO notes_app;
GRANT USAGE ON SCHEMA public TO notes_app;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE notes TO notes_app;
GRANT USAGE, SELECT ON SEQUENCE notes_id_seq TO notes_app;
```

Các thao tác bị từ chối (đã kiểm chứng trong evidence Block 2–3):

| Lệnh với user `notes_app` | Kết quả |
|---|---|
| `TRUNCATE notes;` | `ERROR: permission denied for table notes` |
| `DROP TABLE notes;` | `ERROR: must be owner of table notes` |
| `ALTER TABLE notes ADD COLUMN x int;` | `ERROR: must be owner of table notes` |
| `CREATE ROLE hacker;` | `ERROR: permission denied to create role` |
| Kết nối database `postgres` | `FATAL: pg_hba.conf rejects connection` |

`[HÌNH 5.3 — Các thao tác bị chặn]`
![Các thao tác bị chặn](docs/evidence/03-backup-restore/quyen-bi-chan.png){width=16cm}

`[HÌNH 5.4 — Bảng quyền của notes]`
![Bảng quyền notes](docs/evidence/03-backup-restore/m4b3-pha1-quyen-notes.png){width=16cm}

Bảng thuộc owner `postgres`; `notes_app` chỉ có DML, không sở hữu bảng. Đây là chủ ý để ứng dụng
không thể `DROP`/`TRUNCATE` hoặc thay đổi cấu trúc.

## 5.3. Chỉ nghe localhost

Cấu hình trong `database/postgres/conf.d/10-lab.conf`:

```text
listen_addresses = 'localhost'
port = 5432
logging_collector = on
```

`pg_hba.conf` chỉ cho `notes_app` vào `notesdb` từ loopback, các kết nối khác bị reject:

| Dòng | Loại | Database | User | Địa chỉ | Phương thức |
|---|---|---|---|---|---|
| 6 | `local` | `all` | `postgres` | socket | `peer` |
| 10 | `host` | `notesdb` | `notes_app` | `127.0.0.1/32` | `scram-sha-256` |
| 11 | `host` | `notesdb` | `notes_app` | `::1/128` | `scram-sha-256` |
| 14 | `host` | `all` | `all` | `0.0.0.0/0` | `reject` |

`[HÌNH 5.5 — ss, listen_addresses và pg_settings]`
![listen localhost](docs/evidence/03-backup-restore/listen-localhost.png){width=16cm}

`[HÌNH 5.6 — Cổng hệ thống: 80/443 mở, 5432 chỉ localhost]`
![Cổng hệ thống](docs/evidence/03-backup-restore/m4b4-ss-cong-he-thong.png){width=16cm}

Kết quả kiểm chứng:

- `ss -ltnp` chỉ có `127.0.0.1:5432`, không có `0.0.0.0:5432` hay `[::]:5432`.
- Từ Windows kiểm tra `192.168.56.10:5432`: `TcpTestSucceeded = False`; cùng lúc `443` là `True`,
  chứng minh đường mạng thông nhưng cổng DB đóng.
- `pg_stat_activity` chỉ thấy role `notes_app` từ `127.0.0.1`, không có phiên dùng `postgres`.

## 5.4. Ứng dụng ghi dữ liệu qua HTTPS

Kịch bản Block 4: gửi `POST /api/notes` qua Nginx/TLS, sau đó đọc lại bằng `GET` và kiểm tra DB.

| Chỉ số | Trước POST | Sau POST |
|---|---|---|
| `count(*)` | 3 | 4 |
| `max(id)` | 3 | 8 |
| `n_tup_ins` | 0 | 1 |
| `n_live_tup` | 0 | 1 |

`id = 8` do sequence đã dùng các giá trị 4–7 ở những lần thử trước; PostgreSQL không lùi sequence
khi rollback/xóa. Đây là hành vi bình thường.

`[HÌNH 5.7 — POST qua HTTPS trả 201]`
![POST qua HTTPS](docs/evidence/03-backup-restore/m4b4-https-post-headers.png){width=16cm}

`[HÌNH 5.8 — Dòng mới trong bảng notes]`
![Dòng mới trong notes](docs/evidence/03-backup-restore/m4b4-db-dong-moi.png){width=16cm}

Ngoài ra, biên bản Block 4 ghi nhận `kill -9` app: systemd bật lại sau **5,4 giây**, backend
PostgreSQL của `notes_app` được tạo lại; đây là bằng chứng app và DB phối hợp ổn định.

## 5.5. Hạn chế

- Log PostgreSQL nằm trong `pg_log/` của thư mục dữ liệu (`/var/lib/postgresql/14/main/pg_log/`),
  không phải `/var/log/postgresql/`, do `logging_collector = on`.
- Chưa có replication/HA; DB là single point of failure.
- Backup không bao gồm cert TLS và `app.env` để tránh đẩy secret sang VM2; khi dựng lại phải tạo lại.
- Test DB phụ thuộc dữ liệu seed; nếu DB bị xóa, phải chạy lại `01/02/03`.

# Chương 6 — Sao lưu và khôi phục

## 6.1. Chiến lược backup

Bộ công cụ `ops/backup/backup.sh` tạo một gói backup gồm:

| Thành phần | Nội dung |
|---|---|
| `db/notesdb.dump` | `pg_dump -Fc` của database `notesdb` |
| `web/web-files.tar.gz` | `/etc/nginx` và `/var/www/status` |
| `MANIFEST.txt` | timestamp, hostname, row count, sha256 từng file |
| `<archive>.sha256` | Checksum của gói `.tar.gz` |

Tên gói: `notes-YYYYMMDD-HHMMSS.tar.gz`. Thư mục local `/var/backups/notes`, quyền `root:root`,
file backup `0640`.

Các cơ chế an toàn:

- Kiểm tra dung lượng trống tối thiểu `MIN_FREE_MB=512` trước khi chạy.
- `flock` tại `/run/lock/notes-backup.lock` chống chạy chồng.
- Retention local `7` ngày, luôn giữ bản mới nhất; VM2 giữ `14` ngày.
- Không đưa cert TLS, private key hay `app.env` vào gói backup.

`[HÌNH 6.1 — Backup local và sha256sum]`
![Backup local và checksum](docs/evidence/03-backup-restore/m4b5-local-checksum.png){width=16cm}

`[HÌNH 6.2 — Retention 7 ngày]`
![Retention 7 ngày](docs/evidence/03-backup-restore/m4b5-retention.png){width=16cm}

Kết quả Block 5: gói `notes-20261121-195219.tar.gz` (~11K) có đủ 3 thành phần; `sha256sum -c`
trả `OK`; backup ghi nhận **3 dòng** tại thời điểm đo.

## 6.2. Timer tự động

`notes-backup.timer` chạy hằng ngày lúc **02:00**:

```ini
[Timer]
OnCalendar=*-*-* 02:00:00
Persistent=true
RandomizedDelaySec=5m
Unit=notes-backup.service
```

`Persistent=true` bù lần chạy bị lỡ khi VM tắt; `RandomizedDelaySec` tránh trùng thời điểm với
tác vụ khác. `systemctl list-timers` xác nhận lượt chạy kế tiếp.

`[HÌNH 6.3 — Timer và log systemd]`
![Timer backup](docs/evidence/03-backup-restore/m4b5-backup-timer.png){width=16cm}

## 6.3. Đồng bộ sang VM2

`ops/backup/rsync-offsite.sh` đẩy file `.tar.gz` + `.sha256` sang `lab-bak` qua SSH cổng `2222`,
user `backup`, khóa riêng `/root/.ssh/notes_backup_ed25519` và `known_hosts` riêng. Sau khi đẩy,
script chạy `sha256sum -c` trên VM2 và áp retention 14 ngày.

`[HÌNH 6.4 — File và checksum trên lab-bak]`
![Rsync VM2](docs/evidence/03-backup-restore/m4b5-vm2-rsync.png){width=16cm}

## 6.4. Restore và kiểm chứng toàn vẹn

Restore vào DB tạm (không dừng app):

```bash
sudo /opt/notes-ops/backup/restore.sh \
  --latest --test-db notesdb_b5_test --yes
```

Script kiểm tra SHA-256, đọc `MANIFEST.txt`, tạo DB tạm, chạy `pg_restore`, rồi đối chiếu số dòng.

`[HÌNH 6.5 — Restore vào DB tạm]`
![Restore test db](docs/evidence/03-backup-restore/m4b5-restore-testdb.png){width=16cm}

`[HÌNH 6.6 — Đối chiếu notesdb và notesdb_b5_test]`
![Restore compare](docs/evidence/03-backup-restore/m4b5-restore-compare.png){width=16cm}

Kết quả: cả hai DB khớp 3 dòng (`1 | Ghi chu so 1`, `2 | Chot ha tang VM`,
`3 | Nhiem vu document`). Với restore thật, script dừng `notes-app`, restore DB/web, rồi bật lại;
nếu `pg_restore` lỗi, CSDL cũ được giữ nguyên và app được bật lại.

`[HÌNH 6.7 — Lock chống chạy chồng]`
![Flock](docs/evidence/03-backup-restore/m4b5-flock.png){width=16cm}

## 6.5. Hạn chế và bài học

- Backup offsite nằm trong cùng mạng Host-only, chưa phải disaster recovery ngoài site.
- Gói backup **không** chứa cert TLS và `app.env`; khi dựng lại VM phải tạo lại cert/env.
- Restore test vào DB tạm không chứng minh thay thế DB thật; cần diễn tập restore thật có snapshot.
- Dung lượng và retention phải theo dõi; nếu đĩa đầy, script dừng trước khi tạo gói.
- Bài học: checksum + manifest giúp phát hiện gói hỏng; timer + lock giúp backup tự động không
  chạy chồng; SSH key riêng và `known_hosts` riêng tách khỏi khóa admin.

## Checklist chương 5–6

- [ ] Điền MSSV M4.
- [ ] Đối chiếu lại số dòng tại thời điểm đo (3 dòng trong evidence Block 5).
- [ ] Chèn ảnh restore thật nếu có.
- [ ] Bổ sung ảnh `systemctl list-timers` nếu cần.
