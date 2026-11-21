# ADR-0005 — Chính sách sao lưu: timer 02:00, giữ 7 ngày local / 14 ngày VM2, đẩy offsite bằng rsync qua SSH

- **Trạng thái:** Đã chốt (Block 5)
- **Ngày:** 2026-11-21
- **Người đề xuất:** M4 (CSDL & sao lưu)
- **Người tham vấn:** M1 (Hạ tầng), M5 (Tự động hóa)

## 1. Bối cảnh

Dữ liệu `notesdb` và cấu hình web trên `lab-svc` phải sao lưu tự động hằng ngày, có kiểm tra toàn vẹn, không để đầy đĩa và có bản sao ngoài máy (`lab-bak`).

## 2. Quyết định

- Lịch: systemd timer `02:00` hằng ngày, `Persistent=true` (chạy bù khi VM tắt), `RandomizedDelaySec=5m`.
- Gói backup `notes-YYYYMMDD-HHMMSS.tar.gz` gồm `pg_dump -Fc`, tar web (`/etc/nginx`, `/var/www/status`) và `MANIFEST.txt`; kèm `.sha256`.
- Retention: local xóa bản cũ hơn 7×24 giờ (theo mtime), VM2 giữ 14 ngày; cả hai nơi luôn giữ bản mới nhất.
- Offsite: `rsync -az` qua SSH cổng 2222, khóa riêng giới hạn `from=`/`restrict`, `known_hosts` riêng, `sha256sum -c` chạy ngay trên VM2.
- Khôi phục: `pg_restore --clean --if-exists --single-transaction --exit-on-error`, đối chiếu số dòng với MANIFEST, kiểm tra quyền `notes_app` (4 quyền bảng + `USAGE` sequence).
- Cài đặt: Block 5 dùng `/opt/notes-ops/`; script có fallback sang `/usr/local/lib/notes/`, `/etc/notes-ops/`, `/usr/local/bin/notes-*` theo `docs/deploy-manifest.md`.
- Phạm vi: cố ý không sao lưu cert/key TLS và `app.env` để không đưa bí mật sang VM2.

## 3. Đánh đổi và hạn chế

- Mô hình đẩy (push): nếu `lab-svc` bị chiếm quyền root, kẻ tấn công dùng được khóa backup để chạy lệnh trên VM2 (quyền user `backup`) và xóa bản sao. `from=`/`restrict` chỉ chống việc dùng khóa từ máy khác, **không** chống được kịch bản này. Hướng khắc phục khi triển khai thật: mô hình pull từ `lab-bak`, hoặc lưu trữ append-only/snapshot bất biến phía backup.
- Bản sao nằm cùng mạng Host-only; chưa có bản sao ngoài lab.
- Khôi phục web trên máy mới cần tạo lại cert bằng `web/tls/generate-selfsigned.sh`.
