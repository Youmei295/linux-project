# Đồ án thực hành Linux & Ứng dụng

Repo hợp nhất cho đồ án Linux: hạ tầng, web, ứng dụng, CSDL, sao lưu và tự động hóa.

> Trạng thái: **Block 1 — scaffold repo & khung vận hành**. Các file app/DB/web/backup hiện là placeholder, sẽ được M2–M4 hoàn thiện ở các block sau.

## 1. Thông tin nhóm

| Thành viên | MSSV | Vai trò |
|---|---|---|
| M1 | `[MSSV]` | Hạ tầng & mạng |
| M2 | `[MSSV]` | Reverse proxy & bảo mật web |
| M3 | `[MSSV]` | Ứng dụng & systemd |
| M4 | `[MSSV]` | CSDL & sao lưu |
| M5 | `[MSSV]` | Tự động hóa, cảnh báo & quản lý repo |

## 2. Kiến trúc dự kiến

```text
curl/browser
   │ 80/443
   ▼
lab-svc (192.168.56.10)
  Nginx (app.lab, status.lab)
   │ proxy_pass 127.0.0.1:8000
   ▼
  notes-app (systemd)
   │
   ▼
  PostgreSQL (127.0.0.1:5432)
   │
   │ rsync qua SSH
   ▼
lab-bak (192.168.56.11)
  /srv/backups
```

Chi tiết: `docs/architecture.md`, `docs/contracts.md`.

## 3. Bắt đầu nhanh

```bash
# Xem các lệnh
make help

# Kiểm tra shellcheck + markdownlint
make lint

# Chạy test app (khi M3 có test)
make test
```

`smoke` đã có từ B2 nhưng sẽ fail nếu Nginx/app/DB chưa chạy. Các target `restore`, `verify`, `report`, `package` sẽ báo “chưa implement” cho đến đúng block.

```bash
./ops/bin/deploy.sh --dry-run
./ops/bin/healthcheck.sh --help
./tests/smoke.sh --help
```

## 4. Cấu trúc repo

```text
docs/       tài liệu, báo cáo, bằng chứng, runbook
infra/      VM, netplan, bootstrap, inventory
security/   SSH, firewall, fail2ban, auditd, Lynis
web/        Nginx, TLS, site trạng thái
app/        FastAPI, test, systemd unit
database/   PostgreSQL init, schema, seed
ops/        toolkit Bash, backup/restore, timer
tests/      smoke, integration, restore drill
tools/      đóng gói, build report, verify
```

## 5. Tài liệu

- [Mục lục tài liệu](docs/README.md)
- [Kiến trúc](docs/architecture.md)
- [Hợp đồng giao diện](docs/contracts.md)
- [Phân công thành viên](docs/01-phan-cong-thanh-vien.md)
- [Lịch block](docs/02-giai-doan-phu-thuoc.md)
- [File ownership](docs/06-file-ownership.md)
- [Quản lý repo](docs/repo-management.md)
- [Deploy manifest](docs/deploy-manifest.md)

## 6. Quy ước

- Không push trực tiếp `main`; mở PR, CI xanh, owner review.
- Không commit `.env`, private key, backup, log, VM image.
- Mỗi thư mục có owner theo `docs/06-file-ownership.md`.
- M5 là repo maintainer; M1–M4 gửi nội dung phần mình.
