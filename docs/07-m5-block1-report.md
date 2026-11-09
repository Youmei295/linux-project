# 07 — Báo cáo công việc M5, Block 1

## 1. Thông tin chung

| Hạng mục | Giá trị |
|---|---|
| Thành viên | M5 — Tự động hóa, cảnh báo & quản lý repo |
| Block | Block 1 — Chốt hợp đồng, scaffold repo & 2 VM nền |
| Thời gian | 09/11/2026 |
| Branch | `b1-m5` |
| Commit | `5744df5 feat(m5): scaffold repo, CI and ops toolkit for block 1` |
| Phạm vi | Repo management, CI, Makefile, docs khung, ops library, menu skeleton, config format |

M5 **không cần VM** cho các việc trong Block 1. Toàn bộ công việc chạy trên máy local/GitHub và có thể làm song song với M1 khi M1 dựng VM.

---

## 2. Mục tiêu của M5 trong Block 1

Block 1 gộp Block 0 cũ, nên M5 phải:

1. Dựng khung repo đủ chuẩn để M1–M4 bắt đầu commit.
2. Thiết lập CI, lint, Makefile để giữ chất lượng ngay từ đầu.
3. Viết README và tài liệu quản lý repo.
4. Tạo CODEOWNERS, PR/issue template để phân công và review.
5. Dựng thư viện Bash dùng chung và menu skeleton.
6. Chốt format config cho các script sau này.
7. Chuẩn bị version/changelog để tag release.

---

## 3. Những gì đã làm

### 3.1. Repo hygiene

| File | Nội dung | Giúp gì |
|---|---|---|
| `.gitignore` | Chặn `.env`, key, backup, log, `dist/`, VM image, cache Python | Tránh commit secret/artifact lớn; đúng yêu cầu bảo mật và nộp bài |
| `.editorconfig` | Chuẩn charset, line ending, indent | Giảm diff rác giữa 5 thành viên |
| `.shellcheckrc` | `shell=bash`, `external-sources`, `source-path` | Shellcheck hiểu script source thư viện, giảm false positive |
| `.markdownlint.json` | Tắt rule không phù hợp tài liệu dài | Giữ CI markdown xanh mà không phải bẻ dòng thủ công |
| `.markdownlint-cli2.jsonc` | Cấu hình cho markdownlint-cli2 | CI và local dùng cùng một cấu hình |

### 3.2. CI

File: `.github/workflows/ci.yml`

| Job | Việc làm |
|---|---|
| Lint | Cài shellcheck, chỉ kiểm tra file `.sh` không rỗng, `bash -n`, markdownlint |
| Test | Cài dependency, chỉ chạy pytest nếu có test thật |

Điểm quan trọng:

- B1 còn nhiều script placeholder 0 byte. Nếu shellcheck chạy cả file rỗng, nó báo `SC2148` vì thiếu shebang. CI lọc `-size +0c` để tránh lỗi giả.
- Khi M2–M5 viết script thật, CI tự động kiểm tra.
- `pytest` được skip có kiểm soát khi M3 chưa có test, tránh CI đỏ vô nghĩa.

### 3.3. Makefile

File: `Makefile`

| Target | Việc làm |
|---|---|
| `make help` | Liệt kê target |
| `make lint` | shellcheck + markdownlint |
| `make test` | pytest nếu có test |
| `make smoke` | B4, báo chưa implement |
| `make restore` | B6, báo chưa implement |
| `make verify` | B7, báo chưa implement |
| `make report` | B7, báo chưa implement |
| `make package` | B7, báo chưa implement |
| `make clean` | Dọn cache/dist |

Các target chưa tới block tương ứng **fail có chủ đích**, không giả vờ thành công.

### 3.4. README và tài liệu quản lý repo

| File | Nội dung |
|---|---|
| `README.md` | Thông tin nhóm, kiến trúc dự kiến, quick start, cấu trúc repo, quy ước |
| `docs/README.md` | Mục lục tài liệu |
| `docs/repo-management.md` | Branch, branch protection, label, milestone, PR flow, review |
| `docs/deploy-manifest.md` | Bảng nguồn trong repo → đích trên VM |

`README.md` là khung bắt buộc theo mục 1.3 của đề. `deploy-manifest.md` giúp M1–M4 copy file đúng chỗ, tránh deploy sai path.

### 3.5. GitHub templates

| File | Nội dung |
|---|---|
| `.github/CODEOWNERS` | Owner mặc định M5; M1–M4 theo path |
| `.github/pull_request_template.md` | Checklist CI, secret, evidence, owner |
| `.github/ISSUE_TEMPLATE/task.md` | Mẫu issue theo block/thành viên/component |

`CODEOWNERS` đang dùng placeholder `@user-m1`…`@user-m5`; cần thay bằng GitHub username thật.

### 3.6. Thư viện ops dùng chung

File: `ops/lib/common.sh`

Cung cấp:

- `set -euo pipefail`
- `log`, `info`, `warn`, `error`, `die`
- `setup_traps` với trap `ERR`/`EXIT`
- `require_root`, `require_cmd`
- `confirm`
- `with_lock` dùng `flock`
- fallback log về `/tmp` nếu không ghi được `/var/log`

Đây là nền cho toàn bộ script M4/M5 ở các block sau. Các script chỉ cần source file này để có logging, trap và lock thống nhất.

### 3.7. Menu CLI skeleton

File: `ops/bin/menu.sh`

Chức năng:

- Menu tương tác: deploy, backup, restore, healthcheck, rotate log.
- Chạy trực tiếp: `menu.sh deploy --dry-run`.
- `--help`.
- Xử lý nhập sai, không crash.
- Tool chưa implement thì báo rõ và trả mã lỗi.
- Source `common.sh` từ repo hoặc `/usr/local/lib/notes/common.sh`.

### 3.8. Config format

| File | Nội dung |
|---|---|
| `ops/conf/services.conf` | `SERVICES=(nginx notes-app postgresql)`, `PORTS=(80 443 8000 5432)` |
| `ops/conf/thresholds.conf` | disk 80%, RAM 85%, load 2.0, log retention 7, alert email |

`ops/conf/backup.conf` được giữ nguyên cho M4 vì thuộc ownership của M4.

### 3.9. Version & changelog

- `VERSION`: `0.1.0-dev`
- `CHANGELOG.md`: mốc B1 và các việc đang làm

---

## 4. Những gì đã kiểm tra

| Kiểm tra | Kết quả |
|---|---|
| `shellcheck ops/lib/common.sh ops/bin/menu.sh` | Pass |
| `bash -n` 2 script | Pass |
| `make test` | Skip vì chưa có test thật (M3) |
| `make smoke` | Fail có chủ đích: “chưa implement (B4)” |
| `markdownlint-cli2 "**/*.md"` | 0 lỗi, 42 file |
| `menu.sh --help` | Chạy |
| Menu nhập sai `9` rồi `0` | Không crash, thoát sạch |
| `menu.sh healthcheck` | Báo tool chưa implement, exit 1 |

---

## 5. Công việc này giúp gì cho đồ án tổng

### 5.1. Mở đường cho M1–M4

Trước Block 1, repo chỉ có tài liệu và placeholder. M5 tạo:

- cấu trúc repo rõ ràng,
- README,
- quy ước branch/PR,
- CODEOWNERS,
- CI.

Nhờ vậy M1–M4 có nơi commit, biết file nào thuộc ai, và không phải tự dựng quy trình.

### 5.2. Giữ chất lượng ngay từ đầu

- CI shellcheck ngăn script lỗi được merge.
- `bash -n` bắt lỗi cú pháp.
- markdownlint giữ tài liệu sạch.
- pytest sẽ tự chạy khi M3 có test.

Điều này trực tiếp hỗ trợ tiêu chí **Tự động hóa 15%** và yêu cầu “mọi script vượt qua shellcheck”.

### 5.3. Chuẩn hóa script vận hành

`common.sh` là nền cho:

- `backup.sh` / `restore.sh` của M4,
- `deploy.sh`, `healthcheck.sh`, `rotate-logs.sh`, `notify.sh` của M5.

Nhờ đó mọi script có cùng:

- `set -euo pipefail`,
- trap `ERR`/`EXIT`,
- log timestamp,
- lock chống chạy chồng,
- hàm kiểm tra quyền/lệnh.

Điều này giúp đáp ứng mục 2.4 và 5.1 của đề, đồng thời giảm code lặp.

### 5.4. Menu CLI là điểm vào của toàn bộ vận hành

Đề yêu cầu một menu CLI điều phối deploy, backup/restore, healthcheck, rotate log. `menu.sh` là khung điểm vào đó. Các block sau chỉ cần nối tool thật vào menu, không phải thiết kế lại giao diện.

### 5.5. Hỗ trợ sao lưu & khôi phục

`docs/deploy-manifest.md` và `ops/conf` giúp M4/M5 thống nhất:

- file nào copy đi đâu,
- service/port nào cần healthcheck,
- ngưỡng cảnh báo,
- lịch chạy và retention.

Điều này giảm rủi ro backup “chạy được nhưng restore sai chỗ”.

### 5.6. Hỗ trợ báo cáo, demo và nộp bài

- `README.md` đáp ứng mục 1.3.
- `docs/repo-management.md` chứng minh quy trình làm việc nhóm.
- `make lint/test/smoke/...` tạo lệnh thống nhất để demo.
- `VERSION`/`CHANGELOG` hỗ trợ tag `v0.1`, `v1.0-demo`.
- `dist/` sẽ được dùng ở B7 để đóng gói.

### 5.7. Giảm rủi ro mất dữ liệu và lộ secret

`.gitignore` chặn:

- `.env`, key, private key,
- backup, dump,
- log,
- VM image,
- `dist/`.

PR template nhắc kiểm tra secret trước khi merge. Điều này hỗ trợ tiêu chí bảo mật và tránh mất điểm do lộ dữ liệu.

---

## 6. Liên hệ với yêu cầu đề bài

| Yêu cầu | Được hỗ trợ bởi |
|---|---|
| 1.2 — phân công, làm việc nhóm | `docs/repo-management.md`, `CODEOWNERS`, PR/issue template |
| 1.3 — README, script, config, gói nộp | `README.md`, `Makefile`, `VERSION`, `CHANGELOG`, `dist/` |
| 2.4 — `set -euo pipefail`, trap, shellcheck | `common.sh`, CI, Makefile |
| 5.1 — menu CLI, deploy, backup, healthcheck, rotate log | `menu.sh`, `ops/conf`, `common.sh` |
| 5.2 — demo automation | Makefile, menu, CI |
| 7 — báo cáo | docs khung, deploy-manifest, README |
| 11 — checklist | CI, Makefile, `.gitignore`, CODEOWNERS |

---

## 7. Việc còn lại của M5

### 7.1. Cần làm trên GitHub

- Bật branch protection cho `main`:
  - require PR,
  - 1 approval,
  - required checks `Lint`, `Test`,
  - no force push, no delete.
- Tạo label theo `docs/repo-management.md`.
- Tạo milestone B1–B8.
- Thay `@user-m1`…`@user-m5` trong `.github/CODEOWNERS`.

### 7.2. Cần làm ở các block sau

| Block | Việc |
|---|---|
| B2 | `deploy --dry-run`, smoke skeleton, kiểm tra menu |
| B3 | Deploy v0, quyền file |
| B5 | `healthcheck.sh`, `notify.sh`, `rotate-logs.sh` |
| B6 | Menu gọi backup/restore, deploy rollback, shellcheck toàn bộ |
| B7 | `package-submission.sh`, `build-report.sh`, demo, tag `v1.0` |

### 7.3. Không thuộc phạm vi M5

- Nginx/TLS — M2.
- App/systemd — M3.
- PostgreSQL/backup logic — M4.
- VM/network/SSH/UFW — M1.

---

## 8. Cách dùng nhanh

```bash
# Xem lệnh
make help

# Kiểm tra chất lượng
make lint

# Chạy test khi M3 có test
make test

# Menu ops
./ops/bin/menu.sh

# Chạy trực tiếp
./ops/bin/menu.sh healthcheck
```

---

## 9. Kết luận

M5 Block 1 đã tạo **nền móng repo và vận hành** cho toàn đồ án:

- repo sạch, có quy ước,
- CI và lint tự động,
- README/tài liệu quản lý,
- CODEOWNERS/template review,
- thư viện Bash dùng chung,
- menu skeleton,
- config format thống nhất.

Các phần này chưa phải tính năng cuối, nhưng là thứ giúp M1–M4 làm song song mà không conflict, giúp các block sau có chỗ dựa, và giúp đồ án đáp ứng yêu cầu về tự động hóa, báo cáo và nộp bài.
