# 06 — File ownership

> Mục tiêu: mỗi file/thư mục có **một owner chịu trách nhiệm cuối**, tránh sửa chéo và mất cấu hình.
> Owner không phải người duy nhất được viết code, nhưng là người **review + chịu trách nhiệm** khi merge.

---

## 1. Nguyên tắc

1. **Một đường dẫn — một owner chính.** Có thể có co-owner nhưng phải ghi rõ.
2. **Owner review PR** chạm vào vùng của mình; PR không có owner approve thì không merge.
3. **Không push trực tiếp `main`.** Dùng nhánh `feat/mN-...`, `fix/mN-...`, `docs/mN-...`.
4. **Đổi hợp đồng phải báo.** Sửa `docs/contracts.md`, `docs/architecture.md`, `database/` hoặc port/service/path → tag các owner bị ảnh hưởng.
5. **Bằng chứng của ai, người đó giữ.** Không sửa file evidence của người khác.
6. **Owner vắng > 24h** thì M5 chỉ định backup owner (tham vấn M1) và ghi lại trong PR/chat.
7. **M5 là repo maintainer** — quản lý branch protection, issue/PR, merge, CI, CODEOWNERS, tag/release, README. **M1 là technical lead** — chốt hợp đồng kỹ thuật, kiến trúc và điều phối tích hợp.

---

## 2. Bảng ownership theo thư mục

| Đường dẫn | Owner chính | Review bắt buộc | Ghi chú |
|---|---|---|---|
| `README.md`, `docs/README.md` | M5 | M1 | Repo maintainer; M1–M4 gửi nội dung phần mình |
| `VERSION`, `CHANGELOG.md` | M5 | M1 | M5 là release manager |
| `Makefile`, `.github/`, `.shellcheckrc`, `.editorconfig`, `.gitignore` | M5 | M1 | CI, branch, lint, release |
| `docs/00-cau-truc-repo.md`, `docs/03-cau-truc-repo-hoan-thien.md`, `docs/06-file-ownership.md` | M5 | M1 | cấu trúc repo, ownership |
| `docs/01`, `docs/02`, `docs/04`, `docs/05` | M1 | M5 | tài liệu dự án/kế hoạch |
| `docs/architecture.md` | M1 | M2, M4, M5 | sơ đồ VM, IP, luồng |
| `docs/contracts.md` | M1 | ALL | hợp đồng port/service/schema/path |
| `docs/checklist.md` | M1 | ALL | mapping yêu cầu → bằng chứng |
| `docs/deploy-manifest.md` | M5 | M1, M4 | nguồn repo → đích VM |
| `docs/decisions/ADR-*.md` | Người ra quyết định | M1 | mỗi ADR một quyết định |
| `docs/runbooks/00-cai-dat-tu-dau.md` | M1 | M5 | cài từ VM trắng |
| `docs/runbooks/01-trien-khai.md` | M5 | M1 | deploy/rollback |
| `docs/runbooks/02-sao-luu-khoi-phuc.md` | M4 | M5 | backup/restore |
| `docs/runbooks/03-demo.md` | M5 | M1 | kịch bản demo |
| `docs/runbooks/04-xu-ly-su-co.md` | M1 | ALL | troubleshooting |
| `docs/report/00-tong-quan.md` | M1 | ALL | tổng quan, phân công |
| `docs/report/01-ha-tang-web-bao-mat.md` | M2 | M1 | M1 viết phần hạ tầng, M2 phần web/TLS |
| `docs/report/02-ung-dung-csdl.md` | M3 | M4, M1 | M3 phần app, M4 phần CSDL/backup |
| `docs/report/03-van-hanh-tu-dong-hoa.md` | M5 | M1 | toolkit, shellcheck |
| `docs/report/04-danh-gia-bao-mat.md` | M1 | M2 | Lynis, rủi ro, đánh đổi |
| `docs/report/05-ket-luan.md` | M1 | ALL | kết quả, bài học |
| `docs/qa/cau-hoi-van-dap.md` | ALL | M1 | mỗi người trả lời phần mình |
| `docs/evidence/01-system/` | M1 | M3, M4, M5 | E2E, service, port |
| `docs/evidence/02-security/` | M1 | M2 | UFW, SSH, fail2ban, auditd, Lynis |
| `docs/evidence/03-backup-restore/` | M4 | M5 | backup, checksum, timer, restore |
| `docs/evidence/04-automation/` | M5 | M1 | menu, rollback, alert, shellcheck |
| `docs/evidence/05-report-qa/` | M1 | ALL | demo, Q&A, ảnh báo cáo |
| `infra/` | M1 | M5 | VM, netplan, bootstrap, inventory |
| `security/ssh/` | M1 | M2 | SSH hardening |
| `security/firewall/` | M1 | M5 | UFW/firewalld |
| `security/auditd/` | M1 | M2 | rule audit |
| `security/lynis/` | M1 | M2 | baseline/after/remediation |
| `security/fail2ban/jail.d/sshd.local` | M1 | M2 | jail SSH |
| `security/fail2ban/jail.d/nginx.local` | M2 | M1 | jail web |
| `web/` | M2 | M1 | Nginx, vhost, TLS, static |
| `app/` | M3 | M5 | FastAPI, test, systemd unit, env example |
| `database/` | M4 | M3 | schema/role/pg_hba/migration |
| `ops/backup/`, `ops/systemd/notes-backup.*`, `ops/conf/backup.conf` | M4 | M5 | logic backup/restore |
| `ops/lib/`, `ops/bin/`, `ops/conf/*` (trừ backup), `ops/systemd/*` (trừ backup), `ops/cron/` | M5 | M1, M4 | toolkit, healthcheck, notify |
| `tests/` | M5 | M4 | smoke/integration/restore-drill |
| `tools/` | M5 | M1 | package/report/verify |
| `dist/` | M5 | M1 | sinh ra khi package, **không commit** |

---

## 3. Co-ownership & file bị chia

Một số file có nội dung của nhiều người. Quy ước:

| File / nhóm file | Owner chính | Co-owner | Cách phối hợp |
|---|---|---|---|
| `docs/report/01-ha-tang-web-bao-mat.md` | M2 | M1 (hạ tầng, bảo mật) | M1 gửi section, M2 ghép; M2 không sửa số liệu của M1 |
| `docs/report/02-ung-dung-csdl.md` | M3 | M4 (CSDL, backup) | M3 ghép, M4 review phần DB/backup |
| `security/fail2ban/jail.d/` | M1 | M2 | tách file `sshd.local` / `nginx.local` |
| `tests/restore-drill.sh` | M5 | M4 | M4 định nghĩa kịch bản, M5 viết script |
| `docs/qa/cau-hoi-van-dap.md` | M1 | ALL | mỗi người thêm câu trả lời phần mình |
| `README.md`, `docs/README.md` | M5 | M1–M4 | thành viên gửi nội dung, M5 cập nhật/tổng hợp |
| `docs/00`, `docs/03`, `docs/06` | M5 | M1 | repo structure/ownership; M1 review kỹ thuật |

**Quy tắc:** co-owner muốn sửa phần của người khác phải mở PR nhỏ, ghi rõ “chỉ sửa phần X”, tag owner chính.

---

## 4. Backup owner (khi owner chính vắng)

| Vùng | Owner chính | Backup owner |
|---|---|---|
| Hạ tầng, firewall, SSH, auditd, Lynis | M1 | M5 |
| Web, TLS, fail2ban web | M2 | M1 |
| App, systemd | M3 | M5 |
| CSDL, backup/restore | M4 | M3 |
| Toolkit, CI, release, demo, repo admin | M5 | M1 |
| Tài liệu kỹ thuật, báo cáo tổng hợp | M1 | M5 |

Backup owner được phép approve PR khẩn cấp nhưng phải ghi lý do và tag owner chính.

---

## 5. Quy tắc review & merge

### 5.1. Ai review gì

| Loại PR | Reviewer tối thiểu |
|---|---|
| Chỉ sửa vùng của mình | 1 người khác bất kỳ |
| Sửa `README.md`, `CODEOWNERS`, CI, release | M5 + M1 |
| Sửa `contracts`, `architecture`, `checklist` | M1 + owner bị ảnh hưởng |
| Sửa `database/` hoặc schema | M4 + M3 |
| Sửa `ops/backup/` | M4 + M5 |
| Sửa `web/` | M2 + M1 |
| Sửa `app/` | M3 + M5 |
| Hotfix demo | Owner + 1 người bất kỳ, báo M1 + M5 |

### 5.2. Điều kiện merge

- [ ] Owner chính approve.
- [ ] CI xanh (shellcheck, pytest).
- [ ] Không có secret/private key/backup trong diff.
- [ ] Docs/evidence liên quan đã cập nhật.
- [ ] Không sửa file ngoài phạm vi PR (nếu có, ghi lý do).
- [ ] PR nhỏ, dễ đọc; ưu tiên ≤ 300 dòng thay đổi.

### 5.3. Thời hạn review

- Bình thường: trong **24h**.
- Trước demo/feature freeze: trong **4h**.
- Quá hạn: nhắn trực tiếp owner; nếu vẫn không có, M1 chỉ định backup owner.

---

## 6. Quy tắc đổi hợp đồng

Áp dụng khi sửa:

- `docs/contracts.md`
- `docs/architecture.md`
- port, service name, path, schema, role, endpoint
- `database/postgres/init/`
- `web/nginx/sites-available/`
- `app/systemd/notes-app.service`

Quy trình:

1. Mở PR sửa hợp đồng trước (hoặc cùng PR).
2. Tag **tất cả owner bị ảnh hưởng**.
3. Chỉ merge khi không còn phản đối.
4. Cập nhật code/config cùng ngày.
5. Ghi một dòng vào `CHANGELOG.md` nếu ảnh hưởng release.

---

## 7. Mẫu `.github/CODEOWNERS`

> Thay `@user-m1`… bằng GitHub username thật. File này giúp GitHub tự tag reviewer.

```text
# Mặc định: repo maintainer
*                       @user-m5

# Repo management / README / cấu trúc
/README.md              @user-m5
/docs/README.md         @user-m5
/docs/00-cau-truc-repo.md             @user-m5
/docs/03-cau-truc-repo-hoan-thien.md  @user-m5
/docs/06-file-ownership.md            @user-m5
/docs/deploy-manifest.md              @user-m5

# Tài liệu kỹ thuật / dự án
/docs/01-*.md           @user-m1
/docs/02-*.md           @user-m1
/docs/04-*.md           @user-m1
/docs/05-*.md           @user-m1
/docs/architecture.md   @user-m1
/docs/contracts.md      @user-m1
/docs/checklist.md      @user-m1
/docs/report/           @user-m1
/docs/evidence/         @user-m1
/docs/qa/               @user-m1

# Hạ tầng & bảo mật
/infra/                 @user-m1
/security/ssh/          @user-m1
/security/firewall/     @user-m1
/security/auditd/       @user-m1
/security/lynis/        @user-m1
/security/fail2ban/jail.d/sshd.local   @user-m1
/security/fail2ban/jail.d/nginx.local  @user-m2

# Web
/web/                   @user-m2

# App
/app/                   @user-m3

# CSDL & backup
/database/              @user-m4
/ops/backup/            @user-m4
/ops/systemd/notes-backup.* @user-m4
/ops/conf/backup.conf   @user-m4

# Toolkit, CI, release
/ops/                   @user-m5
/tests/                 @user-m5 @user-m4
/tools/                 @user-m5
/Makefile               @user-m5
/.github/               @user-m5
/VERSION                @user-m5
/CHANGELOG.md           @user-m5
```

---

## 8. Xử lý xung đột

| Tình huống | Cách xử lý |
|---|---|
| Hai người cùng sửa một file | Dừng, tách PR; owner chính quyết định nội dung |
| Owner chính không đồng ý | M5 tổ chức họp 15'; M1 chốt kỹ thuật theo hợp đồng; ghi ADR nếu cần |
| Cần sửa gấp trước demo | Hotfix nhánh `fix/...`, owner + 1 reviewer, báo M1 + M5; M5 merge trong 4h |
| File không có owner | M5 tạm thời làm owner, cập nhật bảng này + CODEOWNERS |
| Owner rời nhóm/không liên lạc | M5 chuyển ownership, cập nhật doc + CODEOWNERS, báo M1 |

---

## 9. Checklist cho owner

- [ ] Biết toàn bộ file thuộc vùng mình.
- [ ] Review PR trong 24h.
- [ ] Giữ file chạy được sau mỗi merge.
- [ ] Cập nhật evidence/report khi thay đổi hành vi.
- [ ] Không để secret lọt vào vùng mình.
- [ ] Khi vắng, báo backup owner, M5 (repo maintainer) và M1 (technical lead).
