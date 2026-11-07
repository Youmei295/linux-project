# 00 — Kiểm tra hiện trạng & cấu trúc repo đề xuất

> Tài liệu này chốt cách tổ chức repo để 5 thành viên làm song song mà ít giẫm chân nhau.
> Nội dung yêu cầu được đối chiếu từ `docs/Do_An_Thuc_Hanh_Linux-1.pdf` (11 trang).

---

## 1. Hiện trạng repo

| Hạng mục | Hiện tại | Nhận xét |
|---|---|---|
| Git | Repo mới, nhánh `main` chưa có commit | Cần commit nền (scaffold) trước khi chia việc |
| Remote | `origin git@github.com:Youmei295/linux-project.git` | Đã có nơi để push |
| Nội dung | Chỉ có `docs/Do_An_Thuc_Hanh_Linux-1.pdf` | Chưa có mã nguồn, cấu hình, README, CI |
| `.gitignore` | Chưa có | Nguy cơ commit nhầm `.env`, khóa private, file backup |
| CI | Chưa có | Chưa tự động chặn script lỗi shellcheck |

**Kết luận:** repo đang ở trạng thái "khung rỗng". Việc đầu tiên là **M5** tạo scaffold + `README.md` gốc + `.gitignore` + CI shellcheck, sau đó mới chia nhánh tính năng.

---

## 2. Yêu cầu rút ra từ đề bài (tóm tắt có định hướng repo)

Hệ thống là **một** đồ án hợp nhất, gồm 3 thành phần bắt buộc:

1. **Hạ tầng, Web & Bảo mật** — ≥ 2 VM, Nginx/Apache reverse proxy, ≥ 2 virtual host, TLS tự ký, UFW/firewalld, SSH hardening, fail2ban, auditd, Lynis.
2. **Ứng dụng & CSDL** — Flask/FastAPI/Node, PostgreSQL/MySQL chỉ nghe localhost, role quyền tối thiểu, systemd + `Restart=on-failure` + `EnvironmentFile`.
3. **Vận hành & Tự động hóa** — menu CLI Bash, deploy có rollback, backup/restore + retention + rsync sang VM 2, health-check + cảnh báo, xoay vòng log, shellcheck sạch.

Ngoài ra: báo cáo PDF 6–12 trang, README.md, demo trực tiếp 12–15 phút, vấn đáp cá nhân, nộp gói `MSSV1_MSSV2_...tar.gz`.

**Hệ quả cho repo:** phải lưu **file cấu hình thật** (không phải ảnh), **script Bash thật**, **bằng chứng** (ảnh/text có chú thích), và **hướng dẫn tái tạo**. Vì vậy cấu trúc dưới đây tách rõ: source cấu hình / script / tài liệu / bằng chứng.

---

## 3. Nguyên tắc thiết kế repo

1. **Một repo, một hệ thống** — không tách repo theo thành viên; tránh lệch phiên bản cấu hình.
2. **Sở hữu theo thư mục** — mỗi thư mục có một owner chính; người khác sửa phải qua PR.
3. **Config là source of truth** — file trong repo là bản gốc để triển khai, không sửa tay trên VM rồi quên commit.
4. **Tái tạo được** — README + runbook đủ để dựng lại từ VM trắng.
5. **Bằng chứng đi kèm** — mỗi mục trong checklist có output lệnh/ảnh trong `docs/evidence/`.
6. **Không commit bí mật / artifact lớn** — `.env` thật, private key, file backup, snapshot VM, log lớn.
7. **Hợp đồng giao diện trước, code sau** — chốt port, tên service, schema, đường dẫn ở `docs/contracts.md` trước khi làm song song.

---

## 4. Cây thư mục đề xuất

Ký hiệu owner: `[M1]`…`[M5]`, `[ALL]` = dùng chung.

```text
linux-project/
├── README.md                         [M5]  # quản lý repo: hướng, sơ đồ VM, phân công, cách tái tạo
├── Makefile                          [M5]  # lint / test / package / demo-check
├── .gitignore                        [M5]
├── .editorconfig                     [M5]
├── .shellcheckrc                     [M5]
├── .github/
│   └── workflows/
│       └── ci.yml                    [M5]  # shellcheck + pytest + compose/config syntax
│
├── docs/
│   ├── 00-cau-truc-repo.md           [M5]  # tài liệu này, quản lý repo
│   ├── 01-phan-cong-thanh-vien.md    [M1]  # việc của từng thành viên
│   ├── 02-giai-doan-phu-thuoc.md     [M1]  # giai đoạn, song song, phụ thuộc
│   ├── 03-cau-truc-repo-hoan-thien.md[M5]  # cấu trúc repo hoàn thiện
│   ├── 06-file-ownership.md          [M5]  # ownership file/thư mục
│   ├── architecture.md               [M1]  # sơ đồ VM, IP, luồng request
│   ├── contracts.md                  [M1]  # HỢP ĐỒNG giao diện giữa các thành viên
│   ├── decisions/                    [ALL] # ADR ngắn: chọn distro, CSDL, web server...
│   │   ├── ADR-0001-chon-distro.md
│   │   ├── ADR-0002-so-do-vm.md
│   │   └── ADR-0003-chon-csdl.md
│   ├── runbooks/
│   │   ├── 00-cai-dat-tu-dau.md      [M1]
│   │   ├── 01-trien-khai.md          [M5]
│   │   ├── 02-sao-luu-khoi-phuc.md   [M4]
│   │   ├── 03-demo.md                [M5]
│   │   └── 04-xu-ly-su-co.md         [M1]
│   ├── report/                       [ALL] # nguồn Markdown -> xuất PDF
│   │   ├── 00-tong-quan.md           [M1]
│   │   ├── 01-ha-tang-web-bao-mat.md [M1 + M2]
│   │   ├── 02-ung-dung-csdl.md       [M3 + M4]
│   │   ├── 03-van-hanh-tu-dong-hoa.md[M5]
│   │   ├── 04-danh-gia-bao-mat.md    [M1]
│   │   ├── 05-ket-luan.md            [M1]
│   │   └── assets/                   [ALL] # ảnh, sơ đồ dùng trong báo cáo
│   └── evidence/                     [ALL] # bằng chứng demo, đặt theo thành viên
│       ├── README.md                 [M5]  # quy ước chụp/đặt tên/chú thích
│       ├── m1-infra-security/
│       ├── m2-web-tls/
│       ├── m3-app/
│       ├── m4-db-backup/
│       └── m5-automation/
│
├── infra/                            [M1]
│   ├── vm/
│   │   ├── Vagrantfile               # tùy chọn: dựng 2 VM nhanh
│   │   ├── netplan/                  # cấu hình IP tĩnh (Ubuntu)
│   │   └── hosts                     # /etc/hosts mẫu
│   ├── bootstrap/
│   │   ├── 00-base.sh                # hostname, timezone, package nền
│   │   ├── 01-users-sudo.sh          # tài khoản non-root + sudo
│   │   └── 02-disk-mount.sh          # mount /srv/data, /srv/backup qua fstab
│   └── inventory/
│       └── hosts.example.ini         # IP, vai trò 2 VM (không chứa mật khẩu)
│
├── security/                         [M1 + M2]
│   ├── ssh/
│   │   └── sshd_config.d/99-hardening.conf      [M1]
│   ├── firewall/
│   │   ├── ufw/                      [M1] # rules + apply.sh (nếu chọn Ubuntu)
│   │   └── firewalld/                [M1] # rules + apply.sh (nếu chọn CentOS)
│   ├── fail2ban/
│   │   └── jail.d/
│   │       ├── sshd.local            [M1]
│   │       └── nginx.local           [M2]
│   ├── auditd/
│   │   └── rules.d/10-identity.rules [M1]
│   └── lynis/
│       ├── baseline.txt              [M1]
│       └── after.txt                 [M1]
│
├── web/                              [M2]
│   ├── nginx/
│   │   ├── nginx.conf
│   │   ├── sites-available/
│   │   │   ├── app.conf              # reverse proxy -> 127.0.0.1:8000
│   │   │   └── status.conf           # virtual host thứ 2
│   │   └── snippets/
│   │       ├── proxy-headers.conf
│   │       └── tls.conf
│   ├── tls/
│   │   ├── openssl.cnf
│   │   └── generate-selfsigned.sh    # KHÔNG commit private key
│   └── static/status/index.html
│
├── app/                              [M3]
│   ├── src/
│   │   ├── main.py                   # Flask/FastAPI
│   │   ├── db.py
│   │   ├── models.py
│   │   └── routes.py
│   ├── tests/
│   ├── requirements.txt              # hoặc pyproject.toml
│   ├── env/
│   │   └── app.env.example           # mẫu, KHÔNG chứa mật khẩu thật
│   └── systemd/
│       └── notes-app.service
│
├── database/                         [M4]
│   ├── postgres/
│   │   ├── init/
│   │   │   ├── 01-roles.sql
│   │   │   ├── 02-schema.sql
│   │   │   └── 03-seed.sql
│   │   ├── pg_hba.conf
│   │   └── conf.d/10-lab.conf
│   ├── mysql/                        # chỉ dùng nếu chọn MySQL
│   └── migrations/
│
├── ops/                              [M5 + M4]
│   ├── lib/common.sh                 [M5] # set -euo pipefail, trap, log, lock
│   ├── bin/
│   │   ├── menu.sh                   [M5] # điểm vào duy nhất
│   │   ├── deploy.sh                 [M5]
│   │   ├── healthcheck.sh            [M5]
│   │   ├── rotate-logs.sh            [M5]
│   │   └── notify.sh                 [M5]
│   ├── backup/                       [M4]
│   │   ├── backup.sh                 # dump DB + web, nén, checksum, retention
│   │   ├── restore.sh                # phục hồi DB + web, kiểm tra toàn vẹn
│   │   └── rsync-offsite.sh          # đẩy sang VM 2
│   ├── conf/
│   │   ├── services.conf.example     [M5]
│   │   ├── thresholds.conf.example   [M5]
│   │   └── backup.conf.example       [M4]
│   ├── systemd/
│   │   ├── notes-backup.service      [M4]
│   │   ├── notes-backup.timer        [M4]
│   │   ├── notes-health.service      [M5]
│   │   └── notes-health.timer        [M5]
│   └── cron/                         # phương án thay thế systemd timer
│
├── tests/                            [M5 + ALL]
│   ├── smoke.sh                      # curl 2 vhost, HTTPS, DB, service
│   └── integration.sh                # E2E + restore drill tự động
│
└── tools/
    ├── package-submission.sh         [M5] # tạo MSSV1_...tar.gz + MANIFEST
    └── build-report.sh               [M5] # Markdown -> PDF (pandoc/LaTeX)
```

### Vì sao không dùng `configs/` gom chung?

Đề yêu cầu nộp **file cấu hình thật**. Tách theo thành phần (`web/`, `security/`, `app/`, `database/`, `ops/`) giúp:

- mỗi người sở hữu một vùng rõ ràng, ít conflict;
- khi packaging có thể map thẳng `web/nginx/...` → `/etc/nginx/...`;
- báo cáo dẫn chiếu file dễ hơn.

Kèm theo `docs/contracts.md` ghi bảng **nguồn trong repo → đích trên VM** để tránh hiểu nhầm.

---

## 5. Phân quyền sở hữu thư mục

| Thư mục / file | Owner chính | Người được sửa | Ghi chú |
|---|---|---|---|
| `README.md`, `docs/README.md` | M5 | ALL (PR) | Repo maintainer; M1–M4 gửi nội dung |
| `docs/00`, `03`, `06`, `deploy-manifest.md` | M5 | ALL (PR) | Cấu trúc repo, ownership, manifest |
| `docs/01`, `02`, `04`, `05`, `architecture.md`, `contracts.md`, `checklist.md` | M1 | ALL (PR) | Hợp đồng đổi phải báo nhóm |
| `Makefile`, `.github/`, `.gitignore`, `.editorconfig`, `.shellcheckrc`, `VERSION`, `CHANGELOG.md` | M5 | M1 (review) | CI, branch, tag, release |
| `docs/report/01-ha-tang-web-bao-mat.md` | M1 + M2 | — | Mỗi người viết phần mình |
| `docs/report/02-ung-dung-csdl.md` | M3 + M4 | — | M3 viết app/systemd, M4 viết CSDL/backup |
| `docs/report/03-van-hanh-tu-dong-hoa.md` | M5 | — | Kèm output shellcheck |
| `docs/evidence/mN-*` | M N | — | Không sửa bằng chứng người khác |
| `infra/`, `security/ssh`, `security/firewall`, `security/auditd`, `security/lynis` | M1 | M2 (phần web) | |
| `security/fail2ban/jail.d/sshd.local` | M1 | — | |
| `security/fail2ban/jail.d/nginx.local` | M2 | — | |
| `web/` | M2 | — | |
| `app/` | M3 | — | |
| `database/`, `ops/backup/`, timer backup | M4 | — | |
| `ops/lib`, `ops/bin`, `ops/conf` (trừ backup), `ops/systemd` (trừ backup), `.github/`, `Makefile` | M5 | — | |
| `tests/`, `tools/` | M5 | ALL (PR) | |

**Quy tắc vàng:** không sửa file ngoài vùng của mình trên nhánh tính năng. Nếu buộc phải sửa, tạo PR nhỏ, ghi rõ lý do và tag owner review.

---

## 6. Quy ước đặt tên

### Nhánh

```text
main                                # luôn ở trạng thái chạy được / đã tích hợp
feat/m1-vm-network                  # tính năng mới
feat/m2-nginx-tls
feat/m3-app-systemd
feat/m4-postgres-backup
feat/m5-toolkit-healthcheck
fix/m2-http-redirect
docs/m1-report-overview
chore/m5-ci-shellcheck
```

- Tên nhánh: `<loại>/<mã-thành-viên>-<phạm-vi-ngắn>`.
- Nhánh sống ngắn (≤ 3 ngày), rebase `main` trước khi mở PR.
- Không push trực tiếp `main`; **M5 bật branch protection** (required review + CI) nếu GitHub cho phép.

### Commit (Conventional Commits, tiếng Việt hoặc Anh đều được, thống nhất một kiểu)

```text
feat(m2): them virtual host status va TLS tu ky
fix(m4): sua retention xoa nham ban backup moi nhat
docs(m3): mo ta unit systemd va EnvironmentFile
test(m5): them smoke test cho 2 vhost
chore(m1): them .gitignore va .editorconfig
```

### Tag / mốc

| Tag | Ý nghĩa |
|---|---|
| `v0.1-foundation` | 2 VM + dịch vụ nền + CI chạy |
| `v0.2-e2e` | HTTPS → Nginx → App → DB chạy đầu-cuối |
| `v0.3-security-backup` | Đủ bảo mật + backup/restore + alert |
| `v1.0-demo` | Bản chốt để demo/nộp |

### File

- Script: `kebab-case.sh`, shebang `#!/usr/bin/env bash`, quyền `0755`.
- Config: giữ đúng tên gốc của dịch vụ (`nginx.conf`, `sshd_config`, `pg_hba.conf`).
- Bằng chứng: `YYYY-MM-DD_HHMM_<mô-tả>.png` hoặc `.txt`.
- Không dấu, không khoảng trắng trong tên file.

---

## 7. Quy trình cộng tác

### 7.1 Vòng đời một task

1. Mở issue với label `component:*` + `member:mN`, mô tả đầu ra và tiêu chí hoàn thành.
2. Tạo nhánh từ `main` mới nhất.
3. Làm → commit nhỏ → push → mở PR (draft sớm để người khác biết).
4. PR phải có:
   - mô tả thay đổi + cách test;
   - ảnh/output bằng chứng nếu là cấu hình/dịch vụ;
   - checklist: shellcheck sạch, không có secret, docs cập nhật.
5. Ít nhất **1 reviewer** (không phải tác giả) approve; CI xanh.
6. Squash merge vào `main`, xóa nhánh.

### 7.2 Nhịp tích hợp

| Hoạt động | Tần suất | Người chủ trì |
|---|---|---|
| Standup async (chat): hôm qua / hôm nay / blocker | Hằng ngày | ALL |
| Tích hợp `main` + chạy smoke test | Hằng ngày hoặc cách ngày | Người đang merge |
| Sync 30 phút: chốt hợp đồng, gỡ blocker | 2 lần/tuần | M1 |
| Demo nội bộ toàn hệ thống | Cuối B4, B6, B7 (19/11, 24/11, 29/11) | M5 điều phối |
| Feature freeze | Trước demo 48h | ALL |

### 7.3 Definition of Done (áp dụng mọi task)

- [ ] Code/config chạy được trên VM theo runbook, không chỉ trên máy cá nhân.
- [ ] `shellcheck` sạch (script) hoặc `nginx -t` / `sshd -t` / `pg_ctl` syntax OK (config).
- [ ] Không có secret, private key, mật khẩu thật trong diff.
- [ ] Có test hoặc lệnh kiểm chứng ghi trong PR.
- [ ] Cập nhật docs/report/evidence tương ứng.
- [ ] Được review và CI xanh.

---

## 8. Bí mật, artifact lớn và bằng chứng

### 8.1 `.gitignore` tối thiểu

```gitignore
# Bí mật
.env
*.env
!*.env.example
*.key
*.pem
!docs/report/assets/*.png
secrets/

# Backup / dữ liệu sinh ra
backups/
*.tar.gz
*.dump
*.sql.gz
*.log
!docs/evidence/**/*.txt

# Python
__pycache__/
*.py[cod]
.venv/
.pytest_cache/

# IDE / OS
.vscode/
.idea/
.DS_Store

# Không commit VM image / snapshot
*.ova
*.vmdk
*.vdi
snapshots/
```

> Lưu ý: `*.env` chỉ khớp file kết thúc bằng `.env`, **không** khớp `app.env.example` (kết thúc bằng `.example`). Nếu nhóm dùng mẫu tên khác (ví dụ `production.env`), thêm ngoại lệ `!**/*.env.example` **sau** dòng `*.env` để git không bỏ qua file mẫu.

### 8.2 Quy ước bí mật

- File thật trên VM: `/etc/notes-app/app.env`, quyền `0640 root:app` (hoặc `0600 app:app`).
- Trong repo chỉ có `app.env.example` với giá trị giả:

  ```dotenv
  APP_ENV=production
  APP_PORT=8000
  DATABASE_URL=postgresql://notes_app:CHANGE_ME@127.0.0.1:5432/notesdb
  ```

- Không commit private key TLS; chỉ commit script sinh cert và `openssl.cnf`.
- Ảnh bằng chứng phải che/không chụp mật khẩu, token, private key.
- Nếu lỡ commit secret: xóa khỏi lịch sử (BFG/filter-repo), đổi secret, báo nhóm.

### 8.3 Bằng chứng

- Ưu tiên output text (`lệnh + kết quả`) vì dễ diff và nhẹ.
- Ảnh chụp phải có chú thích: làm gì, lệnh nào, kết quả mong đợi.
- Mỗi ảnh ≤ 2 MB; nén/crop trước khi commit.
- Cấu trúc gợi ý:

  ```text
  docs/evidence/m1-infra-security/
  ├── 2026-11-10_0900_ufw-status.txt
  ├── 2026-11-10_0915_fail2ban-ban.txt
  └── 2026-11-10_0930_auditd-ausearch.txt
  ```

---

## 9. Nội dung tối thiểu của `README.md` gốc

> **M5 chủ trì**; M1–M4 gửi nội dung phần mình. Theo đề, README phải nêu 4 thứ. Đề xuất khung:

```markdown
# Đồ án Linux — Hệ thống Notes (hoặc tên nhóm chọn)

## 1. Hướng đồ án
- Distro: Ubuntu 22.04 Server / CentOS Stream 9
- Web server: Nginx / Apache
- App: Flask/FastAPI + PostgreSQL/MySQL
- Mô hình: 2 VM (service + backup)

## 2. Sơ đồ VM & mạng
| VM | Hostname | IP | Vai trò |
...
(Sơ đồ ASCII hoặc link docs/architecture.md)

## 3. Bảng phân công
| Thành viên | MSSV | Vai trò | Phần việc | Thư mục |
...

## 4. Cách tái tạo hệ thống
1. Cài 2 VM theo docs/runbooks/00-cai-dat-tu-dau.md
2. Chạy bootstrap...
3. Deploy...
4. Kiểm tra...

## 5. Demo nhanh
(make demo-check)

## 6. Tài liệu
- Kiến trúc: docs/architecture.md
- Hợp đồng: docs/contracts.md
- Runbook backup/restore: ...
```

---

## 10. Checklist bootstrap repo (làm ngay trong 48 giờ đầu)

> **M5 chủ trì** toàn bộ mục này; M1 hỗ trợ phần hạ tầng/snapshot.

- [ ] Tạo `.gitignore`, `.editorconfig`, `.shellcheckrc`.
- [ ] Tạo `README.md` khung + điền thành viên/MSSV (M5).
- [ ] Tạo các thư mục rỗng bằng `.gitkeep` (hoặc tạo khi có file đầu tiên).
- [ ] Tạo `docs/contracts.md` với bảng port/service/schema/path.
- [ ] Tạo `docs/architecture.md` với sơ đồ 2 VM.
- [ ] Tạo issue cho từng thành viên theo `docs/01-phan-cong-thanh-vien.md`.
- [ ] Bật CI shellcheck + pytest ở mức cơ bản.
- [ ] Commit đầu tiên: `chore: khoi tao cau truc repo`.
- [ ] Snapshot VM nền sau khi M1 hoàn tất bootstrap.
- [ ] Chốt quy ước: ai review PR nào, giờ sync, kênh liên lạc.

---

## 11. Mapping yêu cầu → thư mục (dùng khi packaging)

| Yêu cầu đề bài | Nơi lưu trong repo | Đích trên VM (gợi ý) |
|---|---|---|
| Script Bash | `ops/`, `infra/bootstrap/`, `web/tls/`, `database/` | `/usr/local/bin/`, `/opt/...` |
| Nginx config | `web/nginx/` | `/etc/nginx/` |
| systemd unit app | `app/systemd/notes-app.service` | `/etc/systemd/system/` |
| systemd timer backup/health | `ops/systemd/` | `/etc/systemd/system/` |
| SSH hardening | `security/ssh/sshd_config.d/99-hardening.conf` | `/etc/ssh/sshd_config.d/` |
| UFW rules | `security/firewall/ufw/` | `/etc/ufw/` (hoặc script apply) |
| fail2ban | `security/fail2ban/jail.d/` | `/etc/fail2ban/jail.d/` |
| auditd | `security/auditd/rules.d/` | `/etc/audit/rules.d/` |
| PostgreSQL | `database/postgres/` | `/etc/postgresql/<ver>/main/` |
| App code | `app/` | `/opt/notes-app/current/` |
| Báo cáo | `docs/report/` + PDF | file nộp |
| README | `README.md` | file nộp |
