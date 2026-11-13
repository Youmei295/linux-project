#!/usr/bin/env bash
# M1-05: validate the complete Ubuntu SSH configuration before changing one file.
set -Eeuo pipefail
umask 077
export LC_ALL=C
export PATH=/usr/sbin:/usr/bin:/sbin:/bin

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
usage() {
  echo 'Usage: apply.sh --role lab-svc|lab-bak [--config-file PATH] [--dry-run|--apply|--confirm|--rollback]'
  echo 'Default: --dry-run. Confirm only after testing a fresh admin SSH connection.'
}
role='' mode=dry-run chosen=0
source_config="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/sshd_config.d/99-hardening.conf"
while (($#)); do
  case "$1" in
    --role|--config-file)
      (($# >= 2)) || die "Missing value for $1"
      if [[ $1 == --role ]]; then role=$2; else source_config=$2; fi
      shift 2 ;;
    --dry-run|--apply|--confirm|--rollback)
      ((chosen == 0)) || die 'Choose one operation'
      mode=${1#--}; chosen=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) usage >&2; die "Unknown argument: $1" ;;
  esac
done
[[ $EUID == 0 ]] || die 'Run as root through sudo'
case "$role" in lab-svc) address=192.168.56.10 ;; lab-bak) address=192.168.56.11 ;; *) die 'Invalid --role' ;; esac
[[ $(hostname -s) == "$role" ]] || die 'Hostname does not match --role'
# shellcheck disable=SC1091
. /etc/os-release
[[ $ID == ubuntu && $VERSION_ID == 22.04 ]] || die 'Requires Ubuntu 22.04'
for command in sshd systemctl systemd-run sha256sum flock ip awk install mktemp; do
  command -v "$command" >/dev/null || die "Missing command: $command"
done
ip -4 -o addr show dev enp0s8 | awk '{print $4}' | grep -Fxq "$address/24" || die 'Host-only IP does not match --role'

state=/var/lib/notes-lab/ssh
target=/etc/ssh/sshd_config.d/99-hardening.conf
main=/etc/ssh/sshd_config
fragments=/etc/ssh/sshd_config.d
lockdir=/run/notes-ssh-bootstrap
safe_dir() {
  [[ -d $1 && ! -L $1 && $(stat -c %u "$1") == 0 ]] || die "Unsafe root directory: $1"
  [[ $(stat -c %a "$1") =~ ^[0-7]*[0145][0145]$ ]] || die "Directory is writable by another user: $1"
}
state_file() {
  [[ -f $1 && ! -L $1 && $(stat -c %u:%a:%h "$1") == 0:600:1 ]] || die "Unsafe state file: $1"
}
safe_dir /run
if [[ -e $lockdir || -L $lockdir ]]; then
  safe_dir "$lockdir"
  [[ $(stat -c %a "$lockdir") == 700 ]] || die 'Lock directory must be mode700'
fi
install -d -o root -g root -m 700 "$lockdir"
if [[ -e $lockdir/lock || -L $lockdir/lock ]]; then state_file "$lockdir/lock"; fi
exec 9>"$lockdir/lock"
flock -w 45 9 || die 'Another SSH operation is running'
scratch=$(mktemp -d "$lockdir/check.XXXXXX")
write_started=0 temporary_target=''
cleanup() {
  local result=$?
  trap - EXIT INT TERM
  if ((result != 0 && write_started == 1)) && [[ -f $state/pending ]]; then
    echo 'Deployment failed; attempting immediate rollback' >&2
    flock -u 9
    /bin/bash "$backup/apply.sh" --role "$role" --rollback || echo 'Immediate rollback failed; inspect backup and fallback timer' >&2
  fi
  [[ -z $temporary_target ]] || rm -f -- "$temporary_target"
  rm -rf -- "$scratch"
  exit "$result"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

safe_file() {
  [[ -f $1 && ! -L $1 && $(stat -c %u "$1") == 0 ]] || die "Unsafe root configuration: $1"
  [[ $(stat -c %a "$1") =~ ^[0-7]*[0145][0145]$ ]] || die "Configuration is writable by another user: $1"
}
hash() { sha256sum "$1" | awk '{print $1}'; }
config_digest() {
  sha256sum "$main"
  local file
  for file in "$fragments"/*.conf; do
    [[ -e $file ]] || continue
    [[ $file == "$target" ]] || sha256sum "$file"
  done
}
check_layout() {
  safe_dir /etc/ssh
  safe_dir "$fragments"
  safe_file "$main"
  awk 'tolower($1)=="include" {n++; if (NF!=2 || $2!="/etc/ssh/sshd_config.d/*.conf") bad=1}
       END {exit (n!=1 || bad)}' "$main" || die 'Requires exactly one standard Ubuntu Include; inspect custom Includes manually'
  local file
  for file in "$fragments"/*.conf; do
    [[ -e $file ]] || continue
    safe_file "$file"
    awk 'tolower($1)=="include" {bad=1} END {exit bad}' "$file" || die "Nested Include is unsupported: $file"
  done
}
check_policy() {
  local config=$1 context output key value expected actual
  local contexts=('global' "user=admin,host=$role,addr=192.168.56.1,laddr=$address,lport=2222"
    "user=root,host=$role,addr=192.168.56.1,laddr=$address,lport=2222"
    "user=backup,host=$role,addr=192.168.56.1,laddr=$address,lport=2222"
    "user=backup,host=$role,addr=192.168.56.10,laddr=$address,lport=2222")
  for context in "${contexts[@]}"; do
    if [[ $context == global ]]; then output=$(sshd -T -f "$config")
    else output=$(sshd -T -f "$config" -C "$context"); fi
    expected='port 2222
permitrootlogin no
passwordauthentication no
pubkeyauthentication yes
authenticationmethods publickey
kbdinteractiveauthentication no
permitemptypasswords no
maxauthtries 3
logingracetime 30
strictmodes yes
usepam yes
x11forwarding no
allowagentforwarding no
loglevel VERBOSE'
    while read -r key value; do
      actual=$(awk -v key="$key" '$1==key {$1=""; sub(/^ /, ""); print}' <<<"$output")
      [[ $actual == "$value" ]] || die "Effective $key is '$actual', expected '$value' ($context)"
    done <<<"$expected"
  done
}
stage_config() {
  local replacement=$1 file
  rm -rf -- "$scratch/fragments"
  mkdir -p "$scratch/fragments"
  for file in "$fragments"/*.conf; do
    [[ -e $file ]] || continue
    [[ $file == "$target" ]] || cp -p -- "$file" "$scratch/fragments/"
  done
  if [[ $replacement != absent ]]; then
    install -m 600 -- "$replacement" "$scratch/fragments/99-hardening.conf"
  fi
  awk -v path="$scratch/fragments/*.conf" 'tolower($1)=="include" {$0="Include " path} {print}' "$main" >"$scratch/sshd_config"
  sshd -t -f "$scratch/sshd_config"
}
require_state() {
  safe_dir /var/lib
  safe_dir /var/lib/notes-lab
  [[ -d $state && ! -L $state && $(stat -c %u:%a "$state") == 0:700 ]] || die 'Missing or unsafe SSH state directory'
}
load_transaction() {
  local pointer=$1
  require_state
  state_file "$state/$pointer"
  transaction=$(cat "$state/$pointer")
  [[ $transaction =~ ^[0-9]{8}T[0-9]{6}Z-[0-9]+$ ]] || die 'Invalid pending transaction'
  backup="$state/$transaction"
  [[ -d $backup && ! -L $backup && $(stat -c %u:%a "$backup") == 0:700 ]] || die 'Missing or unsafe transaction backup'
  state_file "$backup/new.sha256"
  state_file "$backup/old.sha256"
  state_file "$backup/other.sha256"
  unit="notes-ssh-rollback-$transaction"
}
cancel_timer() {
  systemctl stop "$unit.timer"
  # An untriggered transient service may already have been garbage-collected.
  if [[ $(systemctl show "$unit.service" -p LoadState --value) != not-found ]]; then
    systemctl stop "$unit.service"
  fi
}
rollback() {
  load_transaction pending
  check_layout
  local current=absent replacement=absent
  [[ ! -e $target ]] || current=$(hash "$target")
  [[ $current == "$(cat "$backup/new.sha256")" || $current == "$(cat "$backup/old.sha256")" ]] || die '99-hardening.conf changed externally; refusing to overwrite it'
  [[ ! -f $backup/99-hardening.conf ]] || replacement="$backup/99-hardening.conf"
  stage_config "$replacement"
  if [[ $replacement == absent ]]; then rm -f -- "$target"
  else install -o root -g root -m 644 -- "$replacement" "$target"; fi
  sshd -t
  systemctl reload ssh.service
  # Do not stop the rollback service from inside itself.
  systemctl stop "$unit.timer"
  rm -- "$state/pending"
  printf 'ROLLED BACK: previous SSH fragment restored; backup retained at %s\n' "$backup"
}

if [[ $mode == rollback ]]; then rollback; exit 0; fi
check_layout
systemctl is-active --quiet ssh.service || die 'ssh.service must already be active'
if systemctl is-active --quiet ssh.socket; then die 'ssh.socket activation is unsupported'; fi
if [[ $mode == confirm ]]; then
  load_transaction pending
  [[ -f $target && $(hash "$target") == "$(cat "$backup/new.sha256")" ]] || die 'Pending SSH fragment drifted'
  config_digest >"$scratch/other.sha256"
  cmp -s "$scratch/other.sha256" "$backup/other.sha256" || die 'Other SSH configurations changed during deployment'
  sshd -t
  check_policy "$main"
  [[ ! -e $state/managed && ! -L $state/managed ]] || die 'A managed transaction already exists'
  write_started=1
  cancel_timer
  mv -T -- "$state/pending" "$state/managed"
  echo 'CONFIRMED: SSH configuration managed; automatic rollback cancelled'
  exit 0
fi

[[ -f $source_config && ! -L $source_config ]] || die 'Missing or symlinked --config-file'
install -m 600 -- "$source_config" "$scratch/requested.conf"
awk 'tolower($1)=="include" {bad=1} END {exit bad}' "$scratch/requested.conf" || die 'Policy fragment must not contain Include'
[[ ! -e $state/pending && ! -L $state/pending ]] || die 'Confirm or roll back the pending deployment first'
requested_hash=$(hash "$scratch/requested.conf")
if [[ -e $state/managed || -L $state/managed ]]; then
  load_transaction managed
  [[ -f $target && $(hash "$target") == "$(cat "$backup/new.sha256")" ]] || die 'Managed SSH fragment drifted; inspect manually'
  [[ $requested_hash == "$(cat "$backup/new.sha256")" ]] || die 'Requested policy differs from the managed policy; inspect manually'
  sshd -t
  check_policy "$main"
  echo 'UNCHANGED: managed SSH configuration still matches the validated policy'
  exit 0
fi
[[ ! -e $target && ! -L $target ]] || die 'Unmanaged 99-hardening.conf exists; inspect manually'
stage_config "$scratch/requested.conf"
check_policy "$scratch/sshd_config"
echo "PASS: staged SSH syntax and effective policy for $role (global, admin, root, backup)"
if [[ $mode == dry-run ]]; then
  echo 'DRY RUN: no SSH files, service state, or rollback timers changed'
  exit 0
fi

safe_dir /var/lib
for directory in /var/lib/notes-lab "$state"; do
  if [[ -e $directory || -L $directory ]]; then safe_dir "$directory"; fi
done
install -d -o root -g root -m 700 "$state"
require_state
transaction="$(date -u +%Y%m%dT%H%M%SZ)-$$"
backup="$state/$transaction"
mkdir -m 700 "$backup"
printf '%s\n' absent >"$backup/old.sha256"
printf '%s\n' "$requested_hash" >"$backup/new.sha256"
config_digest >"$backup/other.sha256"
install -o root -g root -m 700 -- "${BASH_SOURCE[0]}" "$backup/apply.sh"
printf '%s\n' "$transaction" >"$state/pending"
unit="notes-ssh-rollback-$transaction"
if ! systemd-run --quiet --unit="$unit" --on-active=5m --timer-property=AccuracySec=1s \
  /bin/bash "$backup/apply.sh" --role "$role" --rollback; then
  rm -- "$state/pending"
  die 'Could not arm rollback timer; SSH configuration was not changed'
fi
write_started=1
temporary_target=$(mktemp "$fragments/.notes-ssh.XXXXXX")
install -o root -g root -m 644 -- "$scratch/requested.conf" "$temporary_target"
[[ ! -e $target && ! -L $target ]] || die 'SSH target appeared during deployment'
mv -T -- "$temporary_target" "$target"
temporary_target=''
sshd -t
check_policy "$main"
systemctl reload ssh.service
systemctl is-active --quiet ssh.service || die 'SSH reload failed; rollback timer remains armed'
printf 'APPLIED: open a NEW admin SSH connection on port 2222, test it, then run --role %s --confirm within 5 minutes.\n' "$role"
printf 'Rollback timer: %s.timer; root-only backup: %s\n' "$unit" "$backup"
