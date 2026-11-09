# Pull Request

## Mục tiêu

<!-- Mô tả ngắn thay đổi này làm gì -->

## Phạm vi

- [ ] Infra / security
- [ ] Web / TLS
- [ ] App / systemd
- [ ] Database / backup
- [ ] Ops / CI / release
- [ ] Docs / evidence

## Cách kiểm tra

<!-- Lệnh đã chạy, kết quả mong đợi -->

```bash
# ví dụ
make lint
make test
```

## Checklist

- [ ] Đã chạy `make lint` (shellcheck + markdownlint)
- [ ] Đã chạy test liên quan
- [ ] Không có secret/private key/backup trong diff
- [ ] Đã cập nhật docs/evidence nếu hành vi thay đổi
- [ ] Chỉ sửa file thuộc vùng của mình, hoặc đã tag owner
- [ ] CI xanh

## Liên quan

Closes #
