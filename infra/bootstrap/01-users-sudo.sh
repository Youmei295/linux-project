#!/usr/bin/env bash
# M1-02: normalize an existing lab administrator; never set passwords here.
set -euo pipefail
export LC_ALL=C
umask 077

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
usage() {
  cat <<'EOF'
Usage: sudo bash 01-users-sudo.sh --public-key-file FILE [--user admin] [--dry-run]
Requires Ubuntu 22.04, an existing local non-root user with a usable password,
and one plain Ed25519 public key. Preserves unrelated keys and group membership.
Does not create users, set passwords, alter sshd, or configure the firewall.
EOF
}

account='admin'
key_file=
dry_run=false
while (($#)); do
  case "$1" in
    --user|--public-key-file)
      if (($# < 2)) || [[ -z $2 || $2 == --* ]]; then
        die "Missing value for $1"
      fi
      if [[ $1 == --user ]]; then account=$2; else key_file=$2; fi
      shift 2 ;;
    --dry-run) dry_run=true; shift ;;
    -h|--help) usage; exit 0 ;;
    *) die "Unknown argument: $1" ;;
  esac
done
[[ $account =~ ^[a-z_][a-z0-9_-]{0,31}$ && $account != root ]] || die 'Invalid non-root username'
[[ -n $key_file && -f $key_file && ! -L $key_file ]] || die 'A regular public-key file is required'
((EUID == 0)) || die 'Run with sudo inside the Ubuntu guest'
# shellcheck source=/dev/null
source /etc/os-release
[[ $ID == ubuntu && $VERSION_ID == 22.04 ]] || die 'This bootstrap targets Ubuntu 22.04'
for command in awk getent passwd stat readlink ssh-keygen visudo sudo runuser usermod gpasswd flock; do
  command -v "$command" >/dev/null || die "Required command missing: $command"
done
# Serialize this bootstrap, including its rollback.
exec 9>/run/lock/notes-admin-bootstrap.lock
flock -n 9 || die 'Another account bootstrap is running'

entry=$(awk -F: -v user="$account" '$1 == user {print}' /etc/passwd)
[[ -n $entry && $entry != *$'\n'* ]] || die 'Expected one existing local account'
IFS=: read -r _ _ uid gid _ home login_shell <<< "$entry"
uid_min=$(awk '$1 == "UID_MIN" {print $2; exit}' /etc/login.defs)
[[ $uid_min =~ ^[0-9]+$ ]] || die 'Cannot determine normal UID range'
((uid >= uid_min && uid < 65534)) || die 'Target must be a normal non-root user'
[[ $login_shell == /bin/bash || $login_shell == /bin/sh ]] || die 'Expected an interactive login shell'
[[ $(passwd -S "$account" | awk '{print $2}') == P ]] || die 'Account needs an existing usable local password'
getent group sudo >/dev/null || die 'The sudo group must already exist'
[[ $home == /home/* && -d $home && ! -L $home && $(readlink -f "$home") == "$home" ]] || die 'Unsafe account home'
[[ $(stat -c %u "$home") == "$uid" ]] || die 'Home must belong to the account'
home_mode=$(stat -c %a "$home")
(( (8#$home_mode & 0022) == 0 )) || die 'Home must not be group/world writable'
ssh_dir=$home/.ssh
authorized=$ssh_dir/authorized_keys
policy=/etc/sudoers.d/99-notes-$account
marker='# Managed by notes-lab M1-02 (01-users-sudo.sh)'
for path in /etc/sudoers /etc/sudoers.d "$ssh_dir" "$authorized" "$policy"; do
  [[ ! -L $path ]] || die "Refusing symlink: $path"
done
[[ -d /etc/sudoers.d && $(stat -c %u /etc/sudoers.d) == 0 ]] || die 'Unsafe sudoers directory'
[[ ! -e $ssh_dir || -d $ssh_dir ]] || die '.ssh must be a directory'
[[ ! -e $authorized || ( -f $authorized && $(stat -c %h "$authorized") == 1 ) ]] || die 'Unsafe authorized_keys file'
if [[ -e $policy ]]; then
  [[ -f $policy && $(stat -c %h "$policy") == 1 ]] || die 'Unsafe managed sudoers path'
  [[ $(head -n 1 "$policy") == "$marker" ]] || die 'Refusing to overwrite an unmanaged sudoers file'
fi
visudo -c >/dev/null || die 'Existing sudoers configuration is invalid'

work=$(mktemp -d /tmp/notes-admin.XXXXXXXX)
changed=false
committed=false
added_group=false
had_ssh=false
had_keys=false
had_policy=false
backup=
cleanup() {
  local result=$?
  trap - EXIT
  if $changed && ! $committed; then
    printf 'Restoring previous account configuration from %s\n' "$backup" >&2
    if $had_keys; then cp -a -- "$backup/authorized_keys" "$authorized"; else rm -f -- "$authorized"; fi
    if $had_policy; then cp -a -- "$backup/sudoers" "$policy"; else rm -f -- "$policy"; fi
    if $had_ssh; then
      chown "$old_ssh_owner" "$ssh_dir"
      chmod "$old_ssh_mode" "$ssh_dir"
    else
      rmdir -- "$ssh_dir" || true
    fi
    if $added_group; then gpasswd -d "$account" sudo >/dev/null; fi
    visudo -c >&2 || true
  fi
  rm -rf -- "$work"
  exit "$result"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# Stage a single plain key; never print its contents.
awk 'NF {sub(/\r$/, ""); print}' "$key_file" > "$work/key.pub"
[[ $(wc -l < "$work/key.pub") == 1 ]] || die 'Supply exactly one public key'
read -r key_type key_blob _ < "$work/key.pub"
[[ $key_type == ssh-ed25519 && $key_blob =~ ^[A-Za-z0-9+/]+={0,2}$ ]] || die 'Expected a plain Ed25519 public key'
ssh-keygen -l -f "$work/key.pub" >/dev/null 2>&1 || die 'Invalid public key'

check_policy() {
  local rules
  if ! rules=$(sudo -l -U "$account" 2>&1); then
    [[ $rules == *"is not allowed to run sudo"* ]] || die 'Unable to inspect effective sudo privileges'
  fi
  # Conservative refusal: do not silently override another administrator's policy.
  if [[ $rules =~ NOPASSWD:|!authenticate|exempt_group|rootpw|targetpw|runaspw ]]; then
    die 'Conflicting sudo authentication policy; resolve it explicitly before retrying'
  fi
}
check_policy
if [[ -e $authorized ]]; then
  cp -- "$authorized" "$work/authorized_keys"
  # Reject a restricted occurrence rather than append a duplicate unrestricted key.
  awk -v blob="$key_blob" '
    /^[[:space:]]*#/ {next}
    {for (i=1; i<=NF; i++) if ($i == blob) {
      if ($1 != "ssh-ed25519" || i != 2) exit 1
      count++
    }}
    END {if (count > 1) exit 1}
  ' "$authorized" || die 'Existing key is restricted or duplicated; review authorized_keys manually'
else
  : > "$work/authorized_keys"
fi
if ! awk -v blob="$key_blob" '$1 == "ssh-ed25519" && $2 == blob {found=1} END {exit !found}' "$work/authorized_keys"; then
  # Ensure separation even if an existing last line lacks a newline.
  [[ ! -s $work/authorized_keys ]] || printf '\n' >> "$work/authorized_keys"
  cat "$work/key.pub" >> "$work/authorized_keys"
fi
printf '%s\n%s ALL=(ALL:ALL) PASSWD: ALL\n' "$marker" "$account" > "$work/sudoers"
chmod 0440 "$work/sudoers"
visudo -cf "$work/sudoers" >/dev/null
if $dry_run; then
  printf 'DRY RUN OK: user=%s uid=%s; key, paths and current sudo policy validated. No account/configuration changes.\n' "$account" "$uid"
  exit 0
fi

backup=$(mktemp -d /var/backups/notes-admin.XXXXXXXX)
if [[ -d $ssh_dir ]]; then
  had_ssh=true
  old_ssh_owner=$(stat -c %u:%g "$ssh_dir")
  old_ssh_mode=$(stat -c %a "$ssh_dir")
fi
if [[ -e $authorized ]]; then had_keys=true; cp -a -- "$authorized" "$backup/authorized_keys"; fi
if [[ -e $policy ]]; then had_policy=true; cp -a -- "$policy" "$backup/sudoers"; fi
changed=true
if ! id -nG "$account" | tr ' ' '\n' | grep -qx sudo; then
  usermod -aG sudo "$account"
  added_group=true
fi
install -d -m 0700 -o "$uid" -g "$gid" "$ssh_dir"
install -m 0600 -o "$uid" -g "$gid" "$work/authorized_keys" "$authorized"
install -m 0440 -o root -g root "$work/sudoers" "$policy"
visudo -c
check_policy
if runuser -u "$account" -- sudo -k -n /usr/bin/true 2> "$work/sudo-negative.err"; then
  die 'Passwordless elevation unexpectedly succeeded'
fi
grep -q 'a password is required' "$work/sudo-negative.err" || die 'Sudo failed for an unexpected reason'
committed=true
printf 'APPLIED: user=%s uid=%s; SSH permissions 700/600; sudo requires authentication.\nBackup: %s\n' "$account" "$uid" "$backup"
printf 'Next: test a new SSH session and password-authenticated sudo before rebooting.\n'
