#!/usr/bin/env bash
# Reset identities only on the new lab-bak clone, after 00-base.sh --no-apply.
# https://docs.cloud-init.io/en/latest/reference/cli.html
# https://www.freedesktop.org/software/systemd/man/latest/machine-id.html
set -Eeuo pipefail
report_error() {
    printf 'ERROR: clone identity reset failed at line %s (exit %s). Do not start lab-svc until the clone is repaired.\n' "$1" "$2" >&2
    exit "$2"
}
trap 'report_error "$LINENO" "$?"' ERR
umask 077

usage() {
    cat <<'EOF'
Usage: sudo bash 03-clone-identity.sh --hostname lab-bak --yes

  --hostname lab-bak  Required; no other destination is supported
  --yes              Required acknowledgment that this is the new backup clone
  -h, --help         Show this help without changing anything

Run only inside the new Ubuntu 22.04 lab-bak clone while lab-svc is powered off.
First finish cloud-init, then prepare hostname and networking with:
  00-base.sh --hostname lab-bak --replace-installer-network --no-apply
Verify that merged Netplan contains only 192.168.56.11/24 for the host-only NIC.

This script resets cloud-init cache/seed, SSH host keys, and machine IDs. It
preserves accounts, passwords, authorized_keys, SSH configuration and Netplan.
It does not apply networking, restart SSH or reboot. Reboot immediately after
success; do not start lab-svc until lab-bak has booted with its separate IP.
EOF
}

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

vm_name=''
confirmed=false
while (( $# > 0 )); do
    case "$1" in
        --hostname)
            [[ $# -ge 2 && -n "$2" ]] || die '--hostname requires a value'
            vm_name="$2"; shift 2 ;;
        --yes) confirmed=true; shift ;;
        -h|--help) usage; exit 0 ;;
        *) die "Unknown argument: $1 (see --help)" ;;
    esac
done

[[ "$vm_name" == lab-bak ]] || die '--hostname must explicitly be lab-bak'
"$confirmed" || die '--yes is required for the new backup clone'
(( EUID == 0 )) || die 'Run as root inside the Ubuntu clone'
[[ -r /etc/os-release ]] || die 'Cannot identify the guest operating system'
# shellcheck source=/dev/null
source /etc/os-release
[[ "${ID:-}" == ubuntu && "${VERSION_ID:-}" == 22.04 ]] \
    || die 'This script supports Ubuntu 22.04 only'
[[ -r /etc/hostname && "$(< /etc/hostname)" == lab-bak ]] \
    || die 'Prepare /etc/hostname as lab-bak with 00-base.sh --no-apply first'

marker=/var/lib/notes-lab/clone-identity-reset
[[ ! -e "$marker" ]] || die 'Clone identity reset was already completed; reboot and verify instead'
for required in cloud-init ssh-keygen sshd install mktemp; do
    command -v "$required" >/dev/null || die "Required command missing: $required"
done
[[ -s /home/admin/.ssh/authorized_keys ]] || die 'The existing admin authorized_keys is missing'
[[ -d /etc/ssh && -d /var/lib/dbus ]] || die 'Expected SSH and D-Bus directories are missing'
[[ -f /etc/machine-id && ! -L /etc/machine-id ]] \
    || die 'Expected /etc/machine-id to be a regular file'
[[ ! -d /var/lib/dbus/machine-id ]] || die 'Unexpected D-Bus machine-id directory'
[[ ! -e /etc/cloud/cloud-init.disabled ]] || die 'cloud-init is disabled; inspect the clone first'

# Do not erase a first-boot run that is still installing/configuring the guest.
cloud_state=$(LC_ALL=C cloud-init status)
[[ "$cloud_state" == 'status: done' ]] \
    || die 'cloud-init is not done; run cloud-init status --wait and inspect errors first'
cloud_clean_help=$(cloud-init clean --help)
[[ "$cloud_clean_help" == *'--seed'* ]] || die 'cloud-init clean does not support --seed'
sshd -t

staging_dir=$(mktemp -d)
trap 'rm -rf -- "$staging_dir"' EXIT
install -d -m 0700 "$staging_dir/etc/ssh"
ssh-keygen -A -f "$staging_dir" >/dev/null
host_key_types=(rsa ecdsa ed25519)
host_key_args=()
for key_type in "${host_key_types[@]}"; do
    key_path="$staging_dir/etc/ssh/ssh_host_${key_type}_key"
    [[ -s "$key_path" && -s "$key_path.pub" ]] || die "Failed to generate $key_type host key"
    ssh-keygen -y -f "$key_path" >/dev/null
    host_key_args+=(-h "$key_path")
done
sshd -t "${host_key_args[@]}"

instance_suffix=$(< /proc/sys/kernel/random/uuid)
[[ "$instance_suffix" =~ ^[0-9a-f-]{36}$ ]] || die 'Could not generate a unique instance ID'
printf 'instance-id: notes-lab-bak-%s\nlocal-hostname: lab-bak\n' \
    "$instance_suffix" > "$staging_dir/meta-data"
cat > "$staging_dir/user-data" <<'EOF'
#cloud-config
preserve_hostname: true
manage_etc_hosts: false
users: []
ssh_deletekeys: false
ssh_pwauth: false
timezone: Asia/Ho_Chi_Minh
EOF
cat > "$staging_dir/clone.cfg" <<'EOF'
# Accounts, hostname, networking and SSH are already configured in this clone.
datasource_list: [NoCloud, None]
preserve_hostname: true
network: {config: disabled}
EOF

# No --configs option: keep installed network and sshd configuration intact.
cloud-init clean --logs --seed
install -d -m 0700 /var/lib/cloud/seed/nocloud
install -m 0600 "$staging_dir/meta-data" /var/lib/cloud/seed/nocloud/meta-data
install -m 0600 "$staging_dir/user-data" /var/lib/cloud/seed/nocloud/user-data
install -m 0644 "$staging_dir/clone.cfg" /etc/cloud/cloud.cfg.d/zz-notes-clone.cfg
for key_type in "${host_key_types[@]}"; do
    key_path="$staging_dir/etc/ssh/ssh_host_${key_type}_key"
    install -m 0600 "$key_path" "/etc/ssh/ssh_host_${key_type}_key"
    install -m 0644 "$key_path.pub" "/etc/ssh/ssh_host_${key_type}_key.pub"
done
sshd -t
printf 'New cloud-init instance ID: notes-lab-bak-%s\n' "$instance_suffix"
printf 'New SSH host fingerprint (verify again after reboot):\n'
ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub

install -d -m 0700 /var/lib/notes-lab
printf 'lab-bak identity reset; reboot required\n' > "$marker"
# Do not run systemd-machine-id-setup here: it can reuse the live cached ID.
# An empty file lets the next boot generate an ID without first-boot presets.
ln -sfn /etc/machine-id /var/lib/dbus/machine-id
: > /etc/machine-id
sync
printf 'Identity reset complete. Reboot immediately: sudo systemctl reboot\n'
printf 'After boot, verify lab-bak at 192.168.56.11:2222 before starting lab-svc.\n'
