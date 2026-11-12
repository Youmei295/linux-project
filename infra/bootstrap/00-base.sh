#!/usr/bin/env bash
# M1-01: hostname and NAT + host-only networking for the two Ubuntu lab VMs.
# Run inside the guest; this script does not create VMs or configure SSH/users.
set -euo pipefail
trap 'printf "ERROR: bootstrap failed at line %s (exit %s)\n" "$LINENO" "$?" >&2' ERR
umask 077

usage() {
    cat <<'EOF'
Usage: sudo bash 00-base.sh --hostname lab-svc|lab-bak [options]

  --hostname NAME             Required: lab-svc (.10) or lab-bak (.11)
  --nat-interface NAME        DHCP interface (default: enp0s3)
  --host-only-interface NAME  Static lab interface (default: enp0s8)
  --replace-installer-network Replace only installer/cloud-init Netplan files
  --no-apply                 Prepare files in the installer/chroot; reboot to apply
  --dry-run                  Print intended configuration without writing anything
  -h, --help                 Show this help

Ubuntu 22.04 only. Normal mode requires root and both interfaces to exist.
Use the VM console when applying networking. Existing Netplan files are kept;
review them first if this is not a fresh VM (alternate interface IDs or static
addresses can merge with these settings). On a fresh installer VM or its clone,
--replace-installer-network explicitly replaces /etc/netplan/00-installer-config.yaml
and /etc/netplan/50-cloud-init.yaml after validating the resulting configuration.
Inspect those files first: this option also removes any manual edits in them.
Other Netplan files are untouched.
Replaced managed files are backed up under /var/backups/notes-bootstrap/.
SSH settings and users are unchanged.
EOF
}

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
require_value() { [[ $# -ge 2 && -n "$2" ]] || die "$1 requires a value"; }

vm_name=''
nat_interface='enp0s3'
host_only_interface='enp0s8'
apply_network=true
dry_run=false
replace_installer_network=false
installer_netplans=(/etc/netplan/00-installer-config.yaml /etc/netplan/50-cloud-init.yaml)
while (( $# > 0 )); do
    case "$1" in
        --hostname)
            require_value "$@"; vm_name="$2"; shift 2 ;;
        --nat-interface)
            require_value "$@"; nat_interface="$2"; shift 2 ;;
        --host-only-interface)
            require_value "$@"; host_only_interface="$2"; shift 2 ;;
        --replace-installer-network) replace_installer_network=true; shift ;;
        --no-apply) apply_network=false; shift ;;
        --dry-run) dry_run=true; shift ;;
        -h|--help) usage; exit 0 ;;
        *) die "Unknown argument: $1 (see --help)" ;;
    esac
done

case "$vm_name" in
    lab-svc) lab_ip='192.168.56.10' ;;
    lab-bak) lab_ip='192.168.56.11' ;;
    *) die '--hostname must be lab-svc or lab-bak' ;;
esac
for interface in "$nat_interface" "$host_only_interface"; do
    [[ "$interface" =~ ^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,14}$ ]] \
        || die "Invalid interface name: $interface"
done
[[ "$nat_interface" != "$host_only_interface" ]] \
    || die 'NAT and host-only interfaces must differ'

render_netplan() {
    cat <<EOF
# Managed by infra/bootstrap/00-base.sh for ${vm_name}.
# NAT is the only source of a default route and DNS.
network:
  version: 2
  renderer: networkd
  ethernets:
    "${nat_interface}":
      dhcp4: true
      dhcp6: false
      dhcp4-overrides:
        route-metric: 100
    "${host_only_interface}":
      dhcp4: false
      dhcp6: false
      accept-ra: false
      addresses: [${lab_ip}/24]
      optional: true
EOF
}

render_cloud_config() {
    cat <<'EOF'
# The lab bootstrap owns hostname and networking after installation.
preserve_hostname: true
network: {config: disabled}
EOF
}

if "$dry_run"; then
    printf 'Hostname: %s\nNetplan destination: /etc/netplan/99-notes-lab.yaml\n' "$vm_name"
    render_netplan
    printf '\n/etc/hosts managed entries:\n192.168.56.10 lab-svc app.lab status.lab\n192.168.56.11 lab-bak\n'
    printf '\n/etc/cloud/cloud.cfg.d/99-notes-lab.cfg:\n'
    render_cloud_config
    if "$replace_installer_network"; then
        printf '\nBack up and remove installer file if present: %s\n' "${installer_netplans[@]}"
    fi
    printf '\nApply networking now: %s\n' "$apply_network"
    exit 0
fi

(( EUID == 0 )) || die 'Run as root inside the Ubuntu guest'
[[ -r /etc/os-release ]] || die 'Cannot identify guest operating system'
# shellcheck source=/dev/null
source /etc/os-release
[[ "${ID:-}" == ubuntu && "${VERSION_ID:-}" == 22.04 ]] \
    || die 'This bootstrap supports Ubuntu 22.04 only'
command -v netplan >/dev/null || die 'netplan is required in the guest'
if "$replace_installer_network"; then
    for installer_netplan in "${installer_netplans[@]}"; do
        [[ ! -L "$installer_netplan" ]] || die "Refusing to replace symlink: $installer_netplan"
        if [[ -e "$installer_netplan" && ! -f "$installer_netplan" ]]; then
            die "Installer configuration is not a regular file: $installer_netplan"
        fi
    done
fi
if "$apply_network"; then
    command -v hostnamectl >/dev/null || die 'hostnamectl is required'
    for interface in "$nat_interface" "$host_only_interface"; do
        [[ -d "/sys/class/net/$interface" ]] || die "Interface does not exist: $interface"
    done
fi

staging_dir=$(mktemp -d)
trap 'rm -rf -- "$staging_dir"' EXIT
mkdir -p "$staging_dir/etc/netplan"
# Validate against the other configuration files without changing the live guest.
for config_dir in /lib/netplan /etc/netplan /run/netplan; do
    if [[ -d "$config_dir" ]]; then
        mkdir -p "$staging_dir$config_dir"
        cp -a "$config_dir/." "$staging_dir$config_dir/"
    fi
done
if "$replace_installer_network"; then
    for installer_netplan in "${installer_netplans[@]}"; do
        rm -f -- "$staging_dir$installer_netplan"
    done
fi
render_netplan > "$staging_dir/etc/netplan/99-notes-lab.yaml"
chmod 0600 "$staging_dir/etc/netplan/99-notes-lab.yaml"
netplan generate --root-dir "$staging_dir"

# Retain all unrelated hosts entries, including localhost and IPv6. Remove only
# the aliases owned by this script, even if an installer put them on 127.0.1.1.
if [[ -f /etc/hosts ]]; then
    awk '
        /^[[:space:]]*#/ || NF == 0 { print; next }
        {
            original = $0
            comment = ""
            if (match(original, /[[:space:]]#/)) {
                comment = substr(original, RSTART + 1)
                $0 = substr(original, 1, RSTART - 1)
            }
            output = $1
            count = 0
            for (i = 2; i <= NF; i++) {
                if ($i != "lab-svc" && $i != "lab-bak" && $i != "app.lab" && $i != "status.lab") {
                    output = output " " $i
                    count++
                }
            }
            if (count > 0) print output (comment == "" ? "" : " " comment)
            else if (comment != "") print comment
        }
    ' /etc/hosts > "$staging_dir/hosts"
else
    printf '127.0.0.1 localhost\n::1 localhost ip6-localhost ip6-loopback\n' > "$staging_dir/hosts"
fi
printf '192.168.56.10 lab-svc app.lab status.lab\n192.168.56.11 lab-bak\n' >> "$staging_dir/hosts"
printf '%s\n' "$vm_name" > "$staging_dir/hostname"
render_cloud_config > "$staging_dir/cloud.cfg"

backup_dir="/var/backups/notes-bootstrap/$(date -u +%Y%m%dT%H%M%SZ)-$$"
install -d -m 0700 "$backup_dir"
managed_files=(/etc/netplan/99-notes-lab.yaml /etc/hostname /etc/hosts /etc/cloud/cloud.cfg.d/99-notes-lab.cfg)
if "$replace_installer_network"; then
    managed_files+=("${installer_netplans[@]}")
fi
for managed_file in "${managed_files[@]}"; do
    if [[ -e "$managed_file" || -L "$managed_file" ]]; then
        mkdir -p "$backup_dir$(dirname "$managed_file")"
        cp -a -- "$managed_file" "$backup_dir$managed_file"
    fi
done
printf '%s\n' "${managed_files[@]}" > "$backup_dir/managed-paths.txt"

install -d -m 0755 /etc/netplan /etc/cloud/cloud.cfg.d
install -m 0600 "$staging_dir/etc/netplan/99-notes-lab.yaml" /etc/netplan/99-notes-lab.yaml
install -m 0644 "$staging_dir/hostname" /etc/hostname
install -m 0644 "$staging_dir/hosts" /etc/hosts
install -m 0644 "$staging_dir/cloud.cfg" /etc/cloud/cloud.cfg.d/99-notes-lab.cfg
if "$replace_installer_network"; then
    # The exact installer files were included in the backup above. Avoid merging
    # a cloned VM's old static address with the new managed Netplan address list.
    rm -f -- "${installer_netplans[@]}"
fi

if "$apply_network"; then
    hostnamectl set-hostname "$vm_name"
    netplan apply
    printf 'Applied hostname %s and host-only address %s/24.\n' "$vm_name" "$lab_ip"
else
    printf 'Prepared hostname %s and host-only address %s/24; reboot to apply.\n' "$vm_name" "$lab_ip"
fi
printf 'Previous managed files: %s\n' "$backup_dir"
