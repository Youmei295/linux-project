# 01 — Phân công công việc 5 thành viên

> Căn cứ: mục 1.2 và mục 3–5 của đề bài. Mỗi thành viên sở hữu một mảng, **nhưng vẫn phải hiểu toàn hệ thống** vì vấn đáp hỏi bất kỳ ai.
> Mã thành viên dùng xuyên suốt repo: `M1`…`M5`. Điền MSSV/Họ tên vào bảng đầu tiên khi chốt nhóm.

---

## 0. Nguyên tắc phân công

1. **5 vai theo gợi ý của đề**: hạ tầng & mạng; reverse proxy & bảo mật web; ứng dụng & systemd; CSDL & sao lưu; bộ công cụ tự động hóa & cảnh báo.
2. **Mỗi thành viên là owner một vùng thư mục** (xem `docs/00-cau-truc-repo.md`), không sửa chéo không qua PR.
3. **Mỗi mảng có một "A" (Accountable)** chịu trách nhiệm cuối; người khác có thể hỗ trợ nhưng không thay thế phần bảo vệ cá nhân.
4. **Điểm cá nhân**: phải demo được phần mình + trả lời được câu hỏi tổng thể. Vì vậy mỗi người có mục "Q&A bắt buộc" bên dưới.
5. **Không có việc "chỉ viết báo cáo"**: ai cũng làm kỹ thuật + viết phần mình.

---

## 1. Bảng tổng quan

| Mã | Vai trò | Mảng chính | Thư mục sở hữu | Thành phần đề bài |
|---|---|---|---|---|
| M1 | Hạ tầng & mạng + trưởng nhóm kỹ thuật | VM, mạng, tài khoản, firewall, SSH, fail2ban SSH, auditd, Lynis, điều phối tích hợp kỹ thuật | `infra/`, `security/ssh`, `security/firewall`, `security/auditd`, `security/lynis`, `docs/architecture.md`, `docs/contracts.md` | Mục 2.1, 2.2, 3.1, 3.2 (phần hạ tầng) |
| M2 | Reverse proxy & bảo mật web | Nginx/Apache, ≥2 virtual host, proxy headers, TLS tự ký, redirect 80→443, fail2ban web, rate limit | `web/`, `security/fail2ban/jail.d/nginx.local` | Mục 3.2, 3.3, 6 |
| M3 | Ứng dụng & systemd | Flask/FastAPI, endpoint đọc/ghi, tích hợp CSDL, systemd unit, EnvironmentFile, journald, restart | `app/` | Mục 4.1, 4.2 |
| M4 | CSDL & sao lưu/khôi phục | PostgreSQL/MySQL, role quyền tối thiểu, chỉ nghe localhost, backup + retention + timer + rsync VM2, restore | `database/`, `ops/backup/`, `ops/systemd/notes-backup.*`, `docs/runbooks/02-sao-luu-khoi-phuc.md` | Mục 2.3, 4.1 (phần CSDL), 5.1 (backup/restore) |
| M5 | Tự động hóa, cảnh báo & quản lý repo | Menu CLI, deploy + rollback, health-check, alert, xoay log, shellcheck/CI, packaging, điều phối demo, **quản trị repo** (branch, issue, tag, release, README, CODEOWNERS) | `ops/lib`, `ops/bin`, `ops/conf` (trừ backup), `ops/systemd` (trừ backup), `.github/`, `Makefile`, `tests/`, `tools/`, `README.md`, `docs/00`, `docs/03`, `docs/06`, `docs/README.md`, `docs/deploy-manifest.md`, `VERSION`, `CHANGELOG.md`, `.gitignore`, `.editorconfig`, `.shellcheckrc` | Mục 2.4, 5.1, 5.2 + quản lý repo |

**Vai phụ (kiêm nhiệm, không tăng người):**

| Vai | Người | Việc |
|---|---|---|
| Trưởng nhóm / điều phối tích hợp kỹ thuật | M1 | Chốt hợp đồng kỹ thuật, chủ trì sync, điều phối tích hợp, chốt snapshot |
| Repo maintainer | M5 | Khởi tạo/scaffold repo, branch protection, issue/label, review/merge, CI, CODEOWNERS, tag/release, README |
| Release manager | M5 | Feature freeze, chạy demo nội bộ, đóng gói `tar.gz`, kiểm tra manifest |
| Thư ký bằng chứng | M2 | Nhắc mọi người lưu evidence đúng quy ước, kiểm tra ảnh trước khi nộp |
| Điều phối báo cáo | M1 | Gom section, thống nhất format, xuất PDF |
| Điều phối demo | M5 | Viết kịch bản 12–15 phút, phân vai, bấm giờ |

---

## 2. Chi tiết từng thành viên

### 2.1 Thành viên 1 — Hạ tầng & mạng (M1)

**Mục tiêu:** có 2 VM ổn định, mạng rõ ràng, tài khoản/nền tảng an toàn để 4 người còn lại làm việc; hoàn thành phần gia cố hệ điều hành.

**Yêu cầu đề bài liên quan:** 2.1 (hệ thống, hostname, non-root sudo), 2.2 (firewall, SSH, fail2ban, auditd, Lynis), 3.1–3.3 (≥2 VM, sơ đồ), checklist mục 11.

| ID | Công việc | Chi tiết / tiêu chí hoàn thành | Đầu ra |
|---|---|---|---|
| M1-01 | Dựng 2 VM nền | Ubuntu 22.04 Server (hoặc CentOS Stream 9 — chốt ADR), hostname `lab-svc` / `lab-bak`, 2 NIC (NAT để cài package + Host-only để lab), IP tĩnh, snapshot `base-clean` | `docs/architecture.md`, `infra/vm/`, ảnh `ip -br a` |
| M1-02 | Tài khoản quản trị non-root | User `admin` (hoặc tên nhóm chọn) có sudo, SSH key từ máy host, không dùng root cho việc hằng ngày; ghi đánh đổi nếu cho phép password demo | `infra/bootstrap/01-users-sudo.sh`, ảnh `id`, `sudo -l` |
| M1-03 | Phân vùng dữ liệu + backup | Mount `/srv/data`, `/srv/backup` qua `/etc/fstab` bằng UUID; kiểm tra tồn tại sau reboot; quyền hợp lý | `infra/bootstrap/02-disk-mount.sh`, `df -h`, `findmnt` |
| M1-04 | Tường lửa | UFW/firewalld mặc định **deny incoming**, allow đúng: SSH (cổng đã đổi), 80, 443; giới hạn nguồn nếu được; bật logging; ghi lý do từng cổng | `security/firewall/...`, `ufw status verbose` |
| M1-05 | Gia cố SSH | `PermitRootLogin no`, `PasswordAuthentication no` (hoặc nêu đánh đổi), xác thực khóa, đổi cổng **hoặc** `AllowUsers`, `MaxAuthTries`, `LoginGraceTime`; chạy `sshd -t` trước reload | `security/ssh/sshd_config.d/99-hardening.conf` |
| M1-06 | fail2ban cho SSH | Jail `sshd`, `maxretry=3`, `findtime=10m`, `bantime=1h`; demo ban thật bằng SSH sai mật khẩu; lưu `fail2ban-client status sshd` | `security/fail2ban/jail.d/sshd.local`, log/ảnh ban |
| M1-07 | auditd | Theo dõi ghi/đọc `/etc/passwd` và `/etc/shadow` (`-w ... -p wa -k identity`); `augenrules --load`; chứng minh bằng `ausearch -k identity -i` | `security/auditd/rules.d/10-identity.rules`, output `ausearch` |
| M1-08 | Lynis | Chạy baseline, ghi điểm; khắc phục ≥ 3 mục (gợi ý: SSH, sysctl, banner, password policy, unattended-upgrades); chạy lại, lưu trước/sau | `security/lynis/baseline.txt`, `after.txt`, bảng 3 mục |
| M1-09 | Sơ đồ mạng & bastion (khuyến khích) | Sơ đồ 2 VM + chiều traffic; nếu dùng VM2 làm bastion thì cấu hình `ProxyJump` và demo | `docs/architecture.md`, `infra/inventory/hosts.example.ini` |
| M1-10 | Runbook cài đặt | Hướng dẫn từ VM trắng → hệ thống chạy; gửi nội dung hạ tầng cho M5 cập nhật README | `docs/runbooks/00-cai-dat-tu-dau.md` |

**Phối hợp / bàn giao:**

- Bàn giao **IP + tài khoản + snapshot nền** cho M2–M5 ngay cuối ngày 2 (đây là blocker lớn nhất).
- Cấp rule firewall cho 80/443 (M2), 5432 **không** mở ra ngoài (M4), cổng rsync/SSH cho VM2 (M4).
- Phối hợp M2: fail2ban web dùng chung dịch vụ, nhưng file jail tách riêng.
- Phối hợp M4: mở SSH/rsync giữa 2 VM, xác nhận VM2 nhận backup.
- Phối hợp M5: cung cấp tên service, cổng, đường dẫn log để health-check.

**Bằng chứng demo (M1 trình bày):**

1. `ufw status verbose` + giải thích từng cổng.
2. `sshd -T | grep -E 'permitrootlogin|passwordauthentication|port|allowusers'`.
3. Một lần ban fail2ban trực tiếp.
4. `ausearch -k identity -i` thấy truy cập `/etc/passwd`/`/etc/shadow`.
5. Điểm Lynis trước/sau + 3 mục đã sửa.

**Q&A bắt buộc:**

- Vì sao mở đúng các cổng đó? Mỗi cổng bị lạm dụng thì hậu quả gì?
- `PermitRootLogin no` và xác thực khóa ngăn chặn cụ thể điều gì?
- fail2ban đọc log nào, ban ở đâu, làm sao gỡ ban?
- auditd rule `-w ... -p wa` bắt sự kiện gì? Đọc log bằng lệnh nào?
- Lynis đã khắc phục 3 mục nào, thay đổi file nào?
- Vì sao cần ≥ 2 VM và đặt backup ở VM2?

**Rủi ro & giảm thiểu:** M1 là blocker → ưu tiên xong M1-01/02/04/05 trong 48h; các bạn còn lại có thể cài song song từ cùng ISO trên VM riêng rồi đồng bộ cấu hình sau.

---

### 2.2 Thành viên 2 — Reverse proxy & bảo mật web (M2)

**Mục tiêu:** mọi request từ ngoài đi qua web server tới app; ≥ 2 virtual host; HTTPS tự ký; cấu hình web an toàn và giải thích được lựa chọn TLS.

**Yêu cầu đề bài liên quan:** 3.2 (reverse proxy, ≥2 vhost), 3.3 (demo curl Host), 6 (TLS/HTTPS), 2.2 (fail2ban web khuyến khích).

| ID | Công việc | Chi tiết / tiêu chí hoàn thành | Đầu ra |
|---|---|---|---|
| M2-01 | Cài web server | Nginx (khuyến nghị) hoặc Apache; tắt default site; `nginx -t` sạch; service enabled | `web/nginx/nginx.conf`, ảnh `systemctl status nginx` |
| M2-02 | Virtual host ứng dụng | `server_name app.lab` (hoặc tên chốt), `proxy_pass http://127.0.0.1:8000`, chuyển `Host`, `X-Real-IP`, `X-Forwarded-For`, `X-Forwarded-Proto`, timeout, `client_max_body_size`, websocket nếu cần | `web/nginx/sites-available/app.conf` |
| M2-03 | Virtual host thứ 2 | Trang trạng thái tĩnh `status.lab` (hoặc site thứ hai), phục vụ từ `/var/www/status`; chứng minh cùng một web server | `web/nginx/sites-available/status.conf`, `web/static/status/index.html` |
| M2-04 | Chứng chỉ tự ký | `openssl req -x509` với SAN cho cả 2 hostname, hạn 1 năm; khóa `0600`, không commit private key; lưu script sinh cert | `web/tls/openssl.cnf`, `generate-selfsigned.sh`, ảnh `openssl x509 -text` |
| M2-05 | HTTPS + redirect | `listen 443 ssl http2`, TLS 1.2/1.3, cipher hợp lý; khối 80 trả `301` sang HTTPS; mở 443 trên firewall (phối hợp M1) | config `sites-available/app.conf`, `curl -I` 301 |
| M2-06 | Gia cố web | Ẩn version, security headers (`X-Content-Type-Options`, `X-Frame-Options`, `Referrer-Policy`, HSTS mức cơ bản), giới hạn method, rate limit endpoint đăng nhập/POST | `snippets/`, config `limit_req` |
| M2-07 | fail2ban tầng web | Jail `nginx-http-auth`/`nginx-botsearch` hoặc custom theo access log; nếu app có login thì bảo vệ endpoint đó | `security/fail2ban/jail.d/nginx.local` |
| M2-08 | Kiểm thử & bằng chứng | `curl -k -H "Host: app.lab" https://127.0.0.1/`; `curl -k https://app.lab/`; `curl -I http://app.lab/`; `ss -ltnp` thấy 80/443; log access | `docs/evidence/m2-web-tls/` |
| M2-09 | Viết báo cáo phần web/TLS | Luồng request, proxy header, lý do self-signed vs Let's Encrypt trong lab cô lập, cấu hình TLS | `docs/report/01-ha-tang-web-bao-mat.md` (phần M2) |

**Phối hợp / bàn giao:**

- Nhận từ M3: **cổng app + endpoint health** (`127.0.0.1:8000`, `/healthz`) để proxy đúng; trước khi có app, dùng placeholder `python -m http.server 8000` để test.
- Nhận từ M1: VM, IP, quyền mở 80/443; nhờ M1 mở 443 sau khi cấu hình xong.
- Bàn giao cho M5: đường dẫn config, tên service `nginx`, site root, cách reload an toàn (`nginx -t` trước `reload`).
- Phối hợp M4/M3: nếu app có login, thống nhất endpoint và mã lỗi để cấu hình fail2ban/rate limit.

**Bằng chứng demo (M2 trình bày):**

1. `curl -k -H "Host: app.lab" https://127.0.0.1/` → phản hồi từ app.
2. `curl -k -H "Host: status.lab" https://127.0.0.1/` → trang trạng thái.
3. `curl -I http://app.lab/` → `301 Location: https://...`.
4. `openssl s_client -connect app.lab:443 -servername app.lab` (hoặc `curl -vk`) chứng minh cert.
5. `ss -ltnp | grep -E ':80|:443'`.
6. (Khuyến khích) một lần fail2ban web ban IP khi dò login.

**Q&A bắt buộc:**

- Một request đi từ browser → Nginx → app → DB gồm những bước nào? Header nào được thêm?
- Vì sao dùng reverse proxy thay vì cho app nghe trực tiếp 80/443?
- Vì sao self-signed thay vì Let's Encrypt trong lab? Điều kiện nào thì Let's Encrypt chạy được?
- `proxy_pass` tới `127.0.0.1` khác gì tới IP LAN?
- TLS 1.2/1.3 khác gì, cert tự ký có mã hóa không?
- Làm sao reload Nginx an toàn, nếu config lỗi thì sao?

**Rủi ro & giảm thiểu:** chờ app → dùng placeholder; cert làm sớm không phụ thuộc app; conflict fail2ban → tách file `sshd.local` / `nginx.local`.

---

### 2.3 Thành viên 3 — Ứng dụng & systemd (M3)

**Mục tiêu:** ứng dụng thật, có đọc/ghi CSDL, chạy như dịch vụ systemd, không hard-code bí mật, tự khởi động lại khi chết.

**Yêu cầu đề bài liên quan:** 4.1, 4.2.

| ID | Công việc | Chi tiết / tiêu chí hoàn thành | Đầu ra |
|---|---|---|---|
| M3-01 | Khung ứng dụng | Flask/FastAPI (chốt ADR), cấu trúc rõ, endpoint `GET /healthz` trả trạng thái; chạy local cổng 8000 | `app/src/`, `app/requirements.txt` |
| M3-02 | Endpoint đọc & ghi | `GET /api/notes` (đọc) + `POST /api/notes` (ghi), validate input, trả mã lỗi hợp lý; không lộ stack trace | `app/src/routes.py` |
| M3-03 | Tích hợp CSDL | Dùng DSN từ biến môi trường; connection pool; câu lệnh tham số hóa; tuân thủ schema/role do M4 cấp | `app/src/db.py`, `models.py` |
| M3-04 | Kiểm thử | `pytest` cho health/read/write (dùng DB test hoặc mock); test lỗi DB trả 5xx có kiểm soát | `app/tests/` |
| M3-05 | systemd unit | `notes-app.service`: `User=app`, `WorkingDirectory`, `EnvironmentFile=/etc/notes-app/app.env`, `ExecStart` (gunicorn/uvicorn), `Restart=on-failure`, `RestartSec=5`, log ra stdout/stderr → journald | `app/systemd/notes-app.service` |
| M3-06 | Bí mật ngoài mã nguồn | `app.env.example` trong repo; file thật quyền `0640 root:app` hoặc `0600 app:app`; chứng minh `ls -l`; không có mật khẩu trong code/git | `app/env/app.env.example`, ảnh quyền file |
| M3-07 | Gia cố unit (khuyến khích) | `NoNewPrivileges=true`, `PrivateTmp=true`, `ProtectSystem=strict`, `ProtectHome=true`, `ReadWritePaths` cần thiết; không dùng root | unit file |
| M3-08 | Demo restart | `kill -9 <pid>` → `systemctl status` active lại; `journalctl -u notes-app` thấy restart; chứng minh enabled | `docs/evidence/m3-app/` |
| M3-09 | Viết báo cáo phần app | Kiến trúc app, endpoint, xử lý bí mật, systemd, log | `docs/report/02-ung-dung-csdl.md` (phần M3) |

**Phối hợp / bàn giao:**

- Nhận từ M4 (sớm, cuối tuần 1): tên DB, role, DSN mẫu, schema bảng `notes`, cách chạy migration/seed.
- Bàn giao cho M2: cổng `8000`, endpoint `/healthz`, host header nếu cần.
- Bàn giao cho M5: tên service, đường dẫn release, lệnh restart, cách kiểm tra health để deploy/rollback.
- Trong lúc chờ M4: dùng SQLite/DB giả để hoàn thiện endpoint, sau đó đổi DSN; **không** đổi schema tùy tiện.

**Bằng chứng demo (M3 trình bày):**

1. `curl` qua Nginx: `GET` và `POST` thành công, dữ liệu nằm trong DB.
2. `systemctl status notes-app` → `active (running)`, `enabled`.
3. `kill -9` → chờ → `systemctl status` + `journalctl -u notes-app` thấy khởi động lại.
4. `ls -l /etc/notes-app/app.env` → quyền hạn chế.
5. `pytest -q` xanh.

**Q&A bắt buộc:**

- Vì sao app không chạy bằng root? `User=app` bảo vệ gì?
- `Restart=on-failure` khác `Restart=always` thế nào? `RestartSec` để làm gì?
- Bí mật lấy từ đâu, ai đọc được file env, vì sao không hard-code?
- Vì sao dùng connection pool / tham số hóa câu lệnh?
- Khi DB chết, app phản ứng thế nào? Endpoint trả gì?
- systemd bắt log từ đâu, xem bằng lệnh nào?

**Rủi ro & giảm thiểu:** phụ thuộc M4 → chốt schema sớm + dùng stub; app chết do thiếu env → kiểm tra `EnvironmentFile` và quyền file; cổng 8000 bị chiếm → kiểm tra `ss -ltnp`.

---

### 2.4 Thành viên 4 — CSDL & sao lưu/khôi phục (M4)

**Mục tiêu:** CSDL quan hệ chỉ nghe localhost, role quyền tối thiểu; backup tự động có retention, đẩy sang VM2; **restore được thật** — đây là 20% điểm và lỗi nặng nhất nếu không khôi phục được.

**Yêu cầu đề bài liên quan:** 2.3, 4.1 (CSDL), 5.1 (backup/restore), checklist mục 11.

| ID | Công việc | Chi tiết / tiêu chí hoàn thành | Đầu ra |
|---|---|---|---|
| M4-01 | Cài & cấu hình CSDL | PostgreSQL (khuyến nghị) hoặc MySQL; `listen_addresses='localhost'` / `bind-address=127.0.0.1`; không mở 5432/3306 ra ngoài; `ss -ltnp` chỉ thấy `127.0.0.1` | `database/postgres/conf.d/10-lab.conf`, ảnh `ss` |
| M4-02 | Role & schema | DB `notesdb`; role `notes_app` chỉ `CONNECT`, `USAGE`, `SELECT/INSERT/UPDATE/DELETE` trên schema/bảng cần thiết; **không** superuser/createdb; admin chỉ dùng cho vận hành | `database/postgres/init/01-roles.sql`, `02-schema.sql` |
| M4-03 | Dữ liệu mẫu & kiểm tra | Bảng `notes` + index; seed vài dòng; kiểm tra `pg_hba.conf` (scram/peer), quyền thực tế của role | `03-seed.sql`, output `\dp`, `\du` |
| M4-04 | Script backup | Dump DB (`pg_dump -Fc` / `mysqldump --single-transaction`) + nội dung web (`tar`), gắn timestamp `%Y%m%d-%H%M%S`, nén, `sha256sum`, manifest; retention 7 ngày; khóa chống chạy chồng; kiểm tra dung lượng đĩa; log rõ | `ops/backup/backup.sh` |
| M4-05 | Script restore | Kiểm tra checksum → dừng app (nếu cần) → `pg_restore --clean --if-exists` / giải nén web → kiểm tra số dòng/khóa → start app; có chế độ restore sang DB tạm để test | `ops/backup/restore.sh`, runbook |
| M4-06 | Lịch chạy | systemd timer (khuyến nghị) hoặc cron, chạy 02:00 hằng ngày, `Persistent=true`, `RandomizedDelaySec`; `systemctl list-timers` chứng minh | `ops/systemd/notes-backup.service/.timer` |
| M4-07 | rsync sang VM2 | SSH key riêng, `rsync -a --delete-delay` (hoặc giữ nhiều bản), kiểm tra checksum sau khi đẩy; VM2 có thư mục backup + retention riêng | `ops/backup/rsync-offsite.sh`, log |
| M4-08 | Diễn tập restore | Xóa bảng/dữ liệu đang chạy → restore từ bản mới nhất → chứng minh dữ liệu còn nguyên (số dòng, nội dung); lặp lại trước demo | `docs/runbooks/02-sao-luu-khoi-phuc.md`, evidence |
| M4-09 | Báo cáo phần CSDL/backup | Sao lưu cái gì, cách nào, lịch, retention, quy trình restore, bằng chứng | `docs/report/02-ung-dung-csdl.md` (phần M4) |
| M4-10 | Giao diện cho M5 | Chốt cách gọi: `ops/backup/backup.sh --db --web`, `restore.sh --file ...`; exit code; biến cấu hình trong `ops/conf/backup.conf` | `docs/contracts.md` (phần backup) |

**Phối hợp / bàn giao:**

- Nhận từ M3: schema/bảng, dữ liệu mẫu, thời điểm app sẵn sàng để dump có ý nghĩa.
- Nhận từ M1: VM2, SSH/rsync, dung lượng `/srv/backup`, xác nhận kết nối.
- Bàn giao cho M5: script + interface + config; M5 chỉ wrapper vào menu, không viết lại logic backup.
- Phối hợp M2: backup nội dung web lấy từ site root do M2 chốt.

**Bằng chứng demo (M4 trình bày):**

1. `ss -ltnp | grep 5432` → chỉ `127.0.0.1`.
2. `pg_dump`/`tar` tạo file có timestamp; `sha256sum` khớp manifest; retention xóa bản cũ (cho xem trước/sau).
3. `systemctl list-timers` thấy lịch 02:00.
4. rsync sang VM2 thành công; `ls` trên VM2 thấy file.
5. **Hủy dữ liệu → restore → `SELECT count(*)` và nội dung khớp trước khi hủy.**

**Q&A bắt buộc:**

- Vì sao CSDL chỉ nghe localhost? Nếu bind `0.0.0.0` thì rủi ro gì?
- Role `notes_app` có quyền gì, vì sao không dùng `postgres` cho app?
- `pg_dump -Fc` khác dump SQL thường thế nào? `--single-transaction` để làm gì?
- Retention hoạt động ra sao, làm sao không xóa nhầm bản mới?
- Nếu 2 giờ sáng đĩa đầy thì script phát hiện thế nào? Nếu backup đang chạy mà cron chạy tiếp thì sao?
- Quy trình restore từng bước? Làm sao chứng minh toàn vẹn?
- Backup trên VM2 có bị mất nếu VM1 hỏng? Làm sao restore từ VM2?

**Rủi ro & giảm thiểu:** backup "trông chạy" nhưng restore lỗi → diễn tập restore **hằng tuần**, không để sát demo; quên retention → test bằng file cũ giả; rsync lỗi do khóa SSH → dùng key riêng, kiểm tra `ssh -i` trước.

---

### 2.5 Thành viên 5 — Bộ công cụ tự động hóa & cảnh báo (M5)

**Mục tiêu:** một menu CLI điều khiển toàn bộ vòng đời; deploy an toàn có rollback; health-check + cảnh báo thật; xoay log; mọi script shellcheck sạch; **quản trị repo gọn, có quy trình**.

**Yêu cầu đề bài liên quan:** 2.4, 5.1, 5.2, checklist mục 11.

| ID | Công việc | Chi tiết / tiêu chí hoàn thành | Đầu ra |
|---|---|---|---|
| M5-01 | Khung toolkit & thư viện chung | `set -euo pipefail`, `trap` trên `ERR`/`EXIT`, hàm `log`, `die`, `require_root`, `require_cmd`, `confirm`, `with_lock`; log có timestamp; không nuốt lỗi | `ops/lib/common.sh` |
| M5-02 | Menu CLI | Điểm vào duy nhất, hiển thị lựa chọn deploy/backup/restore/healthcheck/rotate-log/exit; xử lý nhập sai (không crash, không treo); có chế độ non-interactive cho test | `ops/bin/menu.sh` |
| M5-03 | Deploy + rollback | Stage app/web đúng chỗ, `chown/chmod`, `nginx -t`, `systemctl daemon-reload`, restart/reload, health check; nếu lỗi → rollback bản trước; `getopts`, `--help`, `--dry-run` | `ops/bin/deploy.sh` |
| M5-04 | Health-check | Kiểm tra CPU (load/ngưỡng), RAM, disk, cổng listening (`ss`), service (`systemctl is-active`) cho nginx/app/DB; ngưỡng đọc từ config; log + exit code; chống spam cảnh báo | `ops/bin/healthcheck.sh`, `ops/conf/thresholds.conf.example` |
| M5-05 | Cảnh báo | `msmtp` hoặc `mail`, cấu hình tài khoản nhận; test gửi thật; nếu không có mạng thì fallback ghi log/ file; demo lỗi kích hoạt cảnh báo | `ops/bin/notify.sh`, ảnh email/log |
| M5-06 | Xoay vòng log | Chọn log, rotate, nén `.gz`, giữ N thế hệ, xóa cũ hơn; không làm hỏng file đang mở; `--help` | `ops/bin/rotate-logs.sh` |
| M5-07 | Wrapper backup/restore | Gọi script M4 từ menu, truyền tham số, kiểm tra exit code, log; không nhân bản logic | `ops/bin/menu.sh` (dispatch) |
| M5-08 | Timer health-check | systemd timer chạy định kỳ (5–15 phút), `Persistent=true`; `systemctl list-timers` chứng minh | `ops/systemd/notes-health.*` |
| M5-09 | Chất lượng & CI | `.shellcheckrc`, chạy `shellcheck` toàn bộ; CI GitHub Actions; `Makefile` target `lint`, `test`, `smoke`, `package`; pytest cho app nếu phối hợp M3 | `.github/workflows/ci.yml`, `Makefile` |
| M5-10 | Demo & đóng gói | Kịch bản demo 12–15 phút, phân vai; `package-submission.sh` tạo `MSSV1_...tar.gz` kèm MANIFEST; kiểm tra gói trên máy sạch | `docs/runbooks/03-demo.md`, `tools/package-submission.sh` |
| M5-11 | Quản trị repo | Khởi tạo scaffold; `.gitignore`, `.editorconfig`, `.shellcheckrc`; bật branch protection cho `main`; tạo issue/label/milestone; PR template; `.github/CODEOWNERS`; quản lý merge, tag `v0.1`…`v1.0`, `VERSION`, `CHANGELOG`; viết/cập nhật `README.md`; kiểm tra repo không có secret/file rác | `.github/`, `README.md`, `VERSION`, `CHANGELOG.md`, tag/release |

**Phối hợp / bàn giao:**

- Nhận hợp đồng từ M1–M4: tên service, cổng, path, DB, interface backup, lệnh reload/restart.
- Cung cấp cho M1–M4: cách gọi script, format log, config mẫu; nhắc `shellcheck` trước khi merge.
- Phối hợp M4: M5 **không** sửa logic dump/restore, chỉ gọi và xử lý lỗi.
- Phối hợp M3: dùng `pytest` + health endpoint để deploy xác nhận.
- Là **repo maintainer**: nhận nội dung từ M1–M4, cập nhật README, quản lý branch/issue/PR/tag, bật branch protection, giữ `main` xanh.
- Là release manager: freeze, chạy demo nội bộ, đóng gói, kiểm tra manifest.

**Bằng chứng demo (M5 trình bày):**

1. Menu chạy, chọn từng mục; nhập sai vẫn không crash.
2. Deploy với config cố tình lỗi (`nginx -t` fail) → tự rollback, dịch vụ vẫn chạy.
3. Health-check khi dừng một service → cảnh báo (email/log) + exit code khác 0.
4. Xoay log: trước/sau, file `.gz`, giữ N, xóa cũ.
5. `shellcheck ops/**/*.sh` sạch; CI xanh.
6. `systemctl list-timers` cho health-check.

**Q&A bắt buộc:**

- `set -euo pipefail` thay đổi gì? `trap ERR/EXIT` bắt được gì? Cho ví dụ lỗi đã bắt được.
- Deploy rollback hoạt động thế nào, bản trước lưu ở đâu, làm sao biết reload lỗi?
- Health-check đo CPU/RAM/disk bằng lệnh nào? Ngưỡng cấu hình ở đâu?
- Làm sao tránh gửi cảnh báo trùng lặp? Nếu mail server chết thì sao?
- `getopts` xử lý tham số ra sao? `--help` in gì?
- Menu xử lý nhập sai thế nào? Vì sao không dùng `eval`?
- Xoay log khác `logrotate` của hệ thống ở đâu? Có thể dùng logrotate thay thế không?
- Repo được quản lý thế nào: branch protection, review, CI, tag/release?
- Làm sao đảm bảo không có secret hoặc file rác trong repo trước khi nộp?

**Rủi ro & giảm thiểu:** làm muộn → dựng khung + stub ngay tuần 1; script không shellcheck → CI chặn từ đầu; alert không gửi được → test msmtp sớm, có fallback file log; deploy phá hệ thống → luôn `--dry-run` + snapshot trước demo.

---

## 3. Việc chung của cả 5 người

| Việc | Cách chia | Deadline tương đối |
|---|---|---|
| Báo cáo kỹ thuật PDF | Mỗi người viết section của mình trong `docs/report/`; M1 gom + format + xuất PDF | Bản nháp cuối tuần 3, chốt cuối tuần 4 |
| README.md | M5 khung + cập nhật; M1–M4 gửi nội dung phần mình | Cuối tuần 2 |
| Bằng chứng | Mỗi người tự chụp theo `docs/evidence/README.md`; M2 nhắc | Liên tục, chốt trước demo |
| Demo 12–15 phút | M5 viết kịch bản; mỗi người trình bày phần mình; M1 bấm giờ | Tập lần 1 cuối tuần 3, tổng duyệt tuần 4 |
| Q&A | Mỗi người trả lời phần mình + ít nhất 2 câu cross-component | Luyện tập tuần 4 |
| Snapshot & rollback | M1 chụp snapshot `pre-demo`; M5 kiểm tra | Trước demo 24h |
| Đóng gói | M5 chạy script; M1 kiểm tra manifest; ALL xác nhận file của mình có trong gói | Trước hạn nộp ≥ 48h |

### Kịch bản demo gợi ý & người phụ trách

| Thời lượng | Nội dung | Người trình bày |
|---|---|---|
| 1–2' | Hệ thống đang chạy, firewall, service, sơ đồ 2 VM | M1 |
| 2–3' | HTTPS → Nginx → app → DB (GET/POST), 2 vhost | M2 + M3 |
| 1–2' | `systemctl status`, kill app → tự restart, journald | M3 |
| 2' | fail2ban ban SSH, auditd bắt truy cập file nhạy cảm, Lynis | M1 |
| 2–3' | Backup → xóa dữ liệu → restore → chứng minh toàn vẹn | M4 |
| 1–2' | Health-check phát hiện lỗi → cảnh báo; deploy lỗi → rollback; shellcheck | M5 |

---

## 4. RACI cho các sản phẩm chính

`R` = làm, `A` = chịu trách nhiệm cuối, `C` = cần tư vấn, `I` = được thông báo.

| Sản phẩm | M1 | M2 | M3 | M4 | M5 |
|---|---|---|---|---|---|
| VM, mạng, tài khoản, snapshot | **A/R** | I | I | C | I |
| Firewall, SSH, fail2ban SSH, auditd, Lynis | **A/R** | C | I | C | I |
| Nginx/Apache, 2 vhost, TLS | C | **A/R** | C | I | C |
| Ứng dụng + systemd | C | C | **A/R** | C | C |
| CSDL, role, schema | I | I | C | **A/R** | I |
| Backup/restore/retention/rsync | C | I | C | **A/R** | R (wrapper) |
| Menu, deploy, health-check, alert, log rotate | C | C | C | C | **A/R** |
| Báo cáo PDF | **A** | R | R | R | R |
| Demo & đóng gói | C | C | C | C | **A/R** |
| Quản lý repo, CI, branch, issue, tag/release | C | I | I | I | **A/R** |
| README, docs/00, docs/03, docs/06 | C | C | C | C | **A/R** |
| Tài liệu kiến trúc, contracts, checklist | **A/R** | C | C | C | C |

---

## 5. Mapping tiêu chí điểm → người chịu trách nhiệm

| Tiêu chí | Trọng số | Owner chính | Người phối hợp | Bằng chứng bắt buộc |
|---|---:|---|---|---|
| Hệ thống chạy được | 30% | M1 (tích hợp) | M2, M3, M4 | Demo E2E, `systemctl`, `ss`, curl 2 vhost |
| Bảo mật | 20% | M1 | M2 | UFW, SSH, fail2ban ban, auditd, Lynis |
| Sao lưu & khôi phục | 20% | M4 | M5, M3 | Backup file + checksum + timer + restore thật |
| Tự động hóa | 15% | M5 | M4, M1 | Menu, deploy rollback, health alert, shellcheck |
| Báo cáo & vấn đáp | 15% | M1 (điều phối) | ALL | PDF + mỗi người trả lời phần mình |

> Điểm nhóm cao nhưng cá nhân không giải thích được phần mình vẫn bị trừ. Mỗi người **phải** chạy lại được demo phần mình trên máy khác nếu được yêu cầu.

---

## 6. Cân bằng tải & điều chỉnh

| Thành viên | Tải ước lượng | Điểm nặng | Hỗ trợ khi quá tải |
|---|---|---|---|
| M1 | Cao | Dựng VM/mạng sớm, Lynis, tích hợp | M2 hỗ trợ firewall/TLS; M5 hỗ trợ script bootstrap |
| M2 | Trung bình–cao | TLS + proxy + fail2ban web | M1 hỗ trợ cert/firewall; M3 cung cấp endpoint sớm |
| M3 | Trung bình | App + systemd + tích hợp DB | M4 cung cấp schema sớm; M5 hỗ trợ test/CI |
| M4 | Cao | Restore phải chạy thật + rsync VM2 | M5 hỗ trợ wrapper/log; M1 hỗ trợ SSH VM2 |
| M5 | Cao | Toolkit nhiều script + quản trị repo + demo + package | M4 cung cấp backup script; M1/M2/M3 cung cấp contract sớm; M1 hỗ trợ điều phối merge |

**Quy tắc điều chỉnh:** nếu một mảng trễ > 2 ngày, M1 chủ trì cắt scope kỹ thuật (ví dụ bỏ rate limit nâng cao, bỏ bastion, bỏ web fail2ban) và M5 cập nhật lại kế hoạch/tag trên repo **trước** khi trễ lan sang backup/restore và demo. Không hy sinh: restore chạy được, shellcheck sạch, E2E, fail2ban ban, auditd, TLS.

---

## 7. Checklist cá nhân trước demo

- [ ] Phần mình chạy được trên VM hiện tại, không cần sửa tay.
- [ ] Có ít nhất 3 bằng chứng (ảnh/text) đúng quy ước, đã che bí mật.
- [ ] Trả lời được toàn bộ mục "Q&A bắt buộc" của mình.
- [ ] Biết phần mình nằm ở đâu trong luồng E2E và phụ thuộc ai.
- [ ] Đã thử demo phần mình ít nhất 2 lần, có phương án dự phòng (snapshot/rollback).
- [ ] Đã review ít nhất 1 PR của người khác.
- [ ] Đã kiểm tra file của mình có trong gói nộp (`MANIFEST`).
