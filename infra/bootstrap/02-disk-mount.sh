#!/usr/bin/env bash
# M1-03: initialize one explicitly identified NEW VirtualBox data disk.
set -Eeuo pipefail
export LC_ALL=C
umask 077

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
usage() {
    cat <<'EOF'
Usage: sudo bash 02-disk-mount.sh --disk /dev/disk/by-id/ata-VBOX_HARDDISK_... \
  --expected-serial VBOX_HARDDISK_... --expected-bytes 12884901888 \
  [--initialize-empty-disk] [--backup-alias] [--dry-run]

Ubuntu 22.04, a separate 12 GiB disk with 512-byte logical sectors only.
--expected-serial matches udev ID_SERIAL, not the shorter lsblk SERIAL.
--initialize-empty-disk explicitly authorizes GPT/ext4 creation ONLY when the
disk has no partitions, mounts, holders, swap or known signatures. Confirm the
disk was newly created: signature checks cannot detect all arbitrary raw data.
Layout: /srv/data = 4 GiB; /srv/backup = the remaining approximately 8 GiB.
--backup-alias adds /srv/backups -> /srv/backup; it does not create backup users.
--dry-run performs read-only checks; it never partitions, formats or mounts.

Reruns require /var/lib/notes-lab/disk-mount.state with matching serial/UUIDs.
An interrupted initialization without this marker must be inspected manually;
the script never wipes or resumes formatting a partially initialized disk.
Passwords, OS partitions and existing unrelated fstab entries are unchanged.
EOF
}

disk_path=''
expected_serial=''
expected_bytes=''
initialize=false
backup_alias=false
dry_run=false
while (( $# )); do
    case "$1" in
        --disk|--expected-serial|--expected-bytes)
            [[ $# -ge 2 && -n "$2" ]] || die "$1 requires a value"
            case "$1" in
                --disk) disk_path=$2 ;;
                --expected-serial) expected_serial=$2 ;;
                --expected-bytes) expected_bytes=$2 ;;
            esac
            shift 2 ;;
        --initialize-empty-disk) initialize=true; shift ;;
        --backup-alias) backup_alias=true; shift ;;
        --dry-run) dry_run=true; shift ;;
        -h|--help) usage; exit 0 ;;
        *) die "Unknown option: $1 (see --help)" ;;
    esac
done
[[ "$disk_path" =~ ^/dev/disk/by-id/[a-zA-Z0-9_.:-]+$ ]] \
    || die '--disk must be a stable /dev/disk/by-id/ path'
[[ "$expected_serial" =~ ^VBOX_HARDDISK_[a-zA-Z0-9_-]+$ ]] \
    || die '--expected-serial must be the exact VBOX_HARDDISK_... udev ID_SERIAL'
[[ "$expected_bytes" == 12884901888 ]] || die '--expected-bytes must be 12884901888 (12 GiB)'
(( EUID == 0 )) || die 'Run as root inside the Ubuntu guest'
[[ -r /etc/os-release ]] || die 'Cannot identify guest OS'
# shellcheck source=/dev/null
source /etc/os-release
[[ "${ID:-}" == ubuntu && "${VERSION_ID:-}" == 22.04 ]] || die 'Ubuntu 22.04 is required'
for command in lsblk blockdev udevadm sfdisk wipefs blkid mkfs.ext4 findmnt mount \
    swapon python3 stat readlink install mktemp cmp flock; do
    command -v "$command" >/dev/null || die "Required command missing: $command"
done
# Serialize preflight and mutations; dry-run only creates this transient lock.
exec 9>/run/lock/notes-storage-bootstrap.lock
flock -n 9 || die 'Another storage bootstrap is running'

state_dir=/var/lib/notes-lab
state_file=$state_dir/disk-mount.state
begin_marker='# BEGIN notes-lab M1-03'
end_marker='# END notes-lab M1-03'
managed=false
stage=''
backup_dir=''
fstab_changed=false
initialization_started=false
data_uuid=''
backup_uuid=''
data_partition=''
backup_partition=''

cleanup() {
    local rc=$?
    trap - EXIT
    if (( rc != 0 )); then
        if "$fstab_changed" && [[ -n "$stage" ]] && cmp -s "$stage/fstab" /etc/fstab; then
            if ! findmnt -rn -M /srv/data >/dev/null && ! findmnt -rn -M /srv/backup >/dev/null; then
                cp -p -- "$backup_dir/fstab" /etc/fstab \
                    && printf 'Restored previous fstab; no managed filesystem is mounted.\n' >&2
                systemctl daemon-reload || true
            else
                printf 'Validated fstab retained because a managed mount is active; inspect mounts before further changes.\n' >&2
            fi
        fi
        if "$initialization_started"; then
            printf 'Disk initialization was attempted. Inspect lsblk, wipefs -n and the state marker; never wipe/reformat to bypass a failure.\n' >&2
        fi
        [[ -z "$backup_dir" ]] || printf 'Original fstab backup: %s/fstab\n' "$backup_dir" >&2
    fi
    [[ -z "$stage" ]] || rm -rf -- "$stage"
    exit "$rc"
}
trap cleanup EXIT
trap 'printf "ERROR: failed at line %s (exit %s)\n" "$LINENO" "$?" >&2' ERR
trap 'exit 130' INT
trap 'exit 143' TERM

safe_directory() {
    local path=$1
    [[ -d "$path" && ! -L "$path" ]] || die "Expected a real directory: $path"
    [[ "$(readlink -e -- "$path")" == "$path" ]] || die "Symlinked parent directory: $path"
    [[ "$(stat -c %u -- "$path")" == 0 ]] || die "Directory is not root-owned: $path"
    local mode
    mode=$(stat -c %a -- "$path")
    (( (8#$mode & 0022) == 0 )) || die "Directory is group/world writable: $path"
}
safe_directory /srv
safe_directory /var/lib
safe_directory /var/backups
[[ ! -e "$state_dir" && ! -L "$state_dir" ]] || safe_directory "$state_dir"
[[ ! -e /var/backups/notes-bootstrap && ! -L /var/backups/notes-bootstrap ]] \
    || safe_directory /var/backups/notes-bootstrap
[[ -f /etc/fstab && ! -L /etc/fstab && "$(stat -c %u:%h /etc/fstab)" == 0:1 ]] \
    || die 'fstab must be a root-owned regular file without symlinks/hardlinks'

disk=$(readlink -e -- "$disk_path") || die 'Disk path does not exist'
[[ -b "$disk" ]] || die 'Selected path is not a block device'
[[ "$(lsblk -dn -o TYPE -- "$disk")" == disk ]] || die 'Select a whole disk, not a partition or mapper device'
[[ "$(blockdev --getsize64 "$disk")" == "$expected_bytes" ]] || die 'Disk byte size does not match confirmation'
[[ "$(blockdev --getss "$disk")" == 512 ]] || die 'Only 512-byte logical sectors are supported'
[[ "$(blockdev --getro "$disk")" == 0 ]] || die 'Disk is read-only'
actual_serial=$(udevadm info --query=property --name "$disk" | sed -n 's/^ID_SERIAL=//p')
[[ "$actual_serial" == "$expected_serial" ]] || die 'Disk udev ID_SERIAL does not match confirmation'
root_device_id=$(findmnt -rn -M / -o MAJ:MIN)
[[ -n "$root_device_id" ]] || die 'Cannot identify the root filesystem device'
device_ids=$(lsblk -nr -o MAJ:MIN -- "$disk") || die 'Cannot enumerate disk descendants'
while read -r device_id; do
    [[ "$device_id" != "$root_device_id" ]] || die 'Selected disk contains the running root filesystem'
done <<< "$device_ids"

if [[ -e "$state_file" || -L "$state_file" ]]; then
    [[ -f "$state_file" && ! -L "$state_file" && "$(stat -c %u:%g:%a:%h "$state_file")" == 0:0:600:1 ]] \
        || die 'State marker must be a root:root 0600 regular file without hardlinks'
    mapfile -t recorded < "$state_file"
    [[ ${#recorded[@]} == 5 && "${recorded[0]}" == version=1 \
        && "${recorded[1]}" == "serial=$expected_serial" \
        && "${recorded[2]}" == "bytes=$expected_bytes" ]] || die 'State marker identity does not match this disk'
    [[ "${recorded[3]}" == data_uuid=* && "${recorded[4]}" == backup_uuid=* ]] || die 'Invalid state marker fields'
    data_uuid=${recorded[3]#data_uuid=}
    backup_uuid=${recorded[4]#backup_uuid=}
    uuid_pattern='^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
    [[ "$data_uuid" =~ $uuid_pattern && "$backup_uuid" =~ $uuid_pattern && "$data_uuid" != "$backup_uuid" ]] \
        || die 'Invalid or duplicate recorded filesystem UUIDs'
    managed=true
fi

read_layout() {
    local layout
    layout=$(sfdisk --json "$disk")
    local partitions
    partitions=$(python3 -c '
import json, sys
t = json.load(sys.stdin)["partitiontable"]
p = t.get("partitions", [])
assert t["label"] == "gpt" and t["sectorsize"] == 512 and len(p) == 2, "Unexpected partition table"
assert p[0]["start"] == 2048 and p[0]["size"] == 8388608, "Data partition must be exactly 4 GiB"
assert p[1]["start"] == 8390656 and p[1]["start"] + p[1]["size"] - 1 == t["lastlba"], "Unexpected backup partition extent"
assert all(x["type"].lower() == "0fc63daf-8483-4772-8e79-3d69d8477de4" for x in p), "Unexpected partition types"
print(p[0]["node"])
print(p[1]["node"])
' <<< "$layout") || die 'Disk layout differs from the managed GPT layout; inspect without reformatting'
    mapfile -t partition_nodes <<< "$partitions"
    data_partition=${partition_nodes[0]}
    backup_partition=${partition_nodes[1]}
}
if "$managed"; then
    read_layout
else
    "$initialize" || die 'A new disk requires explicit --initialize-empty-disk'
    [[ "$(lsblk -nrpo NAME -- "$disk" | wc -l)" == 1 ]] \
        || die 'Disk already has children/partitions but no matching marker; inspect manually'
    signatures=$(wipefs --no-act --noheadings --output TYPE,OFFSET "$disk") || die 'Cannot read disk signatures'
    [[ -z "$signatures" ]] \
        || die 'Disk already has signatures but no matching marker; inspect manually'
    if blkid -p "$disk" >/dev/null 2>&1; then
        die 'Disk has a recognized signature; inspect manually'
    else
        probe_status=$?
        (( probe_status == 2 )) || die "Cannot safely probe disk signatures (blkid exit $probe_status)"
    fi
fi

# Every descendant must be free of holders/swap. Existing mounts are allowed
# only for the exact recorded partition at its own managed mountpoint.
disk_nodes=$(lsblk -nrpo NAME -- "$disk") || die 'Cannot enumerate disk nodes'
swap_devices=$(swapon --show=NAME --noheadings --raw) || die 'Cannot enumerate active swap'
active_mounts=$(findmnt -rn -o MAJ:MIN,TARGET) || die 'Cannot enumerate active mounts'
while read -r node; do
    holders=$(find "/sys/class/block/${node##*/}/holders" -mindepth 1 -maxdepth 1 -print -quit) || die 'Cannot enumerate device holders'
    [[ -z "$holders" ]] \
        || die "Device has active holders: $node"
    while read -r swap_device; do
        [[ -z "$swap_device" || "$(readlink -e -- "$swap_device")" != "$node" ]] || die "Device is used as swap: $node"
    done <<< "$swap_devices"
    node_id=$(lsblk -dn -o MAJ:MIN -- "$node")
    while read -r mount_id mount_target; do
        [[ "$mount_id" != "$node_id" ]] && continue
        if "$managed" && { [[ "$node" == "$data_partition" && "$mount_target" == /srv/data ]] \
            || [[ "$node" == "$backup_partition" && "$mount_target" == /srv/backup ]]; }; then
            continue
        fi
        die "Device is mounted at an unapproved path: $node -> $mount_target"
    done <<< "$active_mounts"
done <<< "$disk_nodes"

validate_filesystems() {
    local partition uuid type expected index matches
    for index in 0 1; do
        if (( index == 0 )); then partition=$data_partition; expected=$data_uuid
        else partition=$backup_partition; expected=$backup_uuid; fi
        [[ -b "$partition" ]] || die "Partition device missing: $partition"
        type=$(blkid -p -s TYPE -o value "$partition")
        uuid=$(blkid -p -s UUID -o value "$partition")
        [[ "$type" == ext4 && "$uuid" == "$expected" ]] || die "Recorded ext4 UUID mismatch: $partition"
        matches=$(blkid -c /dev/null -t "UUID=$uuid" -o device) || die 'Cannot resolve filesystem UUID'
        mapfile -t uuid_devices <<< "$matches"
        [[ ${#uuid_devices[@]} == 1 && "$(readlink -e "${uuid_devices[0]}")" == "$partition" ]] \
            || die "Filesystem UUID is missing or duplicated: $uuid"
    done
}
"$managed" && validate_filesystems

for target in /srv/data /srv/backup; do
    [[ ! -L "$target" ]] || die "Mountpoint must not be a symlink: $target"
    if findmnt -rn -M "$target" >/dev/null; then
        "$managed" || die "Mountpoint already in use: $target"
        expected=$data_uuid
        [[ "$target" != /srv/backup ]] || expected=$backup_uuid
        [[ "$(findmnt -rn -M "$target" -o UUID)" == "$expected" \
            && "$(findmnt -rn -M "$target" -o FSTYPE)" == ext4 ]] || die "Conflicting mount at $target"
    elif [[ -e "$target" ]]; then
        safe_directory "$target"
        [[ -z "$(find "$target" -mindepth 1 -maxdepth 1 -print -quit)" ]] || die "Unmounted target is not empty: $target"
    fi
done
if "$backup_alias" && [[ -e /srv/backups || -L /srv/backups ]]; then
    [[ -L /srv/backups && "$(readlink /srv/backups)" == /srv/backup ]] \
        || die '/srv/backups already exists and is not the expected symlink'
fi

# Parse markers and entries, rejecting edits/conflicts instead of silently
# deleting another administrator's fstab rules. No evaluation of shell input.
check_fstab() {
    python3 - /etc/fstab "$data_uuid" "$backup_uuid" "$managed" "$backup_alias" "$disk" "$data_partition" "$backup_partition" <<'PY'
import os, sys
path, data, backup, managed, alias, disk, p1, p2 = sys.argv[1:]
begin, end = "# BEGIN notes-lab M1-03", "# END notes-lab M1-03"
inside, seen, block = False, False, []
targets = ["/srv/data", "/srv/backup"] + (["/srv/backups"] if alias == "true" else [])
for raw in open(path, encoding="utf-8"):
    line = raw.strip()
    if line == begin:
        if seen or inside: sys.exit("ERROR: duplicate/nested managed fstab block")
        seen, inside = True, True
        continue
    if line == end:
        if not inside: sys.exit("ERROR: unmatched managed fstab end marker")
        inside = False
        continue
    if inside:
        block.append(" ".join(line.split()))
        continue
    if not line or line.startswith("#"): continue
    fields = line.split()
    if len(fields) < 2: sys.exit("ERROR: malformed fstab entry")
    source, target = fields[:2]
    if any(target == t or target.startswith(t + "/") for t in targets):
        sys.exit("ERROR: unmanaged fstab target conflicts with lab mounts")
    if source in ("LABEL=notes-data", "LABEL=notes-backup") or (data and source.lower() in ("uuid=" + data, "uuid=" + backup)):
        sys.exit("ERROR: lab filesystem already referenced outside managed block")
    if source.startswith("/") and os.path.realpath(source) in {disk, p1, p2}:
        sys.exit("ERROR: selected disk already referenced outside managed block")
if inside: sys.exit("ERROR: unterminated managed fstab block")
if seen:
    expected = [f"UUID={data} /srv/data ext4 defaults 0 2", f"UUID={backup} /srv/backup ext4 defaults 0 2"]
    if managed != "true" or block != expected:
        sys.exit("ERROR: existing fstab block differs from recorded filesystem UUIDs")
PY
}
check_fstab
findmnt --verify --tab-file /etc/fstab
printf 'Validated disk %s, serial %s, bytes %s; existing managed layout: %s\n' "$disk" "$actual_serial" "$expected_bytes" "$managed"
if "$dry_run"; then
    printf 'DRY RUN: %s; mount /srv/data (4 GiB) and /srv/backup (remainder) using unique ext4 UUIDs.\n' \
        "$([[ "$managed" == true ]] && printf 'reuse recorded filesystems' || printf 'create new GPT and two filesystems')"
    printf 'Mount roots: root:root 0755. Create backup alias: %s. No permanent changes made.\n' "$backup_alias"
    exit 0
fi

stage=$(mktemp -d)
install -d -m 0700 /var/backups/notes-bootstrap
backup_dir=$(mktemp -d /var/backups/notes-bootstrap/disk-mount-XXXXXXXX)
cp -p -- /etc/fstab "$backup_dir/fstab"
printf 'Original fstab backup: %s/fstab\n' "$backup_dir"
if ! "$managed"; then
    initialization_started=true
    printf 'Creating GPT on confirmed fresh data disk %s.\n' "$disk"
    sfdisk --wipe never --wipe-partitions never "$disk" <<'EOF'
label: gpt
unit: sectors

start=2048, size=8388608, type=L, name="notes-data"
start=8390656, type=L, name="notes-backup"
EOF
    udevadm settle
    read_layout
    [[ -b "$data_partition" && -b "$backup_partition" ]] || die 'Partition devices are not ready; inspect disk before retrying'
    mkfs.ext4 -L notes-data "$data_partition"
    mkfs.ext4 -L notes-backup "$backup_partition"
    data_uuid=$(blkid -p -s UUID -o value "$data_partition")
    backup_uuid=$(blkid -p -s UUID -o value "$backup_partition")
    validate_filesystems
    printf 'version=1\nserial=%s\nbytes=%s\ndata_uuid=%s\nbackup_uuid=%s\n' \
        "$expected_serial" "$expected_bytes" "$data_uuid" "$backup_uuid" > "$stage/state"
    install -d -m 0700 "$state_dir"
    install -m 0600 -o root -g root "$stage/state" "$state_file"
    managed=true
fi

check_fstab
awk -v begin="$begin_marker" -v end="$end_marker" '
    { line=$0; sub(/^[[:space:]]+/, "", line); sub(/[[:space:]]+$/, "", line) }
    line == begin { inside=1; next }
    line == end { inside=0; next }
    !inside { print }
' /etc/fstab > "$stage/fstab"
printf '%s\nUUID=%s /srv/data ext4 defaults 0 2\nUUID=%s /srv/backup ext4 defaults 0 2\n%s\n' \
    "$begin_marker" "$data_uuid" "$backup_uuid" "$end_marker" >> "$stage/fstab"
for target in /srv/data /srv/backup; do
    [[ -d "$target" ]] || install -d -m 0755 -o root -g root "$target"
done
findmnt --verify --tab-file "$stage/fstab"
if ! cmp -s "$stage/fstab" /etc/fstab; then
    install -m 0644 -o root -g root "$stage/fstab" /etc/fstab
    fstab_changed=true
    systemctl daemon-reload
fi
for target in /srv/data /srv/backup; do
    findmnt -rn -M "$target" >/dev/null || mount -- "$target"
    expected=$data_uuid
    [[ "$target" != /srv/backup ]] || expected=$backup_uuid
    [[ "$(findmnt -rn -M "$target" -o UUID)" == "$expected" \
        && "$(findmnt -rn -M "$target" -o FSTYPE)" == ext4 \
        && ",$(findmnt -rn -M "$target" -o OPTIONS)," == *,rw,* ]] \
        || die "Mount UUID/type/rw verification failed: $target"
    chown root:root "$target"
    chmod 0755 "$target"
    [[ "$(stat -c %u:%g:%a "$target")" == 0:0:755 ]] || die "Mount root permissions are wrong: $target"
done
if "$backup_alias" && [[ ! -L /srv/backups ]]; then
    ln -s /srv/backup /srv/backups
fi
printf 'M1-03 mounts ready: /srv/data UUID=%s; /srv/backup UUID=%s.\n' "$data_uuid" "$backup_uuid"
printf 'State marker: %s. Reboot and verify both mounts before recording acceptance.\n' "$state_file"
