# 08 — Đánh giá Block 1: M3 (Ứng dụng & systemd)

> Đánh giá branch `feat/m3-init-nodejs` (2 commit) so với phạm vi Block 1 trong `docs/02-giai-doan-phu-thuoc.md`.
> Ngày đánh giá: 10/11/2026 — người đánh giá: M5 (repo maintainer).

## 1. Tóm tắt

| Hạng mục | Kết luận |
|---|---|
| Đúng phạm vi Block 1 | **Có** — draft config, không deploy lên VM dùng chung |
| Chốt hợp đồng kỹ thuật | **Có** — `docs/contracts.md` được điền |
| App skeleton chạy được local | **Có điều kiện** — chạy được, nhưng chưa kiểm chứng bằng test/smoke |
| systemd unit draft | **Có** — còn vài chỗ cần chỉnh trước B3 |
| Test | **Không có** — đề không bắt buộc, nhưng nội bộ nên có smoke |
| Đủ điều kiện merge | **Chưa** — xem mục 5 |
| Hoàn thành Block 1 của M3 | **Khoảng 75%** |

## 2. Đối chiếu với task M3 trong Block 1

Nguồn: `docs/02-giai-doan-phu-thuoc.md`, Block 1.

> M3: Chốt Flask/FastAPI, endpoint, port `8000`, service `notes-app`, release path; viết app skeleton `/healthz` + GET/POST stub, `app.env.example`, systemd unit draft, pytest skeleton

| Task trong B1 | Trạng thái | Bằng chứng trong branch |
|---|---|---|
| Chốt framework | **Đạt** (đổi sang Node.js/Express) | `docs/contracts.md` dòng "App Framework" |
| Chốt endpoint | **Đạt** | `GET /healthz`, `GET /api/notes`, `POST /api/notes` |
| Chốt port 8000 | **Đạt** | `server.js` `process.env.APP_PORT \|\| 8000` |
| Chốt service `notes-app` | **Đạt** | `notes-app.service` |
| Chốt release path | **Đạt** | `/opt/notes-app/current`, `/etc/notes-app/app.env` |
| App skeleton `/healthz` | **Đạt** | `server.js` |
| GET/POST stub | **Đạt** | `server.js` trả dữ liệu stub |
| `app.env.example` | **Gần đạt** | Có, nhưng thiếu newline cuối file |
| systemd unit draft | **Gần đạt** | Có, nhưng `ExecStart` hardcode `/usr/bin/node` |
| pytest skeleton | **Không đạt** | Không có test; đề **không bắt buộc** test |

**Tự đánh giá:** phần scaffolding đạt yêu cầu chức năng; phần test không có nhưng không phải yêu cầu của đề.

## 3. Phân tích chi tiết từng file M3 thêm/sửa

### 3.1. `app/src/server.js` — Đạt

```javascript
app.get('/healthz', ...)   // dùng cho health-check M5 ở B5
app.get('/api/notes', ...) // endpoint đọc (stub)
app.post('/api/notes', ...)// endpoint ghi (stub)
app.listen(PORT, '127.0.0.1', ...) // chỉ nghe localhost — đúng yêu cầu
```

Điểm tốt:

- Bind `127.0.0.1` → đúng yêu cầu "app không nghe ra ngoài".
- Dùng `process.env.APP_PORT` → khớp `app.env.example`.
- Có comment rõ ràng cho từng endpoint.

Điểm cần chỉnh:

- Không có `app.disable('x-powered-by')` — Nginx đặt sau có thể che, nhưng nên tắt.
- Chưa có `express.json({ limit: '1mb' })` → chống POST body lớn.
- Chưa xử lý 404/500 chung.
- Chưa đọc `X-Forwarded-For`/`X-Real-IP` — cần cho access log của Nginx (M2).

Các điểm trên **không chặn merge**, thuộc phạm vi B3/B4.

### 3.2. `app/package.json` — Cần chỉnh

```json
"main": "index.js",        // sai — entry là src/server.js
"scripts": { "test": "echo \"Error: no test specified\" && exit 1" }
```

Cần:

```json
"main": "src/server.js",
"scripts": {
  "start": "node src/server.js",
  "test": "node --test tests/"
}
```

Hoặc nếu không muốn test, đổi `test` thành `node --test --test-reporter=dot tests/` rỗng, hoặc xoá script `test` để CI không chạy.

**Hậu quả nếu không sửa:** `npm start` không chạy đúng; `npm test` luôn fail; M5 không thể thêm bước `npm test` vào CI.

### 3.3. `app/package-lock.json` — Đạt

- `lockfileVersion: 3`
- `express 5.3.0`
- Tốt cho tái lập trên VM2/CI.

Khuyến nghị thêm `engines.node` để chốt version Node (ví dụ `>=20`).

### 3.4. `app/systemd/notes-app.service` — Gần đạt

```ini
User=app
WorkingDirectory=/opt/notes-app/current
EnvironmentFile=/etc/notes-app/app.env
ExecStart=/usr/bin/node src/server.js
Restart=on-failure
RestartSec=5
```

Điểm tốt: đúng cấu trúc, có `Restart=on-failure` (yêu cầu 4.1).

Cần chỉnh:

- `ExecStart` hardcode `/usr/bin/node`. Trên VM, `node` cài qua `nodesource` là `/usr/bin/node`, nhưng nên dùng `/usr/bin/env node` hoặc đường dẫn đã chốt trong manifest.
- Thiếu `After=network-online.target`, `Wants=network-online.target`.
- Thiếu `NoNewPrivileges=true`, `PrivateTmp=true`, `ProtectSystem=strict`, `ProtectHome=true` (khuyến nghị B3).
- Thiếu `StandardOutput=journal`, `StandardError=journal` — mặc định đã là journald nhưng ghi rõ tốt hơn.
- Thiếu newline cuối file.

### 3.5. `app/env/app.env.example` — Gần đạt

```dotenv
APP_ENV=production
APP_PORT=8000
DATABASE_URL=postgresql://notes_app:CHANGE_ME@127.0.0.1:5432/notesdb
```

Tốt: không chứa mật khẩu thật, đúng vị trí.

Cần chỉnh:

- Thiếu newline cuối file.
- Node.js `pg` cần scheme `postgres://` hoặc `postgresql://` — cả hai thường chấp nhận, nhưng nên chốt 1 kiểu trong `docs/contracts.md`.
- B3 cần thêm `NODE_ENV=production` nếu dùng.

### 3.6. `docs/contracts.md` — Đạt nhưng phạm vi lớn

- Điền đủ bảng hợp đồng: distro, VM, SSH, web, app, DB, backup.
- Đổi framework sang Node.js/Express — đúng quyết định của M3.
- File thuộc ownership M1, nên M3 phải tag M1, M2, M4, M5 review.

Rủi ro nhỏ:

- `# Hợp đồng kỹ thuật (Contracts)` — M1 có thể đã định nghĩa heading khác.
- Thiếu SSH hardening value và firewall rule trong hợp đồng.

## 4. Đối chiếu yêu cầu đề bài (phần sẽ thuộc M3)

| Mục PDF | Yêu cầu | B1 cần? | Trạng thái hiện tại |
|---|---|---|---|
| 4.1 | App Flask/FastAPI/Node thật | Chỉ skeleton | Skeleton Node.js đã có |
| 4.1 | ≥ 1 endpoint đọc, ≥ 1 endpoint ghi | Chỉ stub | Stub đã có |
| 4.1 | App nối CSDL | **B3** | Chưa — đúng phạm vi |
| 4.1 | systemd `Restart=on-failure` | Draft ở B1 | Có |
| 4.1 | `EnvironmentFile` cho bí mật | Draft ở B1 | Có |
| 4.1 | Log về journald | B3 | Chưa cấu hình rõ |
| 4.1 | Bí mật không hard-code, quyền hạn chế | B3 | Mẫu đúng, quyền file cần chứng minh sau |
| 4.2 | Demo E2E | B4 | Chưa — đúng phạm vi |
| 4.2 | kill app → systemd restart | B4 | Chưa — đúng phạm vi |

**Kết luận:** trong phạm vi B1, M3 đã làm đúng phần cần làm. Các mục 4.1/4.2 còn lại thuộc B3/B4.

## 5. Điều kiện merge — chặn / không chặn

### Chặn merge (phải sửa)

| Lỗi | Lý do chặn |
|---|---|
| `package.json` `main` sai, script `test` luôn fail | CI/người review chạy `npm test` sẽ đỏ; `npm start` không đúng |
| Thiếu newline cuối `app.env.example`, `notes-app.service` | Vi phạm `.editorconfig`, lint editor báo |
| `docs/contracts.md` đổi hợp đồng chưa có review tag | Quy ước `docs/06-file-ownership.md` |
| CI chưa hỗ trợ Node (việc M5) | Job `Test` sẽ không kiểm tra được app Node khi `npm test` được thêm |

### Không chặn merge, nhưng nên sửa sớm

- `ExecStart` hardcode `/usr/bin/node`.
- Thiếu `NoNewPrivileges`, `PrivateTmp`, `ProtectSystem`.
- `server.js` chưa có `x-powered-by` off, error handler, body limit.
- Chưa đọc `X-Forwarded-*`.

## 6. M3 đã "đạt" Block 1 chưa?

**Về nghiệp vụ: đạt.** M3 đã:

- Chốt framework/endpoint/port/service/path trong hợp đồng.
- Viết skeleton chạy được local với 3 endpoint đúng yêu cầu.
- Viết `app.env.example` không chứa bí mật.
- Draft systemd unit có `Restart=on-failure` và `EnvironmentFile`.
- Chuyển từ Python sang Node.js và xoá file placeholder đúng cách.
- Không deploy lên VM dùng chung — đúng quy tắc B1.

**Về chất lượng merge: chưa.** Cần sửa 3 lỗi nhỏ ở mục 5 và chờ M5 cập nhật CI Node.

**Test:** không phải yêu cầu của đề. Có test thì tốt, không có cũng không mất điểm nếu smoke test trên VM hoạt động ở B4.

## 7. Đề xuất hành động

### M3 làm ngay

1. Sửa `package.json`: `main` → `src/server.js`, thêm `scripts.start`, sửa `scripts.test`.
2. Thêm newline cuối file cho `app.env.example` và `notes-app.service`.
3. Mở PR, tag M1/M2/M4/M5 review `docs/contracts.md`.
4. Ghi chú trong PR: "app skeleton chưa nối DB, sẽ làm ở B3".

### M5 làm song song

1. Cập nhật `ci.yml` để chạy `npm ci && npm test` nếu có `app/package.json`.
2. Thêm `actions/setup-node@v4` với `node-version: 22`.

### Sau khi merge

- M3 chuẩn bị cho B3: nối PostgreSQL, health-check gọi DB, systemd hardening, chứng minh quyền `app.env`.
- M5 chuẩn bị manifest để copy thêm `app/package.json`, `app/package-lock.json`, và chạy `npm ci` trên VM.

## 8. Kết luận một câu

M3 **đã hoàn thành đúng phạm vi Block 1 về mặt chức năng**, chỉ còn 3 lỗi kỹ thuật nhỏ và 1 việc phối hợp CI trước khi merge; thiếu test **không phải** vấn đề vì đề không bắt buộc.
