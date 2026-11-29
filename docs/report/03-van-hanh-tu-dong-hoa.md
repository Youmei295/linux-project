# Vận hành và tự động hóa

## Chương 6 — Sao lưu và khôi phục

**Người viết:** M4

### 6.1. Chiến lược backup

`ops/backup/backup.sh` (cấu hình `ops/conf/backup.conf`) tạo **một gói** `notes-YYYYMMDD-HHMMSS.tar.gz` (quyền `0640 root:root`) kèm file `.sha256`:

| Thành phần | Cách thực hiện | Trong gói |
|---|---|---|
| CSDL `notesdb` | `pg_dump -Fc` bằng user `postgres` (peer, không cần mật khẩu) | `db/notesdb.dump` |
| Web | `tar -czf` `/etc/nginx` và `/var/www/status` | `web/web-files.tar.gz` |
| Phiếu kiểm kê | Thời điểm, hostname, số dòng `notes`, SHA-256 từng file | `MANIFEST.txt` |

Chứng chỉ/khóa TLS và `app.env` cố ý **không** được sao lưu để không đưa bí mật sang VM2. Script có sẵn các chốt an toàn: `flock` chống chạy chồng (lần thứ hai thoát mã 1), dừng nếu đĩa trống dưới 512 MiB, `trap` dọn thư mục tạm kể cả khi lỗi, retention xóa gói cũ hơn 7 ngày (local) / 14 ngày (VM2) nhưng luôn giữ bản mới nhất. Chi tiết và đánh đổi: `docs/decisions/ADR-0005-backup-retention.md`.

![Hình 6.1 — Gói backup gồm 3 thành phần, sha256sum -c = OK](../evidence/03-backup-restore/m4b5-local-checksum.png)

### 6.2. Timer tự động

`notes-backup.service` (`Type=oneshot`, chạy bằng `root`) gọi `backup.sh`; `notes-backup.timer` kích hoạt hằng ngày lúc 02:00 với `Persistent=true` (chạy bù nếu VM tắt đúng giờ) và `RandomizedDelaySec=5m` (lệch ngẫu nhiên tối đa 5 phút). Log đi vào journald: `journalctl -u notes-backup.service`.

![Hình 6.2 — notes-backup.timer ở trạng thái active, lần chạy kế tiếp lúc 02:01](../evidence/03-backup-restore/m4b5-backup-timer.png)

### 6.3. Đồng bộ sang VM2 (`lab-bak`)

Sau khi tạo gói, `ops/backup/rsync-offsite.sh` đẩy gói và `.sha256` sang `backup@192.168.56.11:/srv/backups/notes/` bằng `rsync` qua SSH cổng 2222:

- Khóa SSH **riêng** cho backup, giới hạn trên `lab-bak` bằng `from="192.168.56.10",restrict`; `StrictHostKeyChecking=yes` với `known_hosts` riêng.
- File truyền dở nằm trong `.rsync-partial`, nên không có gói "nửa vời" mang tên thật.
- Ngay sau khi đẩy, `sha256sum -c` chạy **trên `lab-bak`** để chứng minh gói không hỏng khi truyền.

![Hình 6.3 — Gói và checksum đã có trên lab-bak, sha256sum -c = OK](../evidence/03-backup-restore/m4b5-vm2-rsync.png)

### 6.4. Khôi phục (restore)

`ops/backup/restore.sh` nhận `--file <gói>` hoặc `--latest`: kiểm tra SHA-256 (sai thì dừng) → giải nén, đọc `MANIFEST.txt`, kiểm tra dump bằng `pg_restore -l` → với `--test-db` thì restore vào DB tạm, không đụng DB đang chạy; không có `--test-db` thì dừng `notes-app`, `pg_restore --clean --if-exists --single-transaction`, kiểm tra lại quyền `notes_app`, bật lại app. Nhờ `--single-transaction`, lỗi giữa chừng thì DB cũ được giữ nguyên.

**Kiểm chứng 1 — restore vào DB tạm (21/11/2026).** `restore.sh --latest --test-db notesdb_b5_test` xác minh checksum `OK`, đọc `notes_row_count=3` từ `MANIFEST.txt`; so sánh `SELECT id, title FROM notes ORDER BY id;` giữa `notesdb` và DB tạm cho kết quả **khớp hoàn toàn**.

![Hình 6.4 — notesdb và notesdb_b5_test khớp 3 dòng](../evidence/03-backup-restore/m4b5-restore-compare.png)

**Kiểm chứng 2 — xóa dữ liệu rồi restore vào DB đang chạy (29/11/2026).** Sau khi tạo gói mới (`backup.sh --no-rsync`) và ghi số dòng cùng dấu vân tay `md5` của bảng `notes`, bảng bị xóa có chủ đích (`DROP TABLE notes` bằng `postgres`) và `GET /api/notes` trả lỗi 500. Chạy `restore.sh --latest --db-only --yes` xong, số dòng và `md5` **giống hệt** trước khi xóa, `notes_app` vẫn có quyền `arwd`, `GET /api/notes` trả lại đủ dữ liệu.

![Hình 6.5 — Trước khi xóa: gói backup mới, 4 dòng, dấu vân tay md5](../evidence/03-backup-restore/m4-drill-1-truoc.png)

![Hình 6.6 — Sau DROP TABLE notes: bảng biến mất, API trả HTTP 500](../evidence/03-backup-restore/m4-drill-2-mat-du-lieu.png)

![Hình 6.7 — restore.sh --latest --db-only --yes: checksum OK, khôi phục 4 dòng, app khỏe lại](../evidence/03-backup-restore/m4-drill-3-restore.png)

![Hình 6.8 — Sau restore: 4 dòng, md5 trùng, notes_app=arwd, notes-app active, API trả lại dữ liệu](../evidence/03-backup-restore/m4-drill-4-sau.png)
