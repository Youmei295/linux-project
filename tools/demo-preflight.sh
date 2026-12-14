#!/usr/bin/env bash
# Kiểm tra nhanh môi trường trước demo. Chỉ đọc trạng thái, không thay đổi hệ thống.
# Dùng: sudo bash tools/demo-preflight.sh [-h]

set -euo pipefail

errors=0
checks=0
rc=0

log()  { printf '[preflight] %s\n' "$*" >&2; }
ok()   { checks=$((checks + 1)); printf '[preflight] OK: %s\n' "$*" >&2; }
fail() { errors=$((errors + 1)); printf '[preflight] FAIL: %s\n' "$*" >&2; }
die()  { printf '[preflight] ERROR: %s\n' "$*" >&2; exit 1; }

usage() {
  cat <<'EOF'
Kiểm tra môi trường trước demo Notes App.

Dùng:
  sudo bash tools/demo-preflight.sh
  sudo bash tools/demo-preflight.sh -h

Kiểm tra:
  - hostname lab-svc
  - service notes-app/nginx/postgresql
  - timer notes-health/notes-backup
  - port 80/443/8000/5432
  - UFW active
  - healthcheck rc=0
  - ALERT_EMAIL đã cấu hình
  - SSH sang lab-bak cho backup
EOF
}

trap 'rc=$?; if (( rc != 0 )); then printf "[preflight] ERROR tại dòng %s (rc=%s)\n" "$LINENO" "$rc" >&2; fi' ERR

while getopts ":h" opt; do
  case "${opt}" in
    h) usage; exit 0 ;;
    :) die "Tùy chọn -${OPTARG} cần giá trị" ;;
    \?) die "Tùy chọn không hợp lệ: -${OPTARG}" ;;
  esac
done
shift $((OPTIND - 1))
if [[ $# -gt 0 ]]; then
  die "Tham số dư: $*"
fi

[[ ${EUID} -eq 0 ]] || die "Chạy bằng sudo: sudo bash tools/demo-preflight.sh"

host="$(hostname -s)"
if [[ "${host}" == "lab-svc" ]]; then
  ok "hostname lab-svc"
else
  fail "hostname hiện tại là ${host}, cần lab-svc"
fi

for cmd in curl systemctl ss ufw fail2ban-client ssh; do
  if command -v "${cmd}" >/dev/null 2>&1; then
    ok "có lệnh ${cmd}"
  else
    fail "thiếu lệnh ${cmd}"
  fi
done

for svc in notes-app nginx postgresql; do
  if systemctl is-active --quiet "${svc}"; then
    ok "service ${svc} active"
  else
    fail "service ${svc} không active"
  fi
done

for timer in notes-health.timer notes-backup.timer; do
  if systemctl is-active --quiet "${timer}"; then
    ok "timer ${timer} active"
  else
    fail "timer ${timer} không active"
  fi
done

next_health="$(systemctl show -p NextElapseUSecRealtime --value notes-health.timer 2>/dev/null || true)"
if [[ -n "${next_health}" && "${next_health}" != "infinity" && "${next_health}" != "n/a" ]]; then
  ok "notes-health.timer có lần chạy kế tiếp"
else
  fail "notes-health.timer không có lần chạy kế tiếp (restart timer)"
fi

for port in 80 443 8000 5432; do
  if ss -ltnH | awk -v p=":${port}" '$4 ~ p "$" {found=1} END {exit !found}'; then
    ok "port ${port} listening"
  else
    fail "port ${port} không listening"
  fi
done

if ufw status 2>/dev/null | grep -q '^Status: active'; then
  ok "UFW active"
else
  fail "UFW không active"
fi

if curl -fsS --max-time 5 http://127.0.0.1:8000/healthz >/dev/null 2>&1; then
  ok "app /healthz local OK"
else
  fail "app /healthz local lỗi"
fi

if curl -kfsS --max-time 5 -H 'Host: app.lab' https://127.0.0.1/healthz >/dev/null 2>&1; then
  ok "app /healthz qua Nginx OK"
else
  fail "app /healthz qua Nginx lỗi"
fi

if /usr/local/bin/notes-healthcheck >/tmp/demo-preflight-health.log 2>&1; then
  ok "notes-healthcheck rc=0"
else
  fail "notes-healthcheck rc khác 0 (xem /tmp/demo-preflight-health.log)"
fi

alert_email="$(awk -F= '/^ALERT_EMAIL=/{gsub(/"/,"",$2); print $2}' /etc/notes-ops/thresholds.conf 2>/dev/null || true)"
if [[ -n "${alert_email}" && "${alert_email}" != "root@localhost" ]]; then
  ok "ALERT_EMAIL đã cấu hình"
else
  fail "ALERT_EMAIL chưa cấu hình hoặc vẫn là root@localhost"
fi

if timeout 10 ssh -i /root/.ssh/notes_backup_ed25519 -p 2222 \
  -o BatchMode=yes -o UserKnownHostsFile=/root/.ssh/known_hosts_backup \
  backup@192.168.56.11 'hostname' 2>/dev/null | grep -qx 'lab-bak'; then
  ok "SSH backup sang lab-bak OK"
else
  fail "SSH backup sang lab-bak lỗi"
fi

if fail2ban-client status sshd 2>/dev/null | grep -q '192.168.56.1\b'; then
  fail "fail2ban đang ban 192.168.56.1 (host)"
else
  ok "fail2ban không ban host 192.168.56.1"
fi

used="$(df -P / | awk 'NR==2 {gsub("%","",$5); print $5}')"
if [[ "${used}" =~ ^[0-9]+$ ]] && (( used < 90 )); then
  ok "disk / dùng ${used}%"
else
  fail "disk / dùng ${used}% (>= 90%)"
fi

log "Kết quả: ${checks} OK, ${errors} FAIL"
if (( errors > 0 )); then
  exit 1
fi
log "PASS: môi trường sẵn sàng demo"
