---
title: "Báo cáo đồ án Linux & Ứng dụng"
subtitle: "Phần M3 — Ứng dụng và systemd"
author: "[ĐIỀN: Họ tên M3] — [ĐIỀN: MSSV]"
date: "2026-11-30"
lang: vi
---

<!-- markdownlint-disable MD025 -->

# Chương 4 — Ứng dụng và systemd

**Người viết:** M3 — `[ĐIỀN: Họ tên, MSSV]`
**Trạng thái:** bản nháp, còn placeholder

## 4.1. Kiến trúc ứng dụng

Ứng dụng Notes App được viết bằng **Node.js/Express**, kết nối PostgreSQL qua thư viện `pg`.
Ứng dụng chỉ lắng nghe trên loopback `127.0.0.1:8000`; mọi truy cập từ ngoài đi qua Nginx
reverse proxy (Chương 2). Cấu hình runtime lấy từ `EnvironmentFile`, không hard-code bí mật
trong mã nguồn.

| Thành phần | Lựa chọn | Ghi chú |
|---|---|---|
| Ngôn ngữ / framework | Node.js + Express 5 | Phù hợp đề, mã ngắn, dễ đọc |
| Truy cập CSDL | `pg` connection pool | DSN lấy từ `DATABASE_URL` |
| Cấu hình | `dotenv` + systemd `EnvironmentFile` | File thật `/etc/notes-app/app.env` |
| Cổng lắng nghe | `127.0.0.1:8000` | Không mở ra Host-only |
| Service | `notes-app` | Chạy bằng systemd, user `app` |

Các endpoint chính:

| Endpoint | Chức năng | Mã thành công |
|---|---|---|
| `GET /healthz` | Kiểm tra sống, dùng cho health-check và Nginx | `200` |
| `GET /api/notes` | Đọc toàn bộ ghi chú, sắp xếp mới nhất trước | `200` |
| `POST /api/notes` | Ghi ghi chú mới, validate `title` | `201` |

Đoạn xử lý chính trong `app/src/server.js`:

```js
app.get('/healthz', (req, res) => {
  res.status(200).json({ status: 'ok', framework: 'nodejs' });
});

app.get('/api/notes', async (req, res) => {
  const result = await pool.query(
    'SELECT * FROM notes ORDER BY created_at DESC'
  );
  res.status(200).json(result.rows);
});

app.post('/api/notes', async (req, res) => {
  const { title, body } = req.body;
  if (!title) {
    return res.status(400).json({ error: 'Thiếu tiêu đề (title) bắt buộc' });
  }
  const result = await pool.query(
    'INSERT INTO notes (title, body) VALUES ($1, $2) RETURNING *',
    [title, body]
  );
  res.status(201).json({ message: 'Note created', data: result.rows[0] });
});
```

Hai điểm quan trọng:

- `POST` dùng **truy vấn tham số hóa** `$1`, `$2`, không nối chuỗi SQL → chống SQL Injection.
- Khi lỗi DB, ứng dụng trả `500` có kiểm soát và ghi log, không trả stack trace ra client.

`[HÌNH 4.1 — POST /api/notes qua HTTPS trả 201]`
![POST qua HTTPS Nginx trả 201](docs/evidence/03-backup-restore/m4b4-https-post-headers.png){width=16cm}

`[HÌNH 4.2 — GET /api/notes trả JSON từ PostgreSQL]`
![GET /api/notes qua HTTPS](docs/evidence/03-backup-restore/m4b4-https-get-notes.png){width=16cm}

`[HÌNH 4.3 — Smoke test E2E của M5]`
![Smoke test E2E](docs/evidence/03-backup-restore/m4b4-smoke-test.png){width=16cm}

Ghi chú: ba ảnh trên do M4 ghi nhận trong biên bản E2E Block 4, dùng đối chiếu luồng
`HTTPS → Nginx → notes-app → PostgreSQL`; evidence gốc của M3 là các file text trong
`docs/evidence/m3-app/`.

## 4.2. systemd unit

Ứng dụng chạy dưới dạng service `notes-app`, không chạy bằng `npm start` thủ công.

| Thuộc tính | Giá trị | Mục đích |
|---|---|---|
| `User`, `Group` | `app:app` | Không chạy app bằng root |
| `WorkingDirectory` | `/opt/notes-app/current` | Đúng release path trong hợp đồng |
| `EnvironmentFile` | `/etc/notes-app/app.env` | Nạp DSN và cấu hình, không hard-code |
| `ExecStart` | `/usr/bin/env node src/server.js` | Chạy entrypoint thật |
| `Restart` | `on-failure` | Tự khởi động lại khi crash |
| `RestartSec` | `5` | Chờ 5 giây trước khi restart |
| `NoNewPrivileges` | `true` | Chặn leo thang đặc quyền |
| `PrivateTmp` | `true` | Tách `/tmp` riêng |
| `ProtectSystem` | `strict` | Hệ thống file chỉ đọc |
| `ProtectHome` | `true` | Không truy cập home |

File `app/systemd/notes-app.service`:

```ini
[Unit]
Description=Notes App Node.js Service (Block 3)
After=network.target postgresql.service

[Service]
Type=simple
User=app
Group=app
WorkingDirectory=/opt/notes-app/current
EnvironmentFile=/etc/notes-app/app.env
ExecStart=/usr/bin/env node src/server.js
Restart=on-failure
RestartSec=5
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=strict
ProtectHome=true

[Install]
WantedBy=multi-user.target
```

Quyền file bí mật:

```text
-rw-r----- 1 root app 90 Nov 18 22:53 /etc/notes-app/app.env
```

File thuộc `root:app`, mode `0640`: user `app` đọc được để nạp DSN, người khác không đọc.
Nội dung file không nằm trong Git; chỉ có `app/env/app.env.example` làm mẫu.

`[HÌNH 4.4 — Quyền file env và trạng thái service]`
Ảnh/text gốc: `docs/evidence/m3-app/m3-b5-security-env-evidence.txt`.
Ghi chú: không đưa nội dung `app.env` thật vào báo cáo.

## 4.3. Kịch bản app bị kill và tự khôi phục

Quy trình kiểm chứng:

1. Lấy PID hiện tại của `notes-app`.
2. Gửi `kill -9` để mô phỏng crash.
3. Chờ systemd restart, kiểm tra lại service và journal.
4. Gọi `/healthz` để xác nhận app phục vụ lại.

Kết quả từ `docs/evidence/m3-app/m3-b4-restart-evidence.txt`:

```text
=== PID TRUOC KHI KILL: 4121 ===
=== IS-ENABLED ===
enabled
=== STATUS SAU KHI KILL -9 ===
Active: active (running) since Thu 2026-11-19 20:42:59 +07; 1s ago
Main PID: 4218 (node-MainThread)
...
Nov 19 20:42:53 lab-svc systemd[1]: notes-app.service: Main process exited,
  code=killed, status=9/KILL
Nov 19 20:42:59 lab-svc systemd[1]: notes-app.service: Scheduled restart job,
  restart counter is at 1.
Nov 19 20:42:59 lab-svc systemd[1]: Started Notes App Node.js Service (Block 3).
Nov 19 20:42:59 lab-svc env[4218]: Node.js app listening on 127.0.0.1:8000
```

Thời gian từ lúc kill đến khi app lên lại khoảng **6 giây**, phù hợp `RestartSec=5`.
Service ở trạng thái `enabled`, nên tự lên sau reboot.

Ghi chú: trong log còn đoạn cũ `restart counter is at 174` và `MODULE_NOT_FOUND` trước đó;
đó là sự cố cũ khi entrypoint chưa đúng, không phải kết quả của lần kiểm tra này. Sau khi sửa
`ExecStart` và deploy đúng, restart counter về `1` như đoạn cuối.

## 4.4. Kiểm thử ứng dụng

Bộ test dùng Jest + Supertest:

- `GET /healthz` kiểm tra mã 200 và JSON `{status: "ok", framework: "nodejs"}`.
- `GET /api/notes` kiểm tra trả mảng JSON từ DB thật (khi có `DATABASE_URL`).
- `POST /api/notes` kiểm tra ghi DB và trả `201`, dữ liệu có `id`, `created_at`.

Kết quả từ `docs/evidence/m3-app/m3-b5-test-evidence.txt`:

```text
PASS tests/server.test.js
  ✓ GET /healthz - Trả về mã 200 và trạng thái ok
  Block 3 - Kiểm thử API với Database PostgreSQL thật
    ✓ GET /api/notes - Trả về danh sách từ Database
    ✓ POST /api/notes - Ghi thành công vào Database

Test Suites: 1 passed, 1 total
Tests:       3 passed, 3 total
```

Trong CI không có PostgreSQL, hai test DB được skip có kiểm soát; trên VM có `DATABASE_URL`
thì cả 3 test đều chạy và pass.

## 4.5. Hạn chế và bài học

- Ứng dụng **không có route `/`**; gọi `GET /` qua Nginx trả `404 Cannot GET /` là đúng thiết kế.
  Trang người dùng là `status.lab`, API nằm dưới `/api/notes`.
- Test DB phụ thuộc `DATABASE_URL`; CI không có DB nên chỉ chạy test `/healthz`. Đây là lựa chọn
  có chủ ý để CI không cần dựng PostgreSQL.
- `dotenv` in ra dòng `injected env` trong log; không ảnh hưởng chức năng, có thể giảm log level
  nếu cần.
- Ứng dụng không tự giới hạn tần suất; việc rate limit/security header do Nginx đảm nhận (M2).
- Bài học: entrypoint, `WorkingDirectory` và `EnvironmentFile` phải khớp tuyệt đối; sai một
  đường dẫn sẽ gây `MODULE_NOT_FOUND` hoặc app không kết nối DB.

## Checklist chương 4

- [ ] Điền họ tên/MSSV M3.
- [ ] Chèn ảnh E2E hoặc thay bằng ảnh M3 tự chụp.
- [ ] Đối chiếu lại thời điểm PID/restart với evidence.
- [ ] Bổ sung ảnh `systemctl status` nếu muốn.
