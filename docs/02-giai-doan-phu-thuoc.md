# 02 — Lịch công việc theo block

> Cách đọc: đi từ **Block 1 → Block 8**. Các việc **trong cùng một block được làm song song**; block sau chỉ bắt đầu khi **gate** của block trước đạt.
> Lịch mẫu **09/11/2026 → 03/12/2026** (25 ngày, gồm cuối tuần). Hạn cứng nộp bài: **03/12/2026**; mục tiêu nộp sớm **02/12/2026**.
>
> **Cho AI agent của từng thành viên:** đọc block hiện tại + mục "Đề bài liên quan" + "Repo paths chính" + bảng việc của thành viên mình; đối chiếu `docs/01-phan-cong-thanh-vien.md` và PDF đề bài trước khi sửa. Chỉ sửa path thuộc owner của mình, tạo PR nhỏ, cập nhật evidence/report tương ứng.

---

## 1. Bảng tổng quan

| Block | Ngày (mẫu) | Mục tiêu | Ai làm | Gate / tag |
|---|---|---|---|---|
| **B1** | 09–12/11 (4 ngày) | Chốt hợp đồng, scaffold repo, 2 VM nền + CI | ALL | `contracts` + `architecture` merged; repo/CI xanh; 2 VM SSH được |
| **B2** | 13–15/11 (3 ngày) | Cài khung dịch vụ song song | M1–M5 | Nginx placeholder 2 host; app `/healthz`; DB localhost; menu chạy; tag `v0.1` |
| **B3** | 16–17/11 (2 ngày) | Nối app ↔ DB, systemd, TLS | M1–M5 | App đọc/ghi DB; systemd active; TLS config OK |
| **B4** | 18–19/11 (2 ngày) | E2E qua web | M1–M5 | HTTPS → Nginx → app → DB; 2 vhost; kill app tự restart; tag `v0.2` |
| **B5** | 20–22/11 (3 ngày) | Bảo mật + backup + health-check | M1, M2, M3, M4, M5 | fail2ban ban; auditd event; backup + rsync; alert; rotate log |
| **B6** | 23–24/11 (2 ngày) | Tích hợp toolkit + diễn tập restore | M1–M5 | Xóa dữ liệu → restore khớp; deploy lỗi rollback; shellcheck sạch; tag `v0.3` |
| **B7** | 25–29/11 (5 ngày) | Báo cáo, tổng duyệt, đóng gói | ALL | Demo 12–15' đạt; PDF; `tar.gz`; tag `v1.0` |
| **B8** | 30/11–03/12 (4 ngày) | Buffer, kiểm tra cuối & nộp | ALL | Đã nộp muộn nhất 03/12; mục tiêu 02/12 |

**Quy tắc bất di bất dịch:** gate chưa đạt thì **không** kéo sang block sau; nếu trễ > 1 ngày, cắt phần *nice-to-have* (mục 6) chứ không dời demo.

---

## 2. Chi tiết từng block

### Block 1 — Chốt hợp đồng, scaffold repo & 2 VM nền (09–12/11)

**Mục tiêu:** cả 5 người có cùng "bản vẽ", repo có khung chạy được, và 2 VM sẵn sàng cho các block sau. Đây là block nền; gate phải xong trước B2.

**Đề bài liên quan:** 1.2–1.3, 2.1, 3.1–3.3, 4.1, 5.1.

**Repo paths chính:** `docs/`, `infra/`, `.github/`, `README.md`, `Makefile`, `ops/`, `app/`, `database/`, `web/`.

| Ai | Việc cụ thể | Đầu ra |
|---|---|---|
| M1 | Chốt hypervisor, distro, hostname, IP 2 VM; vẽ sơ đồ mạng; viết `architecture.md` + `contracts.md`; cài 2 VM, hostname `lab-svc`/`lab-bak`, IP tĩnh 2 NIC, user `admin` sudo, SSH key, mount `/srv/data` + `/srv/backup` qua `/etc/fstab`, UFW nền, SSH hardening (ghi rõ đánh đổi nếu để password demo), snapshot `base-clean`; nếu dùng VM2 làm bastion thì cấu hình `ProxyJump` (khuyến khích) | `docs/architecture.md`, `docs/contracts.md`, `infra/`, 2 VM SSH được, `findmnt`, `ufw status`, snapshot |
| M2 | Chốt Nginx hay Apache, tên 2 vhost `app.lab`/`status.lab`, vị trí cert; viết draft config proxy + TLS; chưa cần app thật | ADR web server, `web/nginx/`, `web/tls/` |
| M3 | Chốt Flask/FastAPI, endpoint, port `8000`, service `notes-app`, release path; viết app skeleton `/healthz` + GET/POST stub, `app.env.example`, systemd unit draft, pytest skeleton | ADR app, `app/`, app chạy local `127.0.0.1:8000` |
| M4 | Chốt PostgreSQL/MySQL, schema bảng `notes`, role `notes_app`, đường dẫn backup, retention; viết draft init SQL + `pg_hba.conf` + config localhost | ADR CSDL, `database/postgres/` |
| M5 | **Quản trị repo**: scaffold, `.gitignore`, `.editorconfig`, `.shellcheckrc`, branch protection, issue/label/milestone, PR template, `.github/CODEOWNERS`, `README.md` khung; dựng CI shellcheck + pytest, `Makefile` (`lint`, `test`, `smoke`, `package`); chốt cấu trúc toolkit, format log, config; draft `ops/lib/common.sh` + menu skeleton | Repo có khung chuẩn, CI xanh, issue cho từng người, `ops/` skeleton |

**Gate B1:**

- [ ] `docs/contracts.md` + `docs/architecture.md` đã merge; chốt bảng giá trị ở mục 4.
- [ ] Branch protection `main` + required review + CI + CODEOWNERS đã bật (M5).
- [ ] Mỗi người có issue đầu tiên, biết thư mục sở hữu và đã clone repo.
- [ ] Cả 5 người chạy `make lint` thành công.
- [ ] M1 công bố IP, tài khoản, cổng SSH, snapshot cho cả nhóm.
- [ ] 2 VM SSH được bằng key; không đăng nhập root; `/srv` mount sống sau reboot.
- [ ] M2–M4 có draft config/app/DB init đã commit (chưa deploy lên VM dùng chung).

> Từ đây, M2–M4 không được cài lên VM theo cách thủ công rồi quên commit; mọi cấu hình phải nằm trong repo.

---

### Block 2 — Cài khung dịch vụ song song (13–15/11)

**Mục tiêu:** mỗi thành phần có "khung chạy được", chưa cần nối với nhau.

**Đề bài liên quan:** 2.2, 2.4, 3.2, 4.1, 5.1.

**Repo paths chính:** `web/`, `app/`, `database/`, `ops/`, `security/`.

| Ai | Việc cụ thể | Đầu ra |
|---|---|---|
| M1 | Hoàn thiện SSH/UFW; cài auditd + fail2ban; chạy Lynis baseline lần 1; mở 80/443 chuẩn bị cho web | `security/ssh`, `security/firewall`, `auditd`, Lynis baseline |
| M2 | Cài Nginx, tắt default site; dựng 2 vhost với placeholder (`python3 -m http.server 8000`); sinh cert tự ký (SAN 2 hostname); `nginx -t` | `web/nginx/`, `web/tls/`, curl placeholder |
| M3 | Khung app + `/healthz` + GET/POST stub (SQLite/in-memory); `pytest` skeleton; systemd unit draft; `app.env.example` | App chạy `127.0.0.1:8000` |
| M4 | Cài PostgreSQL, bind `127.0.0.1`; tạo role `notes_app` + schema `notes` + seed; cấp DSN mẫu cho M3; `ss` kiểm tra | `database/postgres/`, DSN trong `contracts.md` |
| M5 | `ops/lib/common.sh`; menu skeleton; `deploy --dry-run`; healthcheck skeleton; smoke test skeleton | Menu chạy, `shellcheck` sạch |

**Gate B2:**

- [ ] Nginx trả placeholder trên `app.lab` và `status.lab`.
- [ ] App `/healthz` chạy local; pytest skeleton xanh.
- [ ] PostgreSQL chỉ nghe `127.0.0.1`; role/schema đã có.
- [ ] Menu chạy, nhập sai không crash.
- [ ] Tag `v0.1-foundation`.

---

### Block 3 — Nối app ↔ DB, systemd, TLS (16–17/11)

**Mục tiêu:** app thật nối DB thật, chạy như dịch vụ; TLS sẵn sàng; deploy bản đầu.

**Đề bài liên quan:** 2.2, 4.1, 6.1–6.2.

**Repo paths chính:** `app/`, `database/`, `web/`, `ops/bin/deploy.sh`, `security/`.

| Ai | Việc cụ thể | Đầu ra |
|---|---|---|
| M3 | Nối DB thật bằng DSN; hoàn thiện GET/POST; đưa bí mật vào `EnvironmentFile` quyền `0640 root:app`; chạy systemd; test local | App đọc/ghi DB; `systemctl status` active |
| M2 | Cấu hình 443 + TLS 1.2/1.3 + redirect 80→443 với placeholder; kiểm tra `nginx -t` | Config TLS, `curl -k` placeholder |
| M1 | Kiểm tra SSH/UFW; mở 443; xác nhận auditd/fail2ban chạy; chụp evidence nền | `ufw status`, `fail2ban-client status` |
| M5 | Deploy v0: copy app/web đúng chỗ, `chown/chmod`, test → reload → xác nhận; smoke test skeleton | `deploy.sh` chạy được, quyền file đúng |
| M4 | Hỗ trợ DSN/quyền; xác nhận app ghi đúng bảng; kiểm tra log DB | Dữ liệu thật trong DB |

**Gate B3:**

- [ ] App đọc/ghi DB qua `127.0.0.1:8000`.
- [ ] `systemctl status notes-app` active; `systemctl is-enabled` enabled.
- [ ] `nginx -t` sạch; TLS config nạp được.
- [ ] Deploy `--dry-run` không phá dịch vụ.

---

### Block 4 — E2E qua web (18–19/11)

**Mục tiêu:** chứng minh luồng thật `HTTPS → Nginx → app → DB`.

**Đề bài liên quan:** 3.2, 3.3, 4.1–4.2, 6.2.

**Repo paths chính:** `web/`, `app/`, `database/`, `security/firewall/`, `tests/smoke.sh`.

| Ai | Việc cụ thể | Đầu ra |
|---|---|---|
| M2 | `proxy_pass` tới app; chuyển `Host`, `X-Real-IP`, `X-Forwarded-For`, `X-Forwarded-Proto`; 2 vhost thật; test `curl -H "Host: ..."` | `web/nginx/sites-available/` hoàn chỉnh |
| M1 | Xác nhận 443 đã mở, 5432 không mở; kiểm tra log/audit | `ufw status verbose` |
| M3 | Đảm bảo service enabled; demo `kill -9` → systemd restart; kiểm tra `journalctl` | Ảnh/text journal |
| M5 | Smoke E2E: HTTPS → 2 vhost → GET/POST → DB; deploy bản thật vào `/opt/notes-app` | `tests/smoke.sh` xanh |
| M4 | Theo dõi DB; xác nhận POST ghi đúng dòng; hỗ trợ lỗi kết nối | Bằng chứng dữ liệu |

**Gate B4:**

- [ ] `curl -k -H "Host: app.lab" https://127.0.0.1/` trả dữ liệu DB.
- [ ] `curl -k -H "Host: status.lab" https://127.0.0.1/` trả trang trạng thái.
- [ ] `curl -I http://app.lab/` → `301`.
- [ ] `kill -9` app → tự restart trong ≤ 10 giây, thấy trong journal.
- [ ] `ss -ltnp` thấy 80/443; DB chỉ `127.0.0.1`.
- [ ] Tag `v0.2-e2e`.

---

### Block 5 — Bảo mật + backup + health-check (20–22/11)

**Mục tiêu:** hoàn thành 3 mảng chiếm 55% điểm: bảo mật, sao lưu, tự động hóa. Các nhánh dưới đây **chạy song song**.

**Đề bài liên quan:** 2.2, 2.3, 2.4, 3.3, 5.1.

**Repo paths chính:** `security/`, `ops/backup/`, `ops/bin/`, `ops/conf/`, `ops/systemd/`, `database/`.

| Ai | Việc cụ thể | Đầu ra |
|---|---|---|
| M1 | auditd theo dõi `/etc/passwd`, `/etc/shadow`; fail2ban SSH + demo ban thật; chọn 3 mục Lynis sẽ khắc phục; ghi evidence | `ausearch`, `fail2ban-client status sshd` |
| M2 | fail2ban web (hoặc jail botsearch nếu app không có login); security headers; rate limit POST; chốt TLS | `nginx.local`, header/rate-limit config |
| M4 | `backup.sh` (DB + web, timestamp, nén, `sha256sum`, retention 7 ngày, lock, kiểm tra disk); `restore.sh`; timer 02:00; `rsync` sang VM2; chạy backup lần 1 | File backup, timer, file trên VM2 |
| M5 | `healthcheck.sh` (CPU/RAM/disk/port/service + ngưỡng); `notify.sh` (msmtp, fallback log); `rotate-logs.sh`; timer health; **mỗi script có `getopts`, `--help`, `set -euo pipefail`, trap ERR, log rõ** | Alert test, log xoay, timer, `--help` chạy được |
| M3 | Siết systemd unit; kiểm tra quyền env; test app; hỗ trợ M4 lấy dữ liệu | Test xanh, evidence quyền file |

**Gate B5:**

- [ ] Một lần ban fail2ban SSH thật; `fail2ban-client status sshd` thấy IP.
- [ ] `ausearch -k identity -i` thấy truy cập file nhạy cảm.
- [ ] Backup có timestamp + checksum; retention xóa bản cũ; timer 02:00; file đã sang VM2.
- [ ] Dừng một service → health-check cảnh báo (email/log).
- [ ] Rotate log tạo `.gz`, giữ N, xóa cũ.

---

### Block 6 — Tích hợp toolkit + diễn tập restore (23–24/11)

**Mục tiêu:** biến các script rời thành một bộ công cụ; **chứng minh restore chạy thật**; làm sạch shellcheck.

**Đề bài liên quan:** 2.3, 2.4, 5.1–5.2.

**Repo paths chính:** `ops/`, `tests/restore-drill.sh`, `docs/runbooks/02-sao-luu-khoi-phuc.md`, `security/lynis/`.

| Ai | Việc cụ thể | Đầu ra |
|---|---|---|
| M4 | Diễn tập restore: xóa bảng/dữ liệu → `restore.sh` → `count(*)` và nội dung khớp; viết runbook | Evidence restore + `docs/runbooks/02-sao-luu-khoi-phuc.md` |
| M5 | Menu gọi backup/restore; deploy rollback thật (cố tình sai config → `nginx -t` fail → rollback); kiểm tra `getopts`/`--help`/trap/log cho **toàn bộ** script; shellcheck sạch; timer health; cập nhật README, tag `v0.3` | Menu đủ chức năng, biên bản rollback, shellcheck sạch, README/tag |
| M1 | Lynis khắc phục ≥ 3 mục, chạy lại; hoàn thiện `architecture.md`; kiểm tra checklist kỹ thuật | Lynis before/after, architecture/checklist |
| M2 | Rà soát TLS/headers/fail2ban web; chụp evidence; viết section báo cáo | Evidence + section |
| M3 | Test cuối; kiểm tra không lộ secret; viết section báo cáo | Test + section |

**Gate B6:**

- [ ] Xóa dữ liệu → restore → dữ liệu khớp (số dòng + nội dung).
- [ ] Deploy config lỗi → tự rollback, dịch vụ vẫn chạy.
- [ ] `shellcheck` sạch toàn bộ script.
- [ ] Mọi script có `--help`, `getopts` khi có tham số, log rõ, `set -euo pipefail` + trap.
- [ ] Menu chạy được tất cả mục, nhập sai không crash.
- [ ] Lynis có điểm trước/sau + 3 mục khắc phục.
- [ ] README được M5 cập nhật theo nội dung M1–M4 gửi.
- [ ] Tag `v0.3-security-backup`.

---

### Block 7 — Báo cáo, tổng duyệt, đóng gói (25–29/11)

**Mục tiêu:** chuyển từ "chạy được" sang "nộp được". Chia 2 nhịp: **25–27/11** viết + tổng duyệt; **28–29/11** freeze + đóng gói.

**Đề bài liên quan:** 1.3, 7, 8, 9, 10.

**Repo paths chính:** `docs/report/`, `docs/evidence/`, `docs/runbooks/03-demo.md`, `README.md`, `tools/package-submission.sh`, `dist/`.

| Ai | Việc cụ thể | Đầu ra |
|---|---|---|
| M1 | Gom section, thống nhất format, xuất PDF; kiểm tra checklist kỹ thuật toàn bộ | Báo cáo PDF, checklist |
| M2 | Chốt section web/TLS + ảnh; rà soát evidence | Section + evidence |
| M3 | Chốt section app/systemd + test; rà soát env/secret | Section + evidence |
| M4 | Chốt section CSDL/backup; chạy lại restore drill trước demo | Section + biên bản drill |
| M5 | Freeze; cập nhật README/CODEOWNERS; viết kịch bản demo 12–15'; chạy 2 buổi tổng duyệt; `package-submission.sh`; manifest; tag `v1.0-demo`; kiểm tra script giữ shebang + chú thích, config là file thật | Demo đạt, README, `tar.gz` đúng mẫu, tag |
| ALL | Mock Q&A: mỗi người 2 câu phần mình + 1 câu cross-component | Ghi chú Q&A |

**Phân công nội dung báo cáo (B7):**

| Phần báo cáo | Người viết | Nội dung bắt buộc |
|---|---|---|
| Tổng quan, sơ đồ VM, bảng phân công | M1 | Hướng đồ án, 2 VM, mạng, ánh xạ 5 vai |
| Hạ tầng, firewall, SSH | M1 | Lý do mở từng cổng, đánh đổi khi để password demo |
| Lynis, auditd, fail2ban | M1 | Điểm trước/sau, 3 mục khắc phục, bằng chứng |
| Web, TLS, 2 virtual host | M2 | Luồng request, proxy header, self-signed vs Let's Encrypt |
| App, systemd, bí mật | M3 | Endpoint, `Restart=on-failure`, journald, quyền `EnvironmentFile` |
| CSDL, backup, restore | M4 | Role tối thiểu, chỉ localhost, lịch/retention, biên bản restore |
| Tự động hóa | M5 | Menu, deploy rollback, health alert, getopts/`--help`, output shellcheck |
| Checklist & README | M1 + M5 | Mapping yêu cầu → bằng chứng; README đủ 4 mục |

**Gate B7:**

- [ ] Demo 12–15 phút chạy đạt 2 lần, không lỗi nghiêm trọng.
- [ ] PDF đủ 6–12 trang, có đủ 5 phần theo đề.
- [ ] Báo cáo có bảng phân công, lý do mở cổng, đánh đổi SSH, Lynis 3 mục, lịch backup, quyền file env, lý do self-signed, output shellcheck.
- [ ] Ảnh/bằng chứng trong báo cáo có chú thích, không chứa mật khẩu/private key.
- [ ] README đủ 4 mục: hướng, sơ đồ VM, phân công, cách tái tạo.
- [ ] `tar.gz` đúng mẫu `MSSV1_MSSV2_...`, có report + script + config + README + manifest.
- [ ] Script giữ shebang + chú thích; config là file thật (không phải ảnh chụp).
- [ ] Giải nén thử ở thư mục mới, đọc README là hiểu cách tái tạo.
- [ ] Tag `v1.0-demo`; snapshot `pre-demo`.

---

### Block 8 — Buffer, kiểm tra cuối & nộp (30/11–03/12)

**Mục tiêu:** chỉ sửa lỗi, không thêm tính năng; **nộp muộn nhất 03/12**, ưu tiên nộp **02/12** để còn buffer.

**Đề bài liên quan:** 1.3, 7, 8, 9, 10.

**Repo paths chính:** `dist/`, `tools/verify-submission.sh`, `docs/checklist.md`, `docs/evidence/`.

| Ai | Việc cụ thể | Đầu ra |
|---|---|---|
| M5 | Chạy lại smoke + restore + shellcheck; kiểm tra README tái tạo; đóng gói bản cuối; kiểm tra manifest/tag; nộp trước 02/12 nếu có thể | Gói nộp cuối |
| M1 | Xác nhận checklist kỹ thuật + evidence bảo mật/hạ tầng; giữ snapshot + bản backup gói nộp ngoài repo | Xác nhận |
| M2 | Sửa lỗi web/TLS/fail2ban còn lại; xác nhận file web/config có trong gói, evidence đã chốt | Fix list web |
| M3 | Sửa lỗi app/systemd còn lại; kiểm tra không lộ secret; xác nhận file app có trong gói | Fix list app |
| M4 | Chạy lại restore lần cuối; xác nhận backup/DB config có trong gói, không kèm file backup thật | Fix list DB |
| ALL | Sửa lỗi nhỏ phát hiện khi tổng duyệt; không thêm feature; lưu bản backup ngoài repo | Fix list đóng |

**Gate B8:** đã nộp muộn nhất **03/12/2026** (mục tiêu 02/12); repo `main` ở tag `v1.0-demo`; gói nộp có report PDF, script, config thật, README, manifest; không có `.env`, private key, file backup/VM.

---

## 3. Sơ đồ phụ thuộc

```text
B1 Chốt hợp đồng + scaffold repo + 2 VM + CI  ── M1 ∥ M2 ∥ M3 ∥ M4 ∥ M5
 │
 ▼
B2 Khung dịch vụ  ── M1 ∥ M2 ∥ M3 ∥ M4 ∥ M5
 │
 ▼
B3 App ↔ DB + systemd + TLS  ── M1 ∥ M2 ∥ M3 ∥ M4 ∥ M5
 │
 ▼
B4 E2E qua web  ── M1 ∥ M2 ∥ M3 ∥ M4 ∥ M5
 │
 ▼
B5 Bảo mật + Backup + Health  ── M1 ∥ M2 ∥ M3 ∥ M4 ∥ M5
 │
 ▼
B6 Toolkit + Restore drill  ── M1 ∥ M2 ∥ M3 ∥ M4 ∥ M5
 │
 ▼
B7 Báo cáo + Tổng duyệt + Đóng gói
 │
 ▼
B8 Buffer + Nộp
```

**Đường găng:** `B1 → B2 → B3 → B4 → B5 → B6 → B7 → B8`.
Trong từng block, các thành viên làm song song; chỉ những việc ghi ở mục 5 mới phải chờ nhau.

---

## 4. Giá trị chốt ở Block 1 (điền và giữ nguyên)

| Hạng mục | Giá trị mẫu | Owner |
|---|---|---|
| Distro | Ubuntu 22.04 LTS Server | M1 |
| Hypervisor | VirtualBox | M1 |
| VM service | `lab-svc` — `192.168.56.10` | M1 |
| VM backup | `lab-bak` — `192.168.56.11` | M1 |
| SSH port | `2222` | M1 |
| Web server | Nginx, 2 host `app.lab`, `status.lab` | M2 |
| App | FastAPI/Flask — `127.0.0.1:8000`, service `notes-app` | M3 |
| Endpoint | `GET /healthz`, `GET /api/notes`, `POST /api/notes` | M3 |
| App path / env | `/opt/notes-app/current`, `/etc/notes-app/app.env` (`0640 root:app`) | M3 |
| DB | PostgreSQL — `127.0.0.1:5432`, DB `notesdb`, role `notes_app` | M4 |
| Bảng | `notes(id, title, body, created_at)` | M4 |
| Backup | `/var/backups/notes` → `backup@192.168.56.11:/srv/backups/notes` | M4 |
| Retention / lịch | 7 ngày, 02:00 hằng ngày, systemd timer | M4 |
| Health | disk 80%, RAM 85%, load 2.0, alert qua msmtp | M5 |
| Log rotate | giữ 7 thế hệ | M5 |

> Đổi giá trị nào ở bảng này phải sửa `docs/contracts.md`, mở PR và báo cả nhóm; không để "hợp đồng một đằng, code một nẻo".

---

## 5. Ai phải chờ ai (chỉ các điểm thật sự chặn)

| Việc | Chờ ai | Chờ gì | Làm gì trong lúc chờ | Block |
|---|---|---|---|---|
| M2 proxy tới app | M3 | Cổng `8000` + `/healthz` | Dùng `python3 -m http.server 8000` làm upstream tạm | B4 |
| M3 nối DB thật | M4 | DSN + schema `notes` | Dùng SQLite/in-memory + repository interface | B3 |
| M4 rsync sang VM2 | M1 | VM2 + SSH/rsync + dung lượng | Viết script, test local trước | B5 |
| M5 menu backup/restore | M4 | `backup.sh` + `restore.sh` + exit code | Làm healthcheck/logrotate song song | B6 |
| M1 Lynis khắc phục | M2, M3, M4 | Cấu hình cuối | Sửa các mục OS-level không phụ thuộc web/DB trước | B6 |
| M5 đóng gói | M1 | PDF cuối | Chuẩn bị manifest, script package | B7 |

**Không có phụ thuộc vòng:**

- Schema thuộc M4; M3 chỉ tiêu thụ. Muốn đổi schema → PR vào `database/`, M4 review.
- Backup logic thuộc M4; M5 chỉ wrapper, không viết lại logic dump/restore.
- Nginx config thuộc M2; M5 chỉ gọi `nginx -t` / `reload`, không sửa config.

---

## 6. Quy tắc chạy song song & xử lý trễ

### Trong cùng block

- Ai xong việc của mình thì **review PR** cho người khác hoặc viết evidence/report, không chờ.
- Không sửa file ngoài vùng sở hữu; nếu buộc phải sửa, PR nhỏ + tag owner.
- Tích hợp `main` hằng ngày; block nào cũng phải giữ `make lint` xanh.
- Việc nặng như restore drill, đổi firewall, kill service: báo nhóm + chụp snapshot trước.

### Khi trễ

| Mức trễ | Hành động |
|---|---|
| ≤ 1 ngày | Tăng ca trong block, nhờ người cùng block hỗ trợ |
| 2–3 ngày | Cắt nice-to-have; giữ must-have; báo cả nhóm |
| > 3 ngày | M1 chủ trì họp 15', cắt scope mạnh (bỏ bastion, bỏ web fail2ban nâng cao, bỏ rate limit), bảo vệ E2E + restore + demo |

### Must-have (không hy sinh)

- 2 VM + SSH + non-root sudo.
- UFW/firewalld, SSH hardening, fail2ban ban, auditd, Lynis + 3 mục.
- Nginx proxy + 2 vhost + TLS tự ký + redirect 80→443.
- App GET/POST thật, systemd `Restart=on-failure`, env quyền hạn chế.
- DB chỉ localhost, role quyền tối thiểu.
- Backup + timestamp + checksum + retention + timer + **restore chạy thật** + rsync VM2.
- Menu, deploy rollback, health-check alert, rotate log, shellcheck sạch.
- Báo cáo PDF + demo + README tái tạo.

### Nice-to-have (cắt trước)

- Bastion + `ProxyJump`.
- CA nội bộ thay vì self-signed đơn.
- fail2ban web custom regex, WAF, rate limit nâng cao.
- HSTS, cipher suite tùy chỉnh sâu.
- Telegram/Slack alert, dashboard, JSON logging.
- Backup mã hóa, replica CSDL, Vagrant/Ansible toàn bộ.

---

## 7. Checklist gate nhanh (dán lên bảng nhóm)

| Gate | Điều kiện tối thiểu |
|---|---|
| B1 | Contract + architecture merged; repo/CI xanh; 2 VM SSH; snapshot |
| B2 | Nginx placeholder 2 host; app health; DB localhost; menu; `v0.1` |
| B3 | App ↔ DB; systemd active; TLS config OK |
| B4 | E2E HTTPS; 2 vhost; 301; restart; `v0.2` |
| B5 | fail2ban ban; auditd; backup + rsync; alert; rotate log |
| B6 | restore khớp; deploy rollback; shellcheck sạch; `v0.3` |
| B7 | Demo đạt; PDF; `tar.gz`; Q&A; `v1.0` |
| B8 | Đã nộp; snapshot + backup ngoài repo |

---

## 8. Đối chiếu yêu cầu đề bài → block

> Bảng này dùng để kiểm tra không sót yêu cầu. Nếu một dòng chưa có block/bằng chứng, bổ sung trước khi qua gate.

| Mục trong đề | Yêu cầu | Block | Người chính | File / bằng chứng |
|---|---|---|---|---|
| 1.1 | VirtualBox/VMware, Ubuntu 22.04/CentOS 9 Server | B1 | M1 | `docs/architecture.md`, ADR-0001 |
| 1.2 | 5 thành viên, bảng phân công, bảo vệ cá nhân | B1, B7 | M1 + ALL | `docs/01`, `docs/report/00` |
| 1.3 | Nộp `MSSV1_...tar.gz` gồm report, script (shebang + chú thích), config thật, README | B7, B8 | M5 | `tools/package-submission.sh`, `dist/` |
| 2.1 | Distro, hostname, non-root sudo | B1 | M1 | `infra/`, `docs/evidence/01-system` |
| 2.2 | UFW/firewalld deny incoming, mở đúng cổng | B1, B2 | M1 | `security/firewall/`, `ufw status` |
| 2.2 | SSH: no root, key auth, đổi port/AllowUsers, đánh đổi | B1 | M1 | `security/ssh/`, `sshd -T` |
| 2.2 | fail2ban SSH, ban trực tiếp | B5 | M1 | `security/fail2ban/jail.d/sshd.local` |
| 2.2 | auditd `/etc/passwd`, `/etc/shadow` | B5 | M1 | `security/auditd/`, `ausearch` |
| 2.2 | Lynis + điểm + 3 mục khắc phục | B2, B6 | M1 | `security/lynis/`, report 04 |
| 2.3 | Backup DB/web, nén, timestamp | B5 | M4 | `ops/backup/backup.sh` |
| 2.3 | Retention 7 ngày tự động | B5 | M4 | `ops/backup/backup.sh`, log retention |
| 2.3 | Cron/systemd timer, ghi lịch báo cáo | B5, B7 | M4 | `ops/systemd/notes-backup.timer` |
| 2.3 | Restore chạy thật, dữ liệu nguyên vẹn | B5, B6 | M4 | `ops/backup/restore.sh`, `tests/restore-drill.sh` |
| 2.4 | Health-check CPU/RAM/disk/port/service | B5 | M5 | `ops/bin/healthcheck.sh` |
| 2.4 | `set -euo pipefail`, trap ERR/EXIT | B1, B5, B6 | M5 | `ops/lib/common.sh`, toàn bộ script |
| 2.4 | Shellcheck sạch + output | B6, B7 | M5 | CI, report 03 |
| 2.4 | Alert mail/msmtp, lỗi mô phỏng kích hoạt | B5, B7 | M5 | `ops/bin/notify.sh`, evidence |
| 3.1 | Luồng browser → web → app → DB, 2 VM | B1, B4 | M1 | `docs/architecture.md` |
| 3.2 | Reverse proxy, proxy header | B2, B3, B4 | M2 | `web/nginx/sites-available/app.conf` |
| 3.2 | ≥ 2 virtual host | B2, B4 | M2 | `app.conf`, `status.conf`, curl Host |
| 3.2 | Firewall đầy đủ | B1, B2, B4 | M1 | `security/firewall/` |
| 3.2 | fail2ban web (khuyến khích) | B5 | M2 | `security/fail2ban/jail.d/nginx.local` |
| 3.2 | 2 VM, sơ đồ; bastion ProxyJump (khuyến khích) | B1 | M1 | `docs/architecture.md` |
| 3.3 | Demo 2 vhost, fail2ban ban, auditd | B5, B7 | M1, M2 | `docs/runbooks/03-demo.md` |
| 4.1 | App thật, endpoint đọc + ghi, nối CSDL | B2, B3, B4 | M3 | `app/src/notes_app/` |
| 4.1 | DB riêng, role tối thiểu, không dùng admin | B2, B3 | M4 | `database/postgres/init/01-roles.sql` |
| 4.1 | DB chỉ nghe localhost, chứng minh `ss` | B2, B4 | M4 | `database/postgres/`, evidence `ss` |
| 4.1 | systemd `Restart=on-failure`, EnvironmentFile, journald | B2, B3 | M3 | `app/systemd/notes-app.service` |
| 4.1 | Bí mật ngoài code, quyền hạn chế | B3, B7 | M3 | `app/env/app.env.example`, evidence `ls -l` |
| 4.1 | Backup CSDL do toolkit đảm nhận | B5 | M4 | `ops/backup/backup.sh` |
| 4.2 | Demo E2E, systemctl active/enabled | B4, B7 | M3, M5 | `tests/smoke.sh` |
| 4.2 | Kill app → systemd restart, journal | B4 | M3 | evidence `journalctl` |
| 4.2 | `ss` chứng minh DB chỉ 127.0.0.1 | B4 | M4 | evidence `ss` |
| 5.1 | Menu CLI, xử lý nhập sai | B2, B6 | M5 | `ops/bin/menu.sh` |
| 5.1 | Deploy, quyền, test → reload → rollback | B3, B6 | M5 | `ops/bin/deploy.sh` |
| 5.1 | Backup + retention + rsync VM2 | B5 | M4 | `ops/backup/`, VM2 |
| 5.1 | Restore từ backup toolkit | B5, B6 | M4 | `ops/backup/restore.sh` |
| 5.1 | Health-check + threshold + alert | B5 | M5 | `ops/bin/healthcheck.sh` |
| 5.1 | Log rotate, giữ N, xóa cũ | B5 | M5 | `ops/bin/rotate-logs.sh` |
| 5.1 | getopts, `--help`, log, shellcheck | B5, B6 | M5 | toàn bộ `ops/` |
| 5.2 | Demo menu, rollback, backup/restore, alert, shellcheck | B7 | M5 + ALL | `docs/runbooks/03-demo.md` |
| 6 | TLS tự ký, HTTPS, redirect, mở 443, lý do | B2, B3, B4, B7 | M2 | `web/tls/`, `web/nginx/`, report 01 |
| 7 | Báo cáo 6–12 trang, đủ mục, ảnh chụp có chú thích | B7 | M1 | `docs/report/`, `docs/evidence/` |
| 8 | Demo 12–15 phút, snapshot trước | B7 | M5 | `docs/runbooks/03-demo.md` |
| 9 | Q&A mỗi thành viên | B7, B8 | ALL | `docs/qa/cau-hoi-van-dap.md` |
| 11 | `/srv` mount qua fstab, sống sau reboot | B1 | M1 | `infra/bootstrap/02-disk-mount.sh` |
| 11 | ≥ 2 VM (bắt buộc nhóm 5) | B1 | M1 | `docs/architecture.md` |

---
