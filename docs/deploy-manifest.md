# Deploy manifest — nguồn trong repo → đích trên VM

> M5 quản lý file này. Cập nhật khi thêm/bớt file cấu hình hoặc đổi đường dẫn.

## 1. Hạ tầng & bảo mật

| Nguồn trong repo | Đích trên VM | Quyền |
|---|---|---|
| `infra/bootstrap/*.sh` | chạy trực tiếp | `0755` |
| `infra/vm/netplan/01-lab.yaml` | Mẫu; `infra/bootstrap/00-base.sh` sinh `/etc/netplan/99-notes-lab.yaml` theo hostname | `0600 root:root` |
| `security/ssh/sshd_config.d/99-hardening.conf` | `/etc/ssh/sshd_config.d/99-hardening.conf` | `0644 root:root` |
| `security/ssh/sshd_config.d/90-bastion-admin.conf` | **Chỉ `lab-bak`:** `/etc/ssh/sshd_config.d/90-bastion-admin.conf`; kiểm tra toàn bộ candidate trước khi cài | `0644 root:root` |
| `security/firewall/ufw/apply.sh` | chạy trực tiếp | `0755` |
| `security/fail2ban/jail.d/*.local` | `/etc/fail2ban/jail.d/` | `0644 root:root` |
| `security/auditd/rules.d/10-identity.rules` | `/etc/audit/rules.d/10-identity.rules` | `0640 root:root` |
| `security/lynis/apply.sh` | Chạy bằng sudo; chỉ sửa `UMASK` trong `/etc/login.defs`, giữ quyền file hiện có | Script `0755` |
| `security/lynis/config/issue` | `/etc/issue` | `0644 root:root` |
| `security/lynis/config/60-notes-umask.sh` | `/etc/profile.d/60-notes-umask.sh` | `0644 root:root` |
| `security/lynis/config/60-notes-core.conf` | `/etc/security/limits.d/60-notes-core.conf` | `0644 root:root` |

## 2. Web

| Nguồn trong repo | Đích trên VM | Quyền |
|---|---|---|
| `web/nginx/nginx.conf` | `/etc/nginx/nginx.conf` | `0644 root:root` |
| `web/nginx/sites-available/*.conf` | `/etc/nginx/sites-available/` | `0644 root:root` |
| `web/nginx/snippets/*.conf` | `/etc/nginx/snippets/` | `0644 root:root` |
| `web/static/status/index.html` | `/var/www/status/index.html` | `0644 www-data:www-data` |
| `web/tls/generate-selfsigned.sh` | chạy trực tiếp | `0755` |

Liên kết cần tạo:

```bash
sudo ln -sf /etc/nginx/sites-available/app.conf /etc/nginx/sites-enabled/app.conf
sudo ln -sf /etc/nginx/sites-available/status.conf /etc/nginx/sites-enabled/status.conf
```

## 3. Ứng dụng

| Nguồn trong repo | Đích trên VM | Quyền |
|---|---|---|
| `app/src/` | `/opt/notes-app/current/src/` | `0755 app:app` |
| `app/requirements.txt` | `/opt/notes-app/current/requirements.txt` | `0644 app:app` |
| `app/env/app.env.example` | `/etc/notes-app/app.env` (tạo từ mẫu) | `0640 root:app` |
| `app/systemd/notes-app.service` | `/etc/systemd/system/notes-app.service` | `0644 root:root` |

## 4. CSDL

| Nguồn trong repo | Đích trên VM | Quyền |
|---|---|---|
| `database/postgres/init/*.sql` | chạy bằng `psql` | — |
| `database/postgres/pg_hba.conf` | `/etc/postgresql/14/main/pg_hba.conf` | `0640 postgres:postgres` |
| `database/postgres/conf.d/10-lab.conf` | `/etc/postgresql/14/main/conf.d/10-lab.conf` | `0644 postgres:postgres` |
| `database/migrations/*.sql` | chạy bằng `psql` | — |

## 5. Ops

| Nguồn trong repo | Đích trên VM | Quyền |
|---|---|---|
| `ops/lib/common.sh` | `/usr/local/lib/notes/common.sh` | `0644 root:root` |
| `ops/bin/menu.sh` | Chạy từ checkout repo: `bash ops/bin/menu.sh` (cần đường dẫn tương đối tới `ops/`) | `0755` |
| `ops/bin/deploy.sh` | Chạy từ checkout repo: `sudo bash ops/bin/deploy.sh` (cần `app/`, `web/`, `tests/`) | `0755` |
| `ops/bin/healthcheck.sh` | `/usr/local/bin/notes-healthcheck` | `0755 root:root` |
| `ops/bin/rotate-logs.sh` | `/usr/local/bin/notes-rotate-logs` | `0755 root:root` |
| `ops/bin/notify.sh` | `/usr/local/bin/notes-notify` | `0755 root:root` |
| `ops/backup/backup.sh` | `/opt/notes-ops/backup/backup.sh` | `0755 root:root` |
| `ops/backup/restore.sh` | `/opt/notes-ops/backup/restore.sh` | `0755 root:root` |
| `ops/backup/rsync-offsite.sh` | `/opt/notes-ops/backup/rsync-offsite.sh` | `0755 root:root` |
| `ops/conf/*.conf` | `/etc/notes-ops/` | `0640 root:root` |
| `ops/systemd/*.service`, `*.timer` | `/etc/systemd/system/` | `0644 root:root` |

## 6. Kiểm tra sau deploy

```bash
nginx -t
systemctl status notes-app --no-pager
systemctl status nginx --no-pager
ss -ltnp | grep -E ':80|:443|:8000|:5432'
curl -kfsS -H 'Host: app.lab' https://127.0.0.1/healthz
curl -kfsS -H 'Host: status.lab' https://127.0.0.1/
```
