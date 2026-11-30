# Đồ án thực hành Linux & Ứng dụng — Notes App trên 2 VM

Repo hợp nhất cho đồ án Linux: hạ tầng, Nginx/TLS, ứng dụng Node.js, PostgreSQL,
sao lưu/khôi phục và bộ công cụ vận hành bằng Bash.

> Trạng thái: **hoàn thiện các thành phần kỹ thuật**. Báo cáo PDF và gói nộp được
> tạo ở bước cuối; xem mục 7.

## 1. Thông tin nhóm

| Mã | Họ tên | MSSV | Vai trò | Vùng phụ trách |
|---|---|---|---|---|
| M1 | Nguyễn Ngọc Tuân | `[ĐIỀN: MSSV]` | Hạ tầng, mạng, bảo mật hệ thống | `infra/`, `security/ssh`, `security/firewall`, `security/auditd`, `security/lynis` |
| M2 | `[ĐIỀN: Họ tên]` | `[ĐIỀN: MSSV]` | Reverse proxy, TLS, bảo mật web | `web/`, `security/fail2ban/nginx.local` |
| M3 | `[ĐIỀN: Họ tên]` | `[ĐIỀN: MSSV]` | Ứng dụng và systemd | `app/` |
| M4 | Đỗ Quốc Đại | `[ĐIỀN: MSSV]` | PostgreSQL, backup/restore | `database/`, `ops/backup/`, `ops/conf/backup.conf`, `docs/runbooks/02-*` |
| M5 | `[ĐIỀN: Họ tên]` | `[ĐIỀN: MSSV]` | Tự động hóa, cảnh báo, quản lý repo | `ops/bin/`, `ops/lib/`, `ops/conf/*` (trừ backup), `tests/`, `tools/`, `README.md` |

Mỗi thành viên sở hữu vùng thư mục tương ứng trong `docs/06-file-ownership.md` và
phải trình bày được phần mình khi vấn đáp.

## 2. Hướng đồ án

Nhóm xây dựng **một hệ thống Notes App** trên hai máy ảo Linux, gồm ba thành phần
bắt buộc của đề:

1. **Hạ tầng, Web và Bảo mật**: Ubuntu Server 22.04, UFW, SSH key-only, fail2ban,
   auditd, Lynis; Nginx làm reverse proxy cho 2 virtual host, TLS tự ký.
2. **Ứng dụng và CSDL**: Node.js/Express đọc/ghi PostgreSQL, chạy bằng systemd,
   bí mật đặt trong `EnvironmentFile` quyền hạn chế.
3. **Vận hành và Tự động hóa**: bộ công cụ Bash gồm menu, deploy/rollback,
   backup/restore, health-check, cảnh báo email, xoay vòng log; backup tự động
   bằng systemd timer và rsync sang VM2.

Công nghệ chính:

| Thành phần | Lựa chọn |
|---|---|
| Hệ điều hành | Ubuntu Server 22.04.5 LTS |
| Ảo hóa | Oracle VirtualBox |
| Web server | Nginx, 2 vhost `app.lab` và `status.lab` |
| TLS | Chứng chỉ tự ký X.509 SAN |
| Ứng dụng | Node.js 22 + Express 5 |
| CSDL | PostgreSQL 14, database `notesdb`, role `notes_app` |
| Dịch vụ | systemd unit `notes-app`, timer backup/health |
| Tự động hóa | Bash + `ops/lib/common.sh` + systemd timer |

## 3. Kiến trúc và sơ đồ VM

```text
Người dùng / curl / trình duyệt
        │ HTTP 80 → 301 → HTTPS 443
        ▼
lab-svc (192.168.56.10)
  Nginx
    ├── app.lab    → proxy_pass http://127.0.0.1:8000
    └── status.lab → /var/www/status
        │
        ▼
  notes-app (systemd, Node.js/Express)
        │ DATABASE_URL
        ▼
  PostgreSQL 14 (127.0.0.1:5432, notesdb)

  /var/backups/notes
        │ rsync qua SSH 2222
        ▼
lab-bak (192.168.56.11)
  user backup → /srv/backups/notes
```

| Máy | Vai trò | Thành phần |
|---|---|---|
| `lab-svc` | Máy dịch vụ | Nginx, `notes-app`, PostgreSQL, bộ ops, backup local |
| `lab-bak` | Máy nhận backup / bastion | SSH 2222, user `backup`, `/srv/backups/notes`, fail2ban, auditd |
| Host | Quản trị | VirtualBox, SSH client, snapshot, trình duyệt/curl |

Mạng:

- NAT: `enp0s3` (DHCP), dùng để cài gói và gửi email.
- Host-only: `enp0s8`, `lab-svc` = `192.168.56.10/24`, `lab-bak` = `192.168.56.11/24`.
- SSH: cổng `2222`, key-only, không đăng nhập root.

## 4. Cách tái tạo hệ thống

### 4.1. Chuẩn bị

- VirtualBox, 2 VM Ubuntu Server 22.04.5 LTS.
- Mỗi VM: NAT + Host-only, tối thiểu 1 vCPU / 1 GB RAM / 20 GB đĩa.
- Repo được clone trên `lab-svc` tại `/home/admin/linux-project`.
- Snapshot `base-clean` trước khi cấu hình.

### 4.2. Dựng nền 2 VM

Trên từng VM:

```bash
cd ~/linux-project
sudo bash infra/bootstrap/00-base.sh --hostname "$(hostname -s)"
sudo bash infra/bootstrap/01-users-sudo.sh --public-key-file /path/to/admin.pub
sudo bash infra/bootstrap/02-disk-mount.sh --disk ... --expected-serial ... --expected-bytes ...
```

Sau đó áp SSH/UFW theo runbook:

```bash
sudo bash security/ssh/apply.sh --role "$(hostname -s)" --dry-run
sudo bash security/ssh/apply.sh --role "$(hostname -s)" --apply
sudo bash security/firewall/ufw/apply.sh --role "$(hostname -s)" --dry-run
sudo bash security/firewall/ufw/apply.sh --role "$(hostname -s)" --apply
```

Kiểm tra kết nối SSH mới rồi mới `--confirm`. Chi tiết đầy đủ trong
`docs/runbooks/00-cai-dat-tu-dau.md`.

### 4.3. PostgreSQL trên `lab-svc`

```bash
sudo apt-get install -y postgresql postgresql-client
sudo cp database/postgres/conf.d/10-lab.conf /etc/postgresql/14/main/conf.d/
sudo cp database/postgres/pg_hba.conf     /etc/postgresql/14/main/pg_hba.conf
sudo chown postgres:postgres /etc/postgresql/14/main/conf.d/10-lab.conf \
  /etc/postgresql/14/main/pg_hba.conf
sudo systemctl restart postgresql

cd /tmp
sudo -u postgres psql -v ON_ERROR_STOP=1 < ~/linux-project/database/postgres/init/01-roles.sql
sudo -u postgres psql -c "ALTER ROLE notes_app PASSWORD 'MatKhauLab';"
sudo -u postgres psql -v ON_ERROR_STOP=1 < ~/linux-project/database/postgres/init/02-schema.sql
sudo -u postgres psql -v ON_ERROR_STOP=1 < ~/linux-project/database/postgres/init/03-seed.sql
```

Kiểm tra:

```bash
ss -ltnp | grep 5432      # chỉ 127.0.0.1:5432
PGPASSWORD='MatKhauLab' psql -h 127.0.0.1 -U notes_app -d notesdb -c 'SELECT count(*) FROM notes;'
```

### 4.4. Ứng dụng và EnvironmentFile

```bash
sudo groupadd --system app 2>/dev/null || true
sudo useradd --system --gid app --home /opt/notes-app \
  --shell /usr/sbin/nologin app 2>/dev/null || true

sudo install -d -o root -g app -m 0750 /etc/notes-app
sudo install -o root -g app -m 0640 \
  ~/linux-project/app/env/app.env.example /etc/notes-app/app.env
sudo sed -i 's/CHANGE_ME/MatKhauLab/' /etc/notes-app/app.env
```

File thật `/etc/notes-app/app.env` **không** nằm trong Git.

### 4.5. Node.js, Nginx và TLS

```bash
curl -fsSL https://deb.nodesource.com/setup_22.x | sudo -E bash -
sudo apt-get install -y nodejs nginx openssl rsync curl python3

cd ~/linux-project
sudo bash web/nginx/apply.sh --dry-run
sudo bash web/nginx/apply.sh
```

`web/nginx/apply.sh` sinh chứng chỉ tự ký, cài 2 vhost, kiểm tra `nginx -t`,
reload Nginx và test bằng placeholder. Cert/key không nằm trong Git.

### 4.6. Deploy ứng dụng và bộ ops

```bash
cd ~/linux-project
sudo bash ops/bin/deploy.sh --dry-run
sudo bash ops/bin/deploy.sh
```

Deploy sẽ:

- Copy app vào `/opt/notes-app/current`, chạy `npm ci --omit=dev`.
- Cài Nginx config, static status, systemd unit.
- Cài ops runtime vào `/usr/local/bin`, `/opt/notes-ops`, `/etc/notes-ops`.
- Bật `notes-backup.timer` và `notes-health.timer`.
- Tự rollback nếu `nginx -t`, restart app, health-check hoặc smoke fail.

### 4.7. Kiểm tra sau tái tạo

```bash
systemctl is-active notes-app nginx postgresql
systemctl list-timers --all --no-pager 'notes-*'

curl -kfsS -H 'Host: app.lab' https://127.0.0.1/healthz
curl -kfsS -H 'Host: status.lab' https://127.0.0.1/ | head -3

sudo bash tests/smoke.sh
sudo /usr/local/bin/notes-healthcheck; echo "rc=$?"
```

### 4.8. Backup và restore

```bash
sudo /opt/notes-ops/backup/backup.sh --dry-run
sudo /opt/notes-ops/backup/backup.sh

sudo /opt/notes-ops/backup/restore.sh --latest --test-db notesdb_check --yes
```

Trên `lab-bak` cần user `backup`, thư mục `/srv/backups/notes`, khóa SSH
`/root/.ssh/notes_backup_ed25519` và `known_hosts` riêng; xem
`docs/runbooks/02-sao-luu-khoi-phuc.md` và evidence M4.

## 5. Vận hành và demo nhanh

```bash
# Menu điều phối
sudo bash ops/bin/menu.sh

# Deploy / rollback
sudo bash ops/bin/deploy.sh --dry-run
sudo bash ops/bin/deploy.sh

# Health-check và cảnh báo
sudo /usr/local/bin/notes-healthcheck
sudo systemctl stop nginx
sudo /usr/local/bin/notes-healthcheck; echo "rc=$?"
sudo systemctl start nginx

# Xoay vòng log
sudo /usr/local/bin/notes-rotate-logs -f /var/log/nginx/access.log -n 7

# Backup/restore
sudo /opt/notes-ops/backup/backup.sh
sudo /opt/notes-ops/backup/restore.sh --latest --test-db notesdb_check --yes
```

Cấu hình cảnh báo email: `/etc/msmtprc` (không commit), người nhận trong
`/etc/notes-ops/thresholds.conf`.

## 6. Cấu trúc repo

```text
app/        Node.js/Express, test, systemd unit, env example
database/   PostgreSQL init, schema, seed, pg_hba, conf.d
docs/       kiến trúc, hợp đồng, runbook, bằng chứng, báo cáo
infra/      bootstrap VM, netplan, inventory
ops/        toolkit Bash, backup/restore, systemd timer, config
security/   SSH, UFW, fail2ban, auditd, Lynis
tests/      smoke test và fixture
tools/      đóng gói, kiểm tra gói nộp
web/        Nginx, TLS, trang status
```

## 7. Sản phẩm nộp

Báo cáo PDF có thể đặt trong `docs/report/` hoặc truyền trực tiếp khi đóng gói,
không bắt buộc phải có thư mục `docs/`:

```bash
make package
# hoặc chỉ định PDF ở bất kỳ đâu
tools/package-submission.sh -r /path/to/bao-cao.pdf \
  -n MSSV1_MSSV2_MSSV3_MSSV4_MSSV5
```

Kiểm tra gói:

```bash
make verify
# hoặc
tools/verify-submission.sh -f dist/MSSV1_....tar.gz
```

Gói nộp gồm: báo cáo PDF, script Bash, file cấu hình thật, README và MANIFEST.
Không đưa `.env`, private key, chứng chỉ/khóa TLS, file backup hay `node_modules`
vào gói.

## 8. Tài liệu

- [Mục lục tài liệu](docs/README.md)
- [Kiến trúc](docs/architecture.md)
- [Hợp đồng giao diện](docs/contracts.md)
- [Deploy manifest](docs/deploy-manifest.md)
- [Phân công thành viên](docs/01-phan-cong-thanh-vien.md)
- [File ownership](docs/06-file-ownership.md)
- [Runbook cài đặt](docs/runbooks/00-cai-dat-tu-dau.md)
- [Runbook deploy](docs/runbooks/01-trien-khai.md)
