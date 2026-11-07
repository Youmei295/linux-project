# 02 — Lịch công việc theo block

> Cách đọc: đi từ **Block 0 → Block 8**. Các việc **trong cùng một block được làm song song**; block sau chỉ bắt đầu khi **gate** của block trước đạt.
> Lịch mẫu **09/11/2026 → 03/12/2026** (25 ngày, gồm cuối tuần). Hạn cứng nộp bài: **03/12/2026**; mục tiêu nộp sớm **02/12/2026**.

---

## 1. Bảng tổng quan

| Block | Ngày (mẫu) | Mục tiêu | Ai làm | Gate / tag |
|---|---|---|---|---|
| **B0** | 09–10/11 (2 ngày) | Chốt hợp đồng & dựng khung repo | ALL | `contracts.md` + `architecture.md` merged; `make lint` chạy |
| **B1** | 11–12/11 (2 ngày) | Dựng 2 VM nền + CI | M1, M5 | 2 VM SSH được; CI xanh |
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

### Block 0 — Chốt hợp đồng & khung repo (09–10/11)

**Mục tiêu:** cả 5 người có cùng một "bản vẽ" trước khi viết code. Đây là block ngắn nhưng quyết định phần lớn conflict về sau.

| Ai | Việc cụ thể | Đầu ra |
|---|---|---|
| M1 | Chốt hypervisor, distro, hostname, IP 2 VM; vẽ sơ đồ mạng; viết `architecture.md` + `contracts.md` | `docs/architecture.md`, `docs/contracts.md` |
| M2 | Chốt Nginx hay Apache; tên 2 virtual host; vị trí cert; phác thảo cấu hình proxy | ADR web server + danh sách vhost |
| M3 | Chốt Flask/FastAPI; endpoint, port `8000`, tên service, release path | ADR app + API contract |
| M4 | Chốt PostgreSQL/MySQL; schema bảng `notes`, role `notes_app`, đường dẫn backup, retention | ADR CSDL + schema draft |
| M5 | **Quản trị repo**: tạo scaffold, `.gitignore`, `.editorconfig`, `.shellcheckrc`, branch protection, issue board/label, README khung, CODEOWNERS; chốt cấu trúc toolkit, format log, config; CI skeleton; `Makefile` | Repo có khung chuẩn, CI xanh, issue cho từng người, khung `ops/` |

**Gate B0:**

- [ ] `docs/contracts.md` + `docs/architecture.md` đã merge.
- [ ] Cả 5 người clone repo, chạy `make lint` thành công.
- [ ] Mỗi người có issue đầu tiên và biết mình sở hữu thư mục nào.
- [ ] Branch protection `main` + required review + CI + CODEOWNERS đã bật (M5).
- [ ] Chốt bảng giá trị ở mục 4.

---

### Block 1 — Dựng VM nền & CI (11–12/11)

**Mục tiêu:** có 2 VM dùng chung và bộ khung chất lượng để các block sau chạy song song.

| Ai | Việc cụ thể | Đầu ra |
|---|---|---|
| M1 | Cài 2 VM (Ubuntu 22.04 Server hoặc CentOS Stream 9); hostname `lab-svc` / `lab-bak`; IP tĩnh 2 NIC; user `admin` có sudo; SSH key; mount `/srv/data`, `/srv/backup` qua `/etc/fstab`; UFW nền; SSH hardening; snapshot `base-clean` | 2 VM SSH được, `findmnt`, `ufw status`, snapshot |
| M5 | Hoàn thiện `.gitignore`, `.shellcheckrc`, CI shellcheck, `Makefile` (`lint`, `test`, `smoke`, `package`), issue/PR template, CODEOWNERS; quản lý merge/tag đầu tiên | CI xanh, tag `v0.1` sẵn sàng |
| M2, M3, M4 | Viết draft config / app skeleton / DB init trong branch riêng; **chưa deploy** | File nháp đã commit |

**Gate B1:**

- [ ] M1 công bố IP, tài khoản, cổng SSH, snapshot cho cả nhóm.
- [ ] 2 VM SSH được bằng key; không đăng nhập root.
- [ ] `make lint` xanh; ai cũng pull được code mới.

> Từ đây, M2–M4 không được cài lên VM theo cách thủ công rồi quên commit; mọi cấu hình phải nằm trong repo.

---

### Block 2 — Cài khung dịch vụ song song (13–15/11)

**Mục tiêu:** mỗi thành phần có "khung chạy được", chưa cần nối với nhau.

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

| Ai | Việc cụ thể | Đầu ra |
|---|---|---|
| M3 | Nối DB thật bằng DSN; hoàn thiện GET/POST; đưa bí mật vào `EnvironmentFile` quyền `0640 root:app`; chạy systemd; test local | App đọc/ghi DB; `systemctl status` active |
| M2 | Cấu hình 443 + TLS 1.2/1.3 + redirect 80→443 với placeholder; kiểm tra `nginx -t` | Config TLS, `curl -k` placeholder |
| M1 | Kiểm tra SSH/UFW; mở 443; xác nhận auditd/fail2ban chạy; chụp evidence nền | `ufw status`, `fail2ban-client status` |
| M5 | Deploy v0: test → reload → xác nhận; smoke test skeleton | `deploy.sh` chạy được |
| M4 | Hỗ trợ DSN/quyền; xác nhận app ghi đúng bảng; kiểm tra log DB | Dữ liệu thật trong DB |

**Gate B3:**

- [ ] App đọc/ghi DB qua `127.0.0.1:8000`.
- [ ] `systemctl status notes-app` active; `systemctl is-enabled` enabled.
- [ ] `nginx -t` sạch; TLS config nạp được.
- [ ] Deploy `--dry-run` không phá dịch vụ.

---

### Block 4 — E2E qua web (18–19/11)

**Mục tiêu:** chứng minh luồng thật `HTTPS → Nginx → app → DB`.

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

| Ai | Việc cụ thể | Đầu ra |
|---|---|---|
| M1 | auditd theo dõi `/etc/passwd`, `/etc/shadow`; fail2ban SSH + demo ban thật; chọn 3 mục Lynis sẽ khắc phục; ghi evidence | `ausearch`, `fail2ban-client status sshd` |
| M2 | fail2ban web (hoặc jail botsearch nếu app không có login); security headers; rate limit POST; chốt TLS | `nginx.local`, header/rate-limit config |
| M4 | `backup.sh` (DB + web, timestamp, nén, `sha256sum`, retention 7 ngày, lock, kiểm tra disk); `restore.sh`; timer 02:00; `rsync` sang VM2; chạy backup lần 1 | File backup, timer, file trên VM2 |
| M5 | `healthcheck.sh` (CPU/RAM/disk/port/service + ngưỡng); `notify.sh` (msmtp, fallback log); `rotate-logs.sh`; timer health | Alert test, log xoay, timer |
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

| Ai | Việc cụ thể | Đầu ra |
|---|---|---|
| M4 | Diễn tập restore: xóa bảng/dữ liệu → `restore.sh` → `count(*)` và nội dung khớp; viết runbook | Evidence restore + `docs/runbooks/02-sao-luu-khoi-phuc.md` |
| M5 | Menu gọi backup/restore; deploy rollback thật (cố tình sai config → `nginx -t` fail → rollback); shellcheck toàn bộ; timer health; cập nhật README, tag `v0.3` | Menu đủ chức năng, biên bản rollback, shellcheck sạch, README/tag |
| M1 | Lynis khắc phục ≥ 3 mục, chạy lại; hoàn thiện `architecture.md`; kiểm tra checklist kỹ thuật | Lynis before/after, architecture/checklist |
| M2 | Rà soát TLS/headers/fail2ban web; chụp evidence; viết section báo cáo | Evidence + section |
| M3 | Test cuối; kiểm tra không lộ secret; viết section báo cáo | Test + section |

**Gate B6:**

- [ ] Xóa dữ liệu → restore → dữ liệu khớp (số dòng + nội dung).
- [ ] Deploy config lỗi → tự rollback, dịch vụ vẫn chạy.
- [ ] `shellcheck` sạch toàn bộ script.
- [ ] Menu chạy được tất cả mục, nhập sai không crash.
- [ ] Lynis có điểm trước/sau + 3 mục khắc phục.
- [ ] README được M5 cập nhật theo nội dung M1–M4 gửi.
- [ ] Tag `v0.3-security-backup`.

---

### Block 7 — Báo cáo, tổng duyệt, đóng gói (25–29/11)

**Mục tiêu:** chuyển từ "chạy được" sang "nộp được". Chia 2 nhịp: **25–27/11** viết + tổng duyệt; **28–29/11** freeze + đóng gói.

| Ai | Việc cụ thể | Đầu ra |
|---|---|---|
| M1 | Gom section, thống nhất format, xuất PDF; kiểm tra checklist kỹ thuật toàn bộ | Báo cáo PDF, checklist |
| M2 | Chốt section web/TLS + ảnh; rà soát evidence | Section + evidence |
| M3 | Chốt section app/systemd + test; rà soát env/secret | Section + evidence |
| M4 | Chốt section CSDL/backup; chạy lại restore drill trước demo | Section + biên bản drill |
| M5 | Freeze; cập nhật README/CODEOWNERS; viết kịch bản demo 12–15'; chạy 2 buổi tổng duyệt; `package-submission.sh`; manifest; tag `v1.0-demo` | Demo đạt, README, `tar.gz` đúng mẫu, tag |
| ALL | Mock Q&A: mỗi người 2 câu phần mình + 1 câu cross-component | Ghi chú Q&A |

**Gate B7:**

- [ ] Demo 12–15 phút chạy đạt 2 lần, không lỗi nghiêm trọng.
- [ ] PDF đủ 6–12 trang, có đủ 5 phần theo đề.
- [ ] `tar.gz` đúng mẫu `MSSV1_MSSV2_...`, có report + script + config + README + manifest.
- [ ] Giải nén thử ở thư mục mới, đọc README là hiểu cách tái tạo.
- [ ] Tag `v1.0-demo`; snapshot `pre-demo`.

---

### Block 8 — Buffer, kiểm tra cuối & nộp (30/11–03/12)

**Mục tiêu:** chỉ sửa lỗi, không thêm tính năng; **nộp muộn nhất 03/12**, ưu tiên nộp **02/12** để còn buffer.

| Ai | Việc cụ thể | Đầu ra |
|---|---|---|
| M5 | Chạy lại smoke + restore + shellcheck; kiểm tra README tái tạo; đóng gói bản cuối; kiểm tra manifest/tag; nộp trước 02/12 nếu có thể | Gói nộp cuối |
| M1 | Xác nhận checklist kỹ thuật; giữ snapshot + bản backup gói nộp ngoài repo | Xác nhận |
| ALL | Sửa lỗi nhỏ phát hiện khi tổng duyệt; không thêm feature; lưu bản backup ngoài repo | Fix list đóng |

**Gate B8:** đã nộp muộn nhất **03/12/2026** (mục tiêu 02/12); repo `main` ở tag `v1.0-demo`.

---

## 3. Sơ đồ phụ thuộc

```text
B0 Chốt hợp đồng
 │
 ▼
B1 VM nền + CI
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

**Đường găng:** `B0 → B1 → B2 → B3 → B4 → B5 → B6 → B7 → B8`.
Trong từng block, các thành viên làm song song; chỉ những việc ghi ở mục 5 mới phải chờ nhau.

---

## 4. Giá trị chốt ở Block 0 (điền và giữ nguyên)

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
| B0 | Contract + architecture merged; `make lint` xanh |
| B1 | 2 VM SSH; snapshot; CI xanh |
| B2 | Nginx placeholder 2 host; app health; DB localhost; menu; `v0.1` |
| B3 | App ↔ DB; systemd active; TLS config OK |
| B4 | E2E HTTPS; 2 vhost; 301; restart; `v0.2` |
| B5 | fail2ban ban; auditd; backup + rsync; alert; rotate log |
| B6 | restore khớp; deploy rollback; shellcheck sạch; `v0.3` |
| B7 | Demo đạt; PDF; `tar.gz`; Q&A; `v1.0` |
| B8 | Đã nộp; snapshot + backup ngoài repo |
