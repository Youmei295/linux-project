# Quản lý repo

> M5 là repo maintainer. Tài liệu này chốt branch, label, milestone, PR flow và branch protection.

## 1. Branch

| Branch | Mục đích |
|---|---|
| `main` | Nhánh tích hợp, luôn xanh |
| `b1-m5` | Nhánh làm việc Block 1 của M5 |
| `feat/mN-...` | Tính năng theo thành viên |
| `fix/mN-...` | Sửa lỗi |
| `docs/mN-...` | Tài liệu |

Quy ước:

- Không push trực tiếp `main`.
- Mỗi PR nhỏ, thời gian sống ≤ 3 ngày.
- Rebase `main` trước khi mở PR.
- Squash merge, xóa branch sau khi merge.

## 2. Branch protection cho `main`

Bật trong **GitHub → Settings → Branches → Add rule**:

- [ ] Require a pull request before merging.
- [ ] Require approvals: **1**.
- [ ] Dismiss stale approvals khi có commit mới.
- [ ] Require status checks: **Lint**, **Test**.
- [ ] Require branches to be up to date.
- [ ] Require conversation resolution.
- [ ] Do not allow force pushes.
- [ ] Do not allow deletions.
- [ ] Restrict who can push (nếu GitHub cho phép).

> Nếu chưa cấu hình được trên GitHub, ghi lại vào PR/report là “chưa bật” và nhờ M1/M5 có quyền admin bật.

## 3. Label

| Label | Ý nghĩa |
|---|---|
| `component:infra` | VM, mạng, firewall, SSH |
| `component:web` | Nginx, TLS, vhost |
| `component:app` | FastAPI, systemd |
| `component:db` | PostgreSQL, schema, role |
| `component:ops` | Toolkit, backup, healthcheck, CI |
| `member:m1` … `member:m5` | Người phụ trách |
| `area:docs` | Tài liệu, báo cáo, evidence |
| `area:demo` | Demo, Q&A |
| `blocker` | Chặn người khác |
| `good-first-task` | Việc nhỏ, dễ bắt đầu |

## 4. Milestone

| Milestone | Gate |
|---|---|
| B1 — Foundation | Repo/CI, contract, 2 VM |
| B2 — Skeleton | Nginx placeholder, app health, DB localhost, menu |
| B3 — App/DB | App đọc/ghi DB, systemd, TLS config |
| B4 — E2E | HTTPS → Nginx → app → DB, 2 vhost |
| B5 — Security/Backup | fail2ban, auditd, backup/rsync, alert |
| B6 — Toolkit/Restore | Restore drill, rollback, shellcheck |
| B7 — Report/Demo | PDF, demo, package |
| B8 — Submit | Nộp, backup ngoài repo |

## 5. PR flow

1. Tạo issue theo template, gắn label + milestone.
2. Tạo branch từ `main`.
3. Commit theo Conventional Commits.
4. Mở PR, điền template.
5. CI xanh + owner approve.
6. Squash merge, xóa branch.
7. Cập nhật issue/milestone.

## 6. Review

- Owner chính review theo `docs/06-file-ownership.md`.
- PR chạm nhiều vùng cần thêm M1/M5.
- Hotfix trước demo: owner + 1 reviewer, báo M1 + M5.
- Không merge nếu còn secret, file backup, private key.

## 7. CODEOWNERS

Mẫu nằm ở `.github/CODEOWNERS`. Thay `@user-m1`… bằng GitHub username thật.
