#!/usr/bin/env bash
# Apply the three M1-08 remediations after recording a Lynis baseline.
set -euo pipefail

usage() {
  cat <<'EOF'
Apply the three M1-08 Lynis remediations (umask, console banner, core limits).

Dùng:
  sudo ./apply.sh          Áp dụng; chạy lại trên máy đã cấu hình trả NO CHANGE
  sudo ./apply.sh --help   Trợ giúp

Tùy chọn:
  -h, --help   Hiển thị trợ giúp
EOF
}

case "${1:-}" in
  -h | --help) usage; exit 0 ;;
  "") ;;
  *) printf 'Tham số không hợp lệ: %s (xem --help)\n' "$1" >&2; exit 2 ;;
esac

[[ $EUID == 0 ]] || { echo 'Run with sudo.' >&2; exit 1; }

backup=""
trap 'printf "ERROR: apply.sh failed at line %s (exit %s)\n" "${LINENO}" "$?" >&2' ERR
trap 'if (( $? != 0 )); then printf "Partial changes may exist; backup: %s\n" "${backup:-none}" >&2; fi' EXIT
source_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/config"
exec 9>/run/lock/notes-lynis.lock
flock -n 9 || { echo 'Another M1-08 apply is running.' >&2; exit 1; }
umask 077

sources=(issue 60-notes-umask.sh 60-notes-core.conf)
targets=(/etc/issue /etc/profile.d/60-notes-umask.sh /etc/security/limits.d/60-notes-core.conf)
for source_name in "${sources[@]}"; do
  [[ -f "$source_dir/$source_name" && -s "$source_dir/$source_name" && ! -L "$source_dir/$source_name" ]] || exit 1
done
for target in /etc/login.defs "${targets[@]}"; do
  [[ ! -L "$target" ]] || { echo "Refusing symlink: $target" >&2; exit 1; }
  [[ ! -e "$target" || -f "$target" ]] || exit 1
done
for index in 1 2; do
  if [[ -e ${targets[$index]} ]] && ! cmp -s "$source_dir/${sources[$index]}" "${targets[$index]}"; then
    echo "Existing managed target differs: ${targets[$index]}" >&2
    exit 1
  fi
done
if ! cmp -s "$source_dir/issue" /etc/issue; then
  python3 - <<'PY'
from pathlib import Path
import re
if not re.fullmatch(rb'Ubuntu 22\.04(?:\.\d+)? LTS \\n \\l\n\n', Path('/etc/issue').read_bytes()):
    raise SystemExit('Existing console banner is not the Ubuntu lab default; review before replacing.')
PY
fi
old_umask=$(awk '$1=="UMASK" {print $2}' /etc/login.defs)
[[ $old_umask == 022 || $old_umask == 027 ]] || { echo 'Expected exactly one UMASK 022 or 027 entry.' >&2; exit 1; }
changed=false
[[ $old_umask == 027 ]] || changed=true
for index in 0 1 2; do
  cmp -s "$source_dir/${sources[$index]}" "${targets[$index]}" || changed=true
  [[ $(stat -c '%a:%u:%g' "${targets[$index]}" 2>/dev/null || true) == 644:0:0 ]] || changed=true
done
if [[ $changed == false ]]; then
  echo 'NO CHANGE: M1-08 files and ownership already match.'
  exit 0
fi

backup=$(mktemp -d /var/backups/notes-lynis.XXXXXXXX)
chmod 700 "$backup"
for target in /etc/login.defs "${targets[@]}"; do
  if [[ -e $target ]]; then
    cp -a --parents -- "$target" "$backup/"
  else
    printf '%s\n' "$target" >> "$backup/absent.before"
  fi
done
printf 'Backup: %s\n' "$backup"

# Preserve every other login.defs byte and its mode/ownership.
python3 - <<'PY'
import os
from pathlib import Path
import re
import tempfile

path = Path('/etc/login.defs')
data = path.read_bytes()
replacement, count = re.subn(rb'(?m)^(UMASK[ \t]+)(022|027)([ \t]*(?:#[^\n]*)?)$',
                             lambda match: match[1] + b'027' + match[3], data)
if count != 1:
    raise SystemExit('Expected exactly one plain UMASK entry; no change made.')
if replacement != data:
    info = path.stat()
    fd, temporary = tempfile.mkstemp(prefix='.notes-umask.', dir=path.parent)
    try:
        with os.fdopen(fd, 'wb') as stream:
            os.fchmod(stream.fileno(), info.st_mode & 0o7777)
            os.fchown(stream.fileno(), info.st_uid, info.st_gid)
            stream.write(replacement)
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(temporary, path)
    finally:
        if os.path.exists(temporary):
            os.unlink(temporary)
PY
for index in 0 1 2; do
  install -o root -g root -m 0644 "$source_dir/${sources[$index]}" "${targets[$index]}"
done
test "$(awk '$1=="UMASK" {print $2}' /etc/login.defs)" = 027
for index in 0 1 2; do
  cmp -- "$source_dir/${sources[$index]}" "${targets[$index]}"
  stat -c '%a %U:%G %n' "${targets[$index]}"
done
echo 'APPLIED: validate a fresh PAM login, then repeat Lynis with the same profile.'
