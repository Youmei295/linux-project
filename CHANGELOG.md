# Changelog

## [Unreleased]

### Đang làm

- M1: 2 VM nền, network, SSH, UFW, disk.
- M2: Nginx, 2 vhost, TLS.
- M3: FastAPI, systemd, endpoint.
- M4: PostgreSQL, backup/restore.
- M5: repo management, CI, ops toolkit.

## [0.1.0-dev] - 2026-11-09

### Thêm

- Scaffold repo theo `docs/03-cau-truc-repo-hoan-thien.md`.
- `.gitignore`, `.editorconfig`, `.shellcheckrc`, markdownlint config.
- CI shellcheck + pytest + markdownlint.
- `README.md` khung và mục lục tài liệu.
- `docs/repo-management.md`, `docs/deploy-manifest.md`.
- `.github/CODEOWNERS`, PR template, issue template.
- `ops/lib/common.sh`, `ops/bin/menu.sh`.
- `ops/conf/services.conf`, `ops/conf/thresholds.conf`.
- `Makefile` với lint/test/smoke/restore/verify/report/package.
