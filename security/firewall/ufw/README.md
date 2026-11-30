# UFW rules — bản ghi từ VM lab

Các file trong thư mục này là bản ghi thật từ `/etc/ufw/user.rules` trên hai VM,
phục vụ gói nộp. Không dùng các file này để apply trực tiếp; script chuẩn là `apply.sh`.

| File | Máy | Nội dung |
|---|---|---|
| `user.rules` | `lab-svc` | SSH 2222 từ host, 80/443 từ Host-only, 2222 từ `lab-bak` |
| `user.rules.lab-bak` | `lab-bak` | SSH 2222 từ host và từ `lab-svc` (backup transport) |
| `apply.sh` | — | Script sinh rule, có kiểm tra/rollback |

Ghi chú:

- Không có `before.rules`/`before6.rules`: đây là file vendor mặc định, nhóm không sửa.
- Không có `user6.rules`: lab không có rule IPv6 tùy chỉnh.
- Thời điểm ghi: 2026-11-30.
- Không chứa mật khẩu, khóa hay secret.
