# 08 — Đánh giá Block 1 của M3

> Phạm vi: **chỉ Block 1** theo `docs/02-giai-doan-phu-thuoc.md`.
> Không đánh giá các việc B3/B4/B5 như nối CSDL, E2E, journald, restart demo — các phần đó chưa tới block.
> Ngày đánh giá: 10/11/2026 — người đánh giá: M5.

---

## 1. Trạng thái branch

| Hạng mục | Giá trị |
|---|---|
| Branch | `origin/feat/m3-init-nodejs` |
| Commit | `1c98903 feat(m3): khoi tao skeleton nodejs cho block 1 va cap nhat hop dong` |
| Commit | `bb690ac fix(m3): them dong trong o cuoi file contracts.md de pass lint` |
| Base | `origin/main` — `904ab1f` (đã up to date) |
| Framework | Chuyển từ Python sang Node.js/Express |
| Deploy lên VM dùng chung | Không — đúng quy tắc B1 |

---

## 2. Checklist Block 1 của M3

Nguồn task: `docs/02-giai-doan-phu-thuoc.md`, Block 1.

| Task B1 | Trạng thái | Bằng chứng |
|---|---|---|
| Chốt framework, endpoint, port, service, release path | **Đạt** | `docs/contracts.md` |
| App skeleton `/healthz` | **Đạt** | `app/src/server.js` |
| GET/POST stub | **Đạt** | `GET /api/notes`, `POST /api/notes` |
| Bind `127.0.0.1:8000` | **Đạt** | `server.js` |
| `app.env.example` | **Đạt** | `app/env/app.env.example` |
| systemd unit draft | **Đạt** | `app/systemd/notes-app.service` |
| Test skeleton | **Không có** | Đề không bắt buộc; CI sẽ skip |
| Commit vào branch riêng | **Đạt** | 2 commit, đúng tiền tố `feat(m3)` / `fix(m3)` |
| Không deploy lên VM dùng chung | **Đạt** | Không có bằng chứng deploy |

**Kết luận phạm vi B1:** M3 đã làm đúng phần cần làm. Đây là skeleton, chưa phải app hoàn chỉnh.

---

## 3. Chi tiết từng file M3 thêm/sửa

### 3.1. `app/src/server.js` — Đạt

- Có 3 endpoint đúng hợp đồng: `/healthz`, `GET /api/notes`, `POST /api/notes`.
- Bind `127.0.0.1`, không nghe ra ngoài.
- Đọc port từ `APP_PORT`.
- Trả stub JSON; đúng phạm vi B1.

Không cần thêm ở B1:

- Kết nối PostgreSQL.
- Xử lý `X-Forwarded-*`.
- Error handler/body limit.
- Tắt `x-powered-by`.

Các phần đó thuộc B3/B4.

### 3.2. `app/package.json` — Cần chỉnh nhỏ

Hiện tại:

```json
"main": "index.js",
"scripts": {
  "test": "echo \"Error: no test specified\" && exit 1"
}
```

Vấn đề:

- `main` không trỏ tới `src/server.js`.
- Thiếu `scripts.start`.
- `scripts.test` cố tình fail.

Đề xuất:

```json
"main": "src/server.js",
"scripts": {
  "start": "node src/server.js",
  "test": "node --test tests/"
}
```

Nếu chưa có test, có thể bỏ `scripts.test`; CI sẽ tự skip khi không thấy file test.

### 3.3. `app/package-lock.json` — Đạt

- `lockfileVersion: 3`
- `express 5.3.0`
- Có lockfile giúp `npm ci` tái lập trên VM/CI.

### 3.4. `app/systemd/notes-app.service` — Đạt (draft)

Có đúng các thành phần B1:

- `User=app`
- `WorkingDirectory=/opt/notes-app/current`
- `EnvironmentFile=/etc/notes-app/app.env`
- `ExecStart=/usr/bin/node src/server.js`
- `Restart=on-failure`
- `RestartSec=5`

Ghi chú nhỏ, không chặn B1:

- `ExecStart` đang hardcode `/usr/bin/node`; nên chốt đường dẫn Node trên VM hoặc dùng `/usr/bin/env node`.
- Thiếu newline cuối file.
- Các hardening như `NoNewPrivileges`, `PrivateTmp`, `ProtectSystem` để B3.

### 3.5. `app/env/app.env.example` — Đạt

```dotenv
APP_ENV=production
APP_PORT=8000
DATABASE_URL=postgresql://notes_app:CHANGE_ME@127.0.0.1:5432/notesdb
```

- Không chứa mật khẩu thật.
- Khớp contract.
- Chỉ cần thêm newline cuối file.

### 3.6. `docs/contracts.md` — Đạt, cần review

- Điền đủ bảng hợp đồng.
- Ghi framework Node.js/Express.
- File thuộc M1, nên M3 cần tag M1/M2/M4/M5 review khi đổi hợp đồng.

---

## 4. Test có phải yêu cầu Block 1 không?

**Không.**

- Đề bài không bắt buộc unit test.
- Block 1 chỉ yêu cầu skeleton, không yêu cầu test.
- CI hiện tại được thiết kế: nếu có test Node/Python thì chạy, nếu không có thì skip, không chặn.
- M3 không có test **không phải lỗi chặn merge**.

Nếu sau này M3 thêm test:

- `app/**/*.test.js`, `*.spec.js`, `test_*.js` → CI chạy `npm ci` + `npm test`.
- `app/**/test_*.py` → CI chạy pytest.
- Không có file test → CI báo “Chưa có test, bỏ qua”.

---

## 5. Điều kiện merge

### Cần sửa trước khi merge

| # | Việc | Lý do |
|---|---|---|
| 1 | Sửa `package.json`: `main`, `start`, `test` | `npm start`/`npm test` phải đúng; tránh script fail cố ý |
| 2 | Thêm newline cuối `app.env.example`, `notes-app.service` | Vi phạm `.editorconfig` |
| 3 | Tag M1/M2/M4/M5 review `docs/contracts.md` | Đổi hợp đồng framework |

### Đã xử lý ở phía M5

- CI đã được sửa trên `b1-m5`:
  - phát hiện test Node/Python,
  - chạy `npm ci` + `npm test` nếu có test Node,
  - chạy pytest nếu có test Python,
  - không có test thì skip, CI vẫn xanh.

### Không chặn merge

- `ExecStart` hardcode `/usr/bin/node`.
- Thiếu systemd hardening.
- `server.js` chưa có error handler/body limit.
- Chưa đọc `X-Forwarded-*`.

Các việc này thuộc B3/B4, không phải B1.

---

## 6. Những gì **không** đánh giá trong tài liệu này

Các mục sau chưa tới block của M3:

- Nối PostgreSQL, role `notes_app`, DSN thật — B3.
- Chứng minh `ss` DB chỉ localhost — B2/B4.
- `systemctl status`, kill app restart, journald — B4.
- Quyền `EnvironmentFile` `0640 root:app` — B3.
- E2E qua Nginx/TLS — B4.
- Test/restore drill — B5/B6.

---

## 7. Kết luận

**M3 đã hoàn thành đúng phạm vi Block 1 về chức năng.**

Còn 3 việc nhỏ trước merge:

1. Sửa `package.json`.
2. Thêm newline cuối 2 file.
3. Tag review `docs/contracts.md`.

Thiếu test **không phải** điều kiện merge. CI đã được sửa để “có test thì chạy, không có thì bỏ qua”, nên M3 không bị chặn bởi test.

Sau khi sửa 3 việc trên, branch M3 đủ điều kiện merge vào `main`.
