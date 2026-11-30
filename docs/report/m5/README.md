# M5 — Gói báo cáo và minh chứng

Thư mục này chứa **bản nháp báo cáo của M5** và hướng dẫn chụp minh chứng.
Đây là artifact cục bộ, chưa phải bản nộp cuối.

## Danh sách file

| File | Dùng cho vị trí nào trong báo cáo | Trạng thái |
|---|---|---|
| `chuong-1.md` | `docs/report/00-tong-quan.md` — Chương 1 (1.1–1.5) | `[~]` |
| `chuong-7.md` | `docs/report/03-van-hanh-tu-dong-hoa.md` — Chương 7 | `[~]` |
| `chuong-8.md` | `docs/report/05-ket-luan.md` — Chương 8 | `[~]` |
| `phu-luc-b.md` | Phụ lục B — lệnh kiểm tra/tái tạo nhanh | `[~]` |
| `evidence-guide.md` | Hướng dẫn chụp minh chứng cho Ch1, Ch7, Ch8 | `[x]` |
| `evidence-commands.md` | Lệnh cụ thể để tạo kết quả và chụp ảnh | `[x]` |
| `m5-report-combined.md` | Bản gộp để đọc/in nhanh (tự sinh từ các file trên) | `[~]` |

## Quy ước placeholder

- `[ĐIỀN: ...]` — nội dung cần điền (tên, MSSV, số liệu, ngày).
- `[HÌNH x.y — ...]` — vị trí chèn ảnh; file gợi ý ghi ngay dưới.
- `[SỐ LIỆU: ...]` — số liệu phải lấy từ lần chạy thật.
- `[BỔ SUNG: ...]` — phần cần viết thêm sau khi có evidence.

## Cách ghép vào báo cáo chính

1. Copy nội dung `chuong-1.md` vào `docs/report/00-tong-quan.md`.
2. Copy `chuong-7.md` vào `docs/report/03-van-hanh-tu-dong-hoa.md`.
3. Copy `chuong-8.md` vào `docs/report/05-ket-luan.md`.
4. Copy `phu-luc-b.md` vào cuối báo cáo (trước Phụ lục C/D).
5. Làm theo `evidence-guide.md`, lưu ảnh vào đúng thư mục evidence.
6. Đổi `[~]` thành `[x]` sau khi đã có đủ ảnh và số liệu.

## Lưu ý

- Không sửa phần Chương 2–6 của M1–M4 trong các file dùng chung.
- Không đưa mật khẩu, app password, private key vào ảnh/nội dung.
- Số liệu trong báo cáo phải khớp evidence tại thời điểm chụp.
