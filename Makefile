SHELL := /bin/bash
.DEFAULT_GOAL := help

APP_DIR := app
DIST_DIR := dist

.PHONY: help lint shellcheck markdownlint test smoke restore verify report package clean

help: ## Hiển thị trợ giúp
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | sort | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-14s\033[0m %s\n", $$1, $$2}'

lint: shellcheck markdownlint ## Chạy shellcheck + markdownlint

shellcheck: ## Kiểm tra script Bash (bỏ qua file rỗng)
	@if command -v shellcheck >/dev/null 2>&1; then \
		find . -type f -name '*.sh' -not -path './.git/*' -size +0c -print0 \
			| xargs -0 -r shellcheck; \
	else \
		echo "shellcheck chưa cài; bỏ qua (CI sẽ chạy)"; \
	fi

markdownlint: ## Kiểm tra Markdown
	@if command -v markdownlint >/dev/null 2>&1; then \
		markdownlint '**/*.md'; \
	elif command -v npx >/dev/null 2>&1; then \
		npx --yes markdownlint-cli2 '**/*.md'; \
	else \
		echo "markdownlint chưa cài; bỏ qua"; \
	fi

test: ## Chạy test nếu có (Node/Python); không có thì bỏ qua
	@if find $(APP_DIR) -type f \( -name '*.test.js' -o -name '*.spec.js' -o -name 'test_*.js' \) -size +0c -print -quit | grep -q .; then \
		cd $(APP_DIR) && \
		if [[ -f package-lock.json ]]; then npm ci; else npm install; fi && \
		npm test; \
	elif find $(APP_DIR) -type f -name 'test_*.py' -size +0c -print -quit | grep -q .; then \
		cd $(APP_DIR) && python3 -m pytest -q; \
	else \
		echo "Chưa có test Node/Python; bỏ qua"; \
	fi

smoke: ## Kiểm tra E2E trên VM lab (B4)
	@if [[ ! -s tests/smoke.sh ]]; then echo "tests/smoke.sh chưa implement (B4)"; exit 1; fi
	@bash tests/smoke.sh

restore: ## Diễn tập restore (B6, destructive)
	@if [[ ! -s tests/restore-drill.sh ]]; then echo "tests/restore-drill.sh chưa implement (B6)"; exit 1; fi
	@bash tests/restore-drill.sh --yes

verify: ## Kiểm tra repo trước khi nộp (B7)
	@if [[ ! -s tools/verify-submission.sh ]]; then echo "tools/verify-submission.sh chưa implement (B7)"; exit 1; fi
	@bash tools/verify-submission.sh

report: ## Xuất báo cáo PDF (B7)
	@if [[ ! -s tools/build-report.sh ]]; then echo "tools/build-report.sh chưa implement (B7)"; exit 1; fi
	@bash tools/build-report.sh

package: ## Tạo gói nộp trong dist/ (B7)
	@if [[ ! -s tools/package-submission.sh ]]; then echo "tools/package-submission.sh chưa implement (B7)"; exit 1; fi
	@bash tools/package-submission.sh

clean: ## Dọn file sinh ra
	rm -rf $(DIST_DIR) $(APP_DIR)/.pytest_cache $(APP_DIR)/.venv
	find . -type d -name '__pycache__' -prune -exec rm -rf {} +
