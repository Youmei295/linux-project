# 03 — Cấu trúc repo sau khi đồ án hoàn thiện

> Đây là cấu trúc **bản nộp cuối** (`v1.0-demo`): không còn file nháp, không còn placeholder, mọi cấu hình/script/bằng chứng đều là bản thật.
> Cấu trúc này kế thừa `docs/00-cau-truc-repo.md` nhưng đã được "dọn" theo tiêu chí chấm điểm và theo cách nộp bài.

---

## 1. Nguyên tắc của bản cuối

1. **Chạy được từ repo** — clone → làm theo README/runbook → có hệ thống.
2. **Cấu hình thật, không ảnh chụp** — file trong `web/`, `security/`, `database/`, `app/` là bản đã dùng trên VM.
3. **Bằng chứng có chủ đích** — xếp theo tiêu chí chấm, có index và chú thích.
4. **Không có bí mật/artifact lớn** — không `.env` thật, private key, VM image, backup, log.
5. **Một nguồn sự thật** — không còn `old/`, `backup/`, `test1/`, `final_final/`.
6. **Tái lập được** — `make verify` và `make package` chạy được trên máy sạch có công cụ.

---

## 2. Cây thư mục hoàn thiện

```text
linux-project/
├── README.md                         # bắt buộc: hướng, sơ đồ VM, phân công, cách tái tạo
├── Makefile                          # lint / test / smoke / verify / package / report
├── VERSION                           # v1.0-demo
├── CHANGELOG.md                      # mốc thay đổi lớn từ v0.1 -> v1.0
├── .gitignore
├── .editorconfig
├── .shellcheckrc
├── .github/
│   └── workflows/
│       └── ci.yml                    # shellcheck + pytest, chặn merge nếu đỏ
│
├── docs/
│   ├── README.md                     # mục lục tài liệu, đọc gì trước
│   ├── 00-cau-truc-repo.md           # lịch sử đề xuất ban đầu
│   ├── 01-phan-cong-thanh-vien.md    # phân công & Q&A từng người
│   ├── 02-giai-doan-phu-thuoc.md     # lịch block & phụ thuộc
│   ├── 03-cau-truc-repo-hoan-thien.md# tài liệu này
│   ├── architecture.md               # sơ đồ 2 VM, IP, luồng request cuối
│   ├── contracts.md                  # port/service/schema/path đã chốt
│   ├── checklist.md                  # mapping từng ô checklist đề bài -> file/bằng chứng
│   ├── deploy-manifest.md            # nguồn trong repo -> đích trên VM
│   ├── decisions/                    # ADR ngắn, mỗi quyết định 1 file
│   │   ├── ADR-0001-chon-distro.md
│   │   ├── ADR-0002-chon-web-server.md
│   │   ├── ADR-0003-chon-csdl.md
│   │   ├── ADR-0004-tls-tu-ky.md
│   │   └── ADR-0005-backup-retention.md
│   ├── runbooks/
│   │   ├── 00-cai-dat-tu-dau.md      # VM trắng -> hệ thống chạy
│   │   ├── 01-trien-khai.md          # deploy / rollback
│   │   ├── 02-sao-luu-khoi-phuc.md   # backup / restore / kiểm tra toàn vẹn
│   │   ├── 03-demo.md                # kịch bản 12–15 phút
│   │   └── 04-xu-ly-su-co.md         # lỗi thường gặp & cách gỡ
│   ├── report/
│   │   ├── 00-tong-quan.md
│   │   ├── 01-ha-tang-web-bao-mat.md
│   │   ├── 02-ung-dung-csdl.md
│   │   ├── 03-van-hanh-tu-dong-hoa.md
│   │   ├── 04-danh-gia-bao-mat.md
│   │   ├── 05-ket-luan.md
│   │   ├── DoAn_ThucHanh_Linux_NhomX.pdf   # bản PDF nộp
│   │   └── assets/                   # ảnh/sơ đồ dùng trong báo cáo
│   ├── evidence/
│   │   ├── README.md                 # index: tiêu chí -> file -> mô tả
│   │   ├── 01-system/                # E2E, systemctl, ss, curl 2 vhost
│   │   ├── 02-security/              # UFW, SSH, fail2ban, auditd, Lynis
│   │   ├── 03-backup-restore/        # backup, checksum, timer, rsync, restore
│   │   ├── 04-automation/            # menu, deploy rollback, alert, log rotate, shellcheck
│   │   └── 05-report-qa/             # demo, Q&A, ảnh minh họa báo cáo
│   └── qa/
│       └── cau-hoi-van-dap.md        # câu hỏi tiêu biểu + câu trả lời ngắn
│
├── infra/
│   ├── vm/
│   │   ├── Vagrantfile               # dựng 2 VM (tùy chọn nhưng nên có)
│   │   ├── netplan/01-lab.yaml       # IP tĩnh
│   │   └── hosts                       # /etc/hosts mẫu
│   ├── bootstrap/
│   │   ├── 00-base.sh                # hostname, timezone, package nền
│   │   ├── 01-users-sudo.sh          # user non-root + sudo
│   │   └── 02-disk-mount.sh          # mount /srv/data, /srv/backup qua fstab
│   └── inventory/
│       └── hosts.ini                 # IP, vai trò 2 VM (không chứa mật khẩu)
│
├── security/
│   ├── ssh/
│   │   └── sshd_config.d/99-hardening.conf
│   ├── firewall/
│   │   └── ufw/
│   │       ├── before.rules
│   │       ├── user.rules
│   │       └── apply.sh
│   ├── fail2ban/
│   │   └── jail.d/
│   │       ├── sshd.local
│   │       └── nginx.local
│   ├── auditd/
│   │   └── rules.d/10-identity.rules
│   └── lynis/
│       ├── baseline.txt
│       ├── after.txt
│       └── remediation.md            # 3 mục đã khắc phục + lệnh kiểm tra
│
├── web/
│   ├── nginx/
│   │   ├── nginx.conf
│   │   ├── sites-available/
│   │   │   ├── app.conf
│   │   │   └── status.conf
│   │   └── snippets/
│   │       ├── proxy-headers.conf
│   │       ├── tls.conf
│   │       └── security-headers.conf
│   ├── tls/
│   │   ├── openssl.cnf
│   │   └── generate-selfsigned.sh    # chỉ script; KHÔNG có private key
│   └── static/
│       └── status/index.html
│
├── app/
│   ├── src/notes_app/
│   │   ├── __init__.py
│   │   ├── main.py
│   │   ├── db.py
│   │   ├── models.py
│   │   ├── routes.py
│   │   └── settings.py
│   ├── tests/
│   │   ├── conftest.py
│   │   ├── test_health.py
│   │   └── test_notes.py
│   ├── requirements.txt
│   ├── pyproject.toml
│   ├── env/
│   │   └── app.env.example           # chỉ mẫu, không có mật khẩu thật
│   └── systemd/
│       └── notes-app.service
│
├── database/
│   ├── postgres/
│   │   ├── init/
│   │   │   ├── 01-roles.sql
│   │   │   ├── 02-schema.sql
│   │   │   └── 03-seed.sql
│   │   ├── pg_hba.conf
│   │   └── conf.d/10-lab.conf
│   └── migrations/                   # migration đã áp dụng, có thứ tự
│
├── ops/
│   ├── lib/
│   │   └── common.sh                 # set -euo pipefail, trap, log, lock
│   ├── bin/
│   │   ├── menu.sh
│   │   ├── deploy.sh
│   │   ├── healthcheck.sh
│   │   ├── rotate-logs.sh
│   │   └── notify.sh
│   ├── backup/
│   │   ├── backup.sh
│   │   ├── restore.sh
│   │   └── rsync-offsite.sh
│   ├── conf/
│   │   ├── services.conf             # tên service/port thật
│   │   ├── thresholds.conf           # ngưỡng health-check thật
│   │   └── backup.conf               # đường dẫn, retention, remote thật
│   ├── systemd/
│   │   ├── notes-backup.service
│   │   ├── notes-backup.timer
│   │   ├── notes-health.service
│   │   └── notes-health.timer
│   └── cron/
│       └── README.md                 # phương án cron thay thế timer (nếu dùng)
│
├── tests/
│   ├── smoke.sh                      # curl 2 vhost + HTTPS + DB + service
│   ├── integration.sh                # E2E + POST/GET + restart
│   ├── restore-drill.sh              # xóa dữ liệu -> restore -> so khớp
│   └── fixtures/
│       └── sample-note.json
│
├── tools/
│   ├── package-submission.sh         # tạo MSSV1_...tar.gz + MANIFEST
│   ├── build-report.sh               # Markdown -> PDF
│   └── verify-submission.sh          # kiểm tra gói nộp & checklist
│
└── dist/                             # sinh ra khi package, KHÔNG commit
    ├── MSSV1_MSSV2_MSSV3_MSSV4_MSSV5.tar.gz
    └── SHA256SUMS
```

---

## 3. Thay đổi so với bản scaffold ban đầu

| Hạng mục | Ban đầu | Khi hoàn thiện |
|---|---|---|
| Tài liệu dự án | `docs/00`, `01`, `02` | Thêm `03`, `README.md` mục lục, `checklist.md`, `qa/` |
| Báo cáo | Chỉ có khung Markdown | Đủ 6 section + `assets/` + **PDF nộp** |
| Bằng chứng | Chia theo thành viên | Chia theo **tiêu chí chấm** + index + chú thích |
| App | Skeleton, SQLite | Code thật nối PostgreSQL, test, systemd unit |
| CSDL | Init draft | Role/schema/seed/migration đã chạy thật |
| Web | Placeholder | 2 vhost thật, TLS, proxy header, security header |
| Security | Kế hoạch | File cấu hình thật + Lynis before/after + evidence |
| Ops | Script skeleton | Đủ menu, deploy rollback, backup/restore, health, notify, rotate |
| Test | Smoke skeleton | `smoke.sh`, `integration.sh`, `restore-drill.sh` chạy được |
| Đóng gói | Chưa có | `package-submission.sh` + `verify-submission.sh` + `dist/` |
| Release | Chưa có | Tag `v1.0-demo`, `VERSION`, `CHANGELOG.md` |

---

## 4. Trạng thái "đã hoàn thiện" của từng phần

| Thư mục | Điều kiện được coi là xong |
|---|---|
| `README.md` | Có đủ: hướng đồ án, sơ đồ VM, bảng phân công, cách tái tạo, lệnh demo nhanh |
| `docs/report/` | Đủ 6 section; PDF 6–12 trang; ảnh có chú thích; số liệu khớp evidence |
| `docs/evidence/` | Mỗi tiêu chí có ít nhất 1 bằng chứng; `README.md` index đầy đủ |
| `docs/checklist.md` | Mỗi ô trong checklist đề bài trỏ đúng file/bằng chứng, không còn ô trống |
| `infra/` | Dựng lại 2 VM từ hướng dẫn; mount `/srv` tồn tại sau reboot |
| `security/` | UFW deny incoming; SSH key + no root; fail2ban ban được; auditd có log; Lynis có before/after |
| `web/` | `nginx -t` sạch; 2 vhost; HTTPS; 301; header đúng |
| `app/` | `pytest` xanh; systemd active/enabled; kill → restart; env `0640` |
| `database/` | Chỉ nghe localhost; role tối thiểu; schema/seed chạy lại được |
| `ops/` | Menu chạy; deploy rollback; backup/restore; health alert; rotate log; shellcheck sạch |
| `tests/` | `smoke.sh`, `integration.sh`, `restore-drill.sh` chạy trên VM lab |
| `tools/` | `make package` tạo đúng tên; `make verify` kiểm tra gói |
| `dist/` | Có `tar.gz` + `SHA256SUMS`; không commit vào git |

---

## 5. Những thứ **không được** có trong repo hoàn thiện

- `.env`, `app.env`, bất kỳ file chứa mật khẩu/token thật.
- `*.key`, `*.pem`, private key TLS; không commit cert private.
- File backup: `*.tar.gz`, `*.dump`, `*.sql.gz`, `*.bak`.
- VM image/snapshot: `*.ova`, `*.vmdk`, `*.vdi`, thư mục `snapshots/`.
- Log: `*.log`, `journal-*.txt` (trừ output evidence có chủ đích).
- Cache/môi trường: `.venv/`, `__pycache__/`, `.pytest_cache/`, `node_modules/`.
- Thư mục nháp: `old/`, `backup/`, `test1/`, `final/`, `tmp/`.
- File editor/OS: `.vscode/`, `.idea/`, `.DS_Store`.
- Gói nộp trong git: `dist/*.tar.gz` (chỉ giữ `SHA256SUMS` nếu muốn).
- Ảnh chụp thô chưa chú thích, ảnh chứa mật khẩu/token.

> Nếu secret đã từng bị commit: xóa khỏi lịch sử, đổi secret, thông báo nhóm. Không chỉ xóa file ở commit mới.

---

## 6. Mapping tiêu chí chấm → thư mục

| Tiêu chí | Code / config | Bằng chứng | Báo cáo |
|---|---|---|---|
| Hệ thống chạy được (30%) | `web/`, `app/`, `database/`, `ops/systemd/` | `docs/evidence/01-system/` | `00`, `01`, `02` |
| Bảo mật (20%) | `security/`, `web/nginx/snippets/security-headers.conf` | `docs/evidence/02-security/` | `01`, `04` |
| Sao lưu & khôi phục (20%) | `ops/backup/`, `ops/systemd/notes-backup.*`, `database/` | `docs/evidence/03-backup-restore/` | `02` |
| Tự động hóa (15%) | `ops/bin/`, `ops/lib/`, `tests/` | `docs/evidence/04-automation/` | `03` |
| Báo cáo & vấn đáp (15%) | `docs/report/`, `docs/qa/` | `docs/evidence/05-report-qa/` | tất cả |

---

## 7. Checklist "repo sẵn sàng nộp"

- [ ] `main` sạch, không có commit chứa secret; `git status` trống.
- [ ] Tag `v1.0-demo` trỏ đúng commit cuối.
- [ ] `make lint` xanh; `shellcheck` sạch toàn bộ script.
- [ ] `pytest` xanh.
- [ ] `make smoke` / `tests/smoke.sh` chạy trên VM lab.
- [ ] `tests/restore-drill.sh` chạy được và chứng minh dữ liệu khớp.
- [ ] `docs/report/DoAn_...pdf` tồn tại, đúng 6–12 trang.
- [ ] `docs/checklist.md` không còn ô chưa có bằng chứng.
- [ ] `README.md` đủ 4 mục bắt buộc; người ngoài đọc có thể dựng lại.
- [ ] `make package` tạo `dist/MSSV1_...tar.gz` + `SHA256SUMS`.
- [ ] Giải nén gói ở thư mục mới, chạy `tools/verify-submission.sh` thành công.
- [ ] Không có file > 5 MB không cần thiết; không có binary/VM image.
- [ ] Mỗi thành viên kiểm tra file của mình có trong `MANIFEST`.

---

## 8. Lệnh kiểm tra cuối (gợi ý đưa vào `Makefile`)

```bash
make lint        # shellcheck + markdownlint (nếu có)
make test        # pytest app
make smoke       # curl 2 vhost, HTTPS, DB, systemctl
make restore     # chạy restore-drill (cần VM lab)
make verify      # kiểm tra cấu trúc repo + secret + file bắt buộc
make report      # build PDF từ docs/report
make package     # tạo dist/*.tar.gz + SHA256SUMS
```

---

## 9. Gợi ý trạng thái Git cuối

```text
main (protected)
 └── v1.0-demo        # commit cuối, đã qua demo
      ├── tag v0.1-foundation
      ├── tag v0.2-e2e
      ├── tag v0.3-security-backup
      └── tag v1.0-demo
```

- Không giữ nhánh feature sau khi merge.
- Không dùng `main` để thử nghiệm; mọi thử nghiệm làm trên nhánh hoặc snapshot VM.
- Gói nộp `dist/*.tar.gz` để ngoài git; đính kèm khi nộp và giữ một bản ngoài repo (USB/cloud).
