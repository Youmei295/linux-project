# Runbook 01 — Triển khai v0

> M5 phụ trách. Deploy app + Nginx + systemd unit, kiểm tra health, rollback nếu lỗi.

## 1. Điều kiện trước khi deploy

- [ ] M1: 2 VM, SSH, UFW đã mở 80/443, mount `/srv` ổn định.
- [ ] M2: `web/nginx/nginx.conf`, 2 vhost, TLS đã sẵn sàng.
- [ ] M3: app chạy local `127.0.0.1:8000`, có `app/systemd/notes-app.service`.
- [ ] M3: user `app` tồn tại.
- [ ] M3: `/etc/notes-app/app.env` tồn tại, quyền `0640 root:app`.
- [ ] M4: DB `notesdb`, role `notes_app` sẵn sàng.
- [ ] Có snapshot gần nhất.

## 2. Kiểm tra trước khi deploy

```bash
sudo ops/bin/deploy.sh --dry-run
```

Dry-run chỉ đọc và in kế hoạch, không sửa file/dịch vụ.

## 3. Deploy

```bash
sudo ops/bin/deploy.sh
```

Script sẽ:

1. Backup app/Nginx/static/systemd unit hiện tại.
2. Copy app vào `/opt/notes-app/current`.
3. `chown -R app:app`.
4. Chạy `npm ci --omit=dev` nếu có `package.json` + `package-lock.json`.
5. Copy Nginx config, snippets, 2 vhost.
6. Tạo symlink `sites-enabled/app.conf`, `sites-enabled/status.conf`.
7. Copy trang status vào `/var/www/status`.
8. Cài systemd unit, `daemon-reload`, `enable`.
9. `nginx -t`.
10. Restart `notes-app`, reload Nginx.
11. Health-check `http://127.0.0.1:8000/healthz`.
12. Cài ops runtime (`common.sh`, backup/health/rotate/notify, config) và 4 unit `notes-backup`/`notes-health`; `enable --now` hai timer.
13. Rollback nếu bất kỳ bước nào lỗi.

## 4. Deploy kèm smoke test

```bash
sudo ops/bin/deploy.sh --smoke
```

Smoke test kiểm tra:

- `app.lab/healthz`
- `status.lab/`
- redirect 301
- service active
- port listening

## 5. Kiểm tra sau deploy

```bash
systemctl status notes-app --no-pager
systemctl status nginx --no-pager
journalctl -u notes-app -n 50 --no-pager
curl -kfsS -H 'Host: app.lab' https://127.0.0.1/healthz
curl -kfsS -H 'Host: status.lab' https://127.0.0.1/
```

## 6. Rollback

Script tự rollback khi:

- `nginx -t` fail,
- restart `notes-app` fail,
- reload Nginx fail,
- health-check fail,
- smoke test fail (nếu dùng `--smoke`).

Backup nằm tại:

```text
/var/backups/notes/deploy/<timestamp>/
```

Nếu cần rollback thủ công, dùng backup gần nhất:

```bash
ls -1t /var/backups/notes/deploy/
```

Sau đó khôi phục app/nginx/unit từ thư mục tương ứng và:

```bash
sudo systemctl daemon-reload
sudo nginx -t
sudo systemctl restart notes-app
sudo systemctl reload nginx
```

## 7. Lỗi thường gặp

| Lỗi | Kiểm tra |
|---|---|
| `User app chưa tồn tại` | M3 phải tạo user `app` |
| `Không thấy /etc/notes-app/app.env` | M3 phải tạo EnvironmentFile |
| `npm ci` fail | Node/npm trên VM, quyền `app`, mạng |
| `nginx -t` fail | Config M2, symlink, snippet |
| Restart `notes-app` fail | `journalctl -u notes-app`, env, quyền file |
| Health-check fail | app listen 8000, DB, env DSN |
| Smoke fail | Nginx/TLS/app/DB chưa sẵn sàng |

## 8. Lưu ý

- Không ghi đè `/etc/notes-app/app.env`.
- Không commit private key/secret.
- Luôn chạy `--dry-run` trước khi deploy lần đầu trên VM mới.
- Giữ snapshot trước demo.
