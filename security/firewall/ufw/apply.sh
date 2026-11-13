#!/usr/bin/env bash
# M1-04: host-only IPv4 service rules, with an explicit SSH confirmation window.
set -Eeuo pipefail
export LC_ALL=C PATH=/usr/sbin:/usr/bin:/sbin:/bin
umask 077
readonly STATE=/var/lib/notes-lab/ufw
ROLE='' MODE=dry-run MODE_SET=0 CHANGING=0
fail() {
    printf 'ERROR: %s\n' "$*" >&2
    if ((CHANGING)); then on_error 1; else exit 1; fi
}
usage() {
    cat <<'EOF'
Usage: sudo bash apply.sh --role lab-svc|lab-bak [ACTION]
  --dry-run  Check prerequisites and print the policy; default, no config writes.
  --apply    Apply once, with an automatic rollback after five minutes.
  --confirm  Keep the policy after independently testing a NEW SSH connection.
  --rollback Restore the pending transaction's saved UFW configuration.
  --help     Show this help.
Do not reboot while a transaction is pending: its systemd timer is transient.
EOF
}
while (($#)); do
    case "$1" in
        --role) (($# >= 2)) || fail '--role needs a value'; ROLE=$2; shift 2 ;;
        --dry-run|--apply|--confirm|--rollback)
            ((MODE_SET == 0)) || fail 'Choose only one action'
            MODE=${1#--}; MODE_SET=1; shift ;;
        --help) usage; exit 0 ;;
        *) fail "Unknown argument: $1" ;;
    esac
done
case "$ROLE" in lab-svc) ADDRESS=192.168.56.10 ;; lab-bak) ADDRESS=192.168.56.11 ;; *) fail 'Specify --role lab-svc or lab-bak' ;; esac
((EUID == 0)) || fail 'Run as root with sudo'
for command in ufw systemd-run systemctl flock ip ss sshd python3 iptables-save ip6tables-save sha256sum stat find cp mv install mktemp readlink sed cut head grep awk hostname chmod chown cat cmp; do
    command -v "$command" >/dev/null || fail "Missing prerequisite: $command (install before running)"
done

# Fixed paths must not be replaceable by an unprivileged user.
safe_dir() {
    [[ -d $1 && ! -L $1 ]] || fail "Expected a real directory: $1"
    [[ $(stat -c %u "$1") == 0 ]] || fail "Directory is not root-owned: $1"
    local mode; mode=$(stat -c %a "$1")
    (( (8#$mode & 0022) == 0 )) || fail "Directory permits non-root writes: $1"
}
safe_file() {
    [[ -f $1 && ! -L $1 ]] || fail "Expected a regular file: $1"
    [[ $(stat -c '%u:%h' "$1") == 0:1 ]] || fail "Unsafe file owner or hard links: $1"
    local mode mask=0077; mode=$(stat -c %a "$1")
    [[ ${2:-} != allow-readable ]] || mask=0022
    (( (8#$mode & mask) == 0 )) || fail "Unsafe state file permissions: $1"
}
for path in / /var /var/lib /etc /etc/default /etc/ufw /run; do safe_dir "$path"; done
for path in /var/lib/notes-lab "$STATE"; do
    if [[ -e $path || -L $path ]]; then safe_dir "$path"; fi
done
[[ -f /etc/default/ufw && ! -L /etc/default/ufw ]] || fail 'Unsafe /etc/default/ufw'
if [[ -e /run/notes-lab-ufw || -L /run/notes-lab-ufw ]]; then
    safe_dir /run/notes-lab-ufw
    [[ $(stat -c %a /run/notes-lab-ufw) == 700 ]] || fail 'Runtime lock directory must have mode 0700'
else
    install -d -m 700 /run/notes-lab-ufw
fi
LOCK=/run/notes-lab-ufw/apply.lock
if [[ -e $LOCK || -L $LOCK ]]; then safe_file "$LOCK"; fi
exec 9>"$LOCK"
if [[ $MODE == rollback ]]; then
    flock -w 60 9 || fail 'Another firewall operation is still running'
else
    flock -n 9 || fail 'Another firewall operation is running'
fi

config_digest() {
    python3 - <<'PY'
import hashlib, os, stat
digest = hashlib.sha256()
paths = ['/etc/default/ufw', '/etc/ufw']
for root, dirs, files in os.walk('/etc/ufw', followlinks=False):
    dirs.sort(); files.sort()
    paths.extend(os.path.join(root, name) for name in dirs + files)
for path in sorted(paths):
    info = os.lstat(path)
    if info.st_uid != 0 or info.st_mode & 0o022 or stat.S_ISLNK(info.st_mode):
        raise SystemExit('Unsafe UFW config ownership/mode/symlink: ' + path)
    digest.update((path + '\0' + str(stat.S_IMODE(info.st_mode)) + ':' +
                   str(info.st_uid) + ':' + str(info.st_gid) + '\0').encode())
    if stat.S_ISREG(info.st_mode):
        with open(path, 'rb') as stream:
            digest.update(stream.read())
    elif not stat.S_ISDIR(info.st_mode):
        raise SystemExit('Unexpected UFW config file type: ' + path)
    digest.update(b'\0')
print(digest.hexdigest())
PY
}
runtime_digest() {
    { iptables-save; ip6tables-save; } | sed -E '/^#/d; s/\[[0-9]+:[0-9]+\]/[0:0]/g' | sha256sum | cut -d ' ' -f 1
}
active() {
    local status
    status=$(ufw status) || fail 'Could not read UFW active state'
    case ${status%%$'\n'*} in
        'Status: active') return 0 ;;
        'Status: inactive') return 1 ;;
        *) fail 'Unrecognized UFW active state' ;;
    esac
}
load_state() {
    safe_file "$1"
    local -a record; mapfile -t record < "$1"
    ((${#record[@]} == 3)) || fail 'Invalid transaction metadata'
    [[ ${record[0]} =~ ^backup\.[A-Za-z0-9]{8}$ && ${record[1]} == "$ROLE" && ${record[2]} =~ ^notes-lab-ufw-rollback-[A-Za-z0-9]+$ ]] || fail 'Invalid transaction identity'
    BACKUP=$STATE/${record[0]}; UNIT=${record[2]}
    safe_dir "$BACKUP"; safe_dir "$BACKUP/etc-ufw"
    for path in old-active before.digest rollback.sh; do safe_file "$BACKUP/$path"; done
    safe_file "$BACKUP/default-ufw" allow-readable
    [[ $(cat "$BACKUP/old-active") =~ ^(active|inactive)$ ]] || fail 'Invalid saved active state'
}
restore_pending() {
    load_state "$STATE/pending"
    printf 'Restoring UFW from %s\n' "$BACKUP"
    ufw --force disable
    # Retain both the original snapshot and the rejected configuration.
    local restore_dir rejected
    restore_dir=$(mktemp -d /etc/ufw-restore.XXXXXXXX)
    cp -a "$BACKUP/etc-ufw/." "$restore_dir/"
    chmod --reference="$BACKUP/etc-ufw" "$restore_dir"
    chown --reference="$BACKUP/etc-ufw" "$restore_dir"
    rejected=$(mktemp -d "$BACKUP/rejected.XXXXXXXX")
    mv /etc/ufw "$rejected/etc-ufw"
    mv "$restore_dir" /etc/ufw
    cp -a /etc/default/ufw "$rejected/default-ufw"
    cp -a "$BACKUP/default-ufw" /etc/default/ufw
    if [[ $(cat "$BACKUP/old-active") == active ]]; then ufw --force enable; fi
    [[ $(config_digest) == "$(cat "$BACKUP/before.digest")" ]] || fail 'Restored configuration digest mismatch; inspect retained backup'
    if [[ $(cat "$BACKUP/old-active") == active ]]; then active || fail 'Could not restore active firewall'; else ! active || fail 'Could not restore inactive firewall'; fi
    mv "$STATE/pending" "$BACKUP/rolled-back"
    systemctl stop "$UNIT.timer" 2>/dev/null || true
    printf 'ROLLBACK COMPLETE: previous configuration and active state restored. Backup: %s\n' "$BACKUP"
}
on_error() {
    local code=${1:-$?}
    trap - ERR INT TERM
    if ((CHANGING)); then
        printf 'Apply/confirmation failed; attempting immediate rollback.\n' >&2
        # A separate shell retains errexit inside the recovery operation.
        flock -u 9
        /bin/bash "$BACKUP/rollback.sh" --role "$ROLE" --rollback ||
            printf 'Recovery failed. Use the VM console and inspect %s; the timer remains armed.\n' "$BACKUP" >&2
    fi
    exit "$code"
}

if [[ $MODE == rollback ]]; then restore_pending; exit 0; fi
if ! grep -Fxq 'ID=ubuntu' /etc/os-release || ! grep -Fxq 'VERSION_ID="22.04"' /etc/os-release; then fail 'Requires Ubuntu 22.04'; fi
[[ $(hostname -s) == "$ROLE" ]] || fail "Hostname does not match $ROLE"
[[ $(ip -o -4 addr show dev enp0s8 | awk '{print $4}') == "$ADDRESS/24" ]] || fail 'Unexpected enp0s8 IPv4 address/prefix'
[[ $(sshd -T | awk '$1 == "port" {print $2}') == 2222 ]] || fail 'SSH must already be configured only on port 2222'
ss -H -lnt | awk -v target="$ADDRESS:2222" '$4 == "0.0.0.0:2222" || $4 == "*:2222" || $4 == target {found=1} END {exit !found}' || fail 'No IPv4 SSH listener on port 2222'
BEFORE_DIGEST=$(config_digest)
if [[ -e $STATE/managed || -L $STATE/managed ]]; then
    [[ ! -e $STATE/pending && ! -L $STATE/pending ]] || fail 'Both managed and pending markers exist; inspect manually'
    load_state "$STATE/managed"
    safe_file "$BACKUP/after.digest"; safe_file "$BACKUP/runtime.digest"
    CURRENT_RUNTIME=$(runtime_digest)
    [[ $(cat "$BACKUP/after.digest") == "$BEFORE_DIGEST" && $(cat "$BACKUP/runtime.digest") == "$CURRENT_RUNTIME" ]] || fail 'Managed firewall changed externally; inspect before proceeding'
    active || fail 'Managed firewall is no longer active'
    [[ $MODE != confirm ]] || fail 'No transaction is pending'
    printf 'NO CHANGE: managed %s firewall configuration and running rules match.\n' "$ROLE"
    exit 0
fi
if [[ $MODE == confirm ]]; then
    load_state "$STATE/pending"
    safe_file "$BACKUP/after.digest"; safe_file "$BACKUP/runtime.digest"
    CURRENT_RUNTIME=$(runtime_digest)
    [[ $BEFORE_DIGEST == "$(cat "$BACKUP/after.digest")" && $CURRENT_RUNTIME == "$(cat "$BACKUP/runtime.digest")" ]] || fail 'Pending firewall changed; do not confirm'
    active || fail 'Pending firewall is inactive'
    CHANGING=1
    trap on_error ERR
    trap 'on_error 130' INT
    trap 'on_error 143' TERM
    cp -p "$STATE/pending" "$BACKUP/confirmed"
    systemctl stop "$UNIT.timer"
    # An unfired transient timer's service may already have been garbage-collected.
    # If it did fire, stop the service while our lock excludes its rollback.
    SERVICE_LOAD=$(systemctl show --property=LoadState --value "$UNIT.service")
    if [[ $SERVICE_LOAD != not-found ]]; then systemctl stop "$UNIT.service"; fi
    # Same-filesystem rename commits the state in one step; errors before this
    # leave a usable pending marker for the immediate rollback handler.
    mv "$STATE/pending" "$STATE/managed"
    CHANGING=0
    trap - ERR INT TERM
    printf 'CONFIRMED: rollback timer stopped. Saved original configuration: %s\n' "$BACKUP"
    exit 0
fi
[[ ! -e $STATE/pending && ! -L $STATE/pending ]] || fail 'A transaction is pending; use --confirm or --rollback'
! active || fail 'Refusing an unmanaged active UFW firewall'
for template in before.rules before6.rules after.rules after6.rules before.init after.init; do
    VENDOR=/usr/share/ufw/$template
    [[ $template != *.rules ]] || VENDOR=/usr/share/ufw/iptables/$template
    if [[ -f $VENDOR && ! -L $VENDOR ]]; then
        cmp -s "$VENDOR" "/etc/ufw/$template" || fail "Modified UFW base template: $template"
    elif [[ -e /etc/ufw/$template || -L /etc/ufw/$template || $template == *.rules ]]; then
        fail "Cannot verify UFW base template: $template"
    fi
done
for rules in /etc/ufw/user.rules /etc/ufw/user6.rules; do
    [[ -f $rules && ! -L $rules ]] || fail "Missing/unsafe packaged rules: $rules"
    python3 - "$rules" <<'PY'
import sys
from pathlib import Path
allowed = {
    '-A ufw-user-limit -m limit --limit 3/minute -j LOG --log-prefix "[UFW LIMIT BLOCK] "',
    '-A ufw-user-limit -j REJECT',
    '-A ufw-user-limit-accept -j ACCEPT',
}
for line in Path(sys.argv[1]).read_text().splitlines():
    line = line.strip()
    if line.startswith('### tuple ###') or (line.startswith('-') and line not in allowed):
        raise SystemExit('Existing non-vendor user rules: ' + sys.argv[1])
PY
done
printf '%s\n' "PLAN $ROLE: deny incoming/routed, allow outgoing, logging low, IPv6=yes." \
    "ALLOW enp0s8 IPv4 TCP 192.168.56.1 -> $ADDRESS:2222 (admin)."
if [[ $ROLE == lab-svc ]]; then
    printf 'ALLOW enp0s8 IPv4 TCP 192.168.56.0/24 -> %s:80,443 (web).\n' "$ADDRESS"
else
    printf 'ALLOW enp0s8 IPv4 TCP 192.168.56.10 -> %s:2222 (backup transport).\n' "$ADDRESS"
fi
[[ $MODE == apply ]] || { printf 'DRY RUN: no firewall/configuration/state changes.\n'; exit 0; }

[[ -d /var/lib/notes-lab ]] || install -d -m 700 /var/lib/notes-lab
install -d -m 700 "$STATE"
BACKUP=$(mktemp -d "$STATE/backup.XXXXXXXX")
cp -a /etc/ufw "$BACKUP/etc-ufw"
cp -a /etc/default/ufw "$BACKUP/default-ufw"
printf 'inactive\n' > "$BACKUP/old-active"
printf '%s\n' "$BEFORE_DIGEST" > "$BACKUP/before.digest"
install -m 700 "$(readlink -f "$0")" "$BACKUP/rollback.sh"
UNIT=notes-lab-ufw-rollback-${BACKUP##*.}
printf '%s\n%s\n%s\n' "${BACKUP##*/}" "$ROLE" "$UNIT" > "$STATE/pending"
CHANGING=1
trap on_error ERR
trap 'on_error 130' INT
trap 'on_error 143' TERM
systemd-run --unit "$UNIT" --on-active=5m --timer-property=AccuracySec=1s \
    /bin/bash "$BACKUP/rollback.sh" --role "$ROLE" --rollback
systemctl is-active --quiet "$UNIT.timer"
python3 - <<'PY'
from pathlib import Path
path = Path('/etc/default/ufw')
lines = path.read_text().splitlines()
indices = [i for i, line in enumerate(lines) if line.startswith('IPV6=')]
if len(indices) != 1:
    raise SystemExit('Expected exactly one IPV6= setting')
lines[indices[0]] = 'IPV6=yes'
path.write_text('\n'.join(lines) + '\n')
PY
ufw default deny incoming
ufw default deny routed
ufw default allow outgoing
ufw logging low
ufw allow in on enp0s8 proto tcp from 192.168.56.1 to "$ADDRESS" port 2222 comment 'M1 admin SSH'
if [[ $ROLE == lab-svc ]]; then
    for port in 80 443; do
        ufw allow in on enp0s8 proto tcp from 192.168.56.0/24 to "$ADDRESS" port "$port" comment 'M1 web LAN'
    done
else
    ufw allow in on enp0s8 proto tcp from 192.168.56.10 to "$ADDRESS" port 2222 comment 'M1 backup SSH'
fi
ufw --force enable
active
config_digest > "$BACKUP/after.digest"
runtime_digest > "$BACKUP/runtime.digest"
CHANGING=0
trap - ERR INT TERM
ufw status verbose
printf '\nPENDING: automatic rollback in five minutes. Keep VM console access.\n'
printf 'From a NEW SSH session, test connectivity, then run:\n  sudo bash %s --role %s --confirm\n' "$BACKUP/rollback.sh" "$ROLE"
printf 'Manual recovery:\n  sudo bash %s --role %s --rollback\nBackup: %s\nTimer: %s.timer\n' "$BACKUP/rollback.sh" "$ROLE" "$BACKUP" "$UNIT"
