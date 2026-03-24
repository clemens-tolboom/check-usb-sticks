#!/bin/bash

set -u

SCRIPT_NAME=$(basename "$0")

usage() {
  cat <<EOF
Usage: $SCRIPT_NAME

List external USB storage devices currently visible to macOS.

This is a quick discovery script. It does not verify or modify disks.
EOF
}

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  exit 0
fi

discover_external_disks() {
  diskutil list external physical | awk '/^\/dev\/disk/ {sub("/dev/", "", $1); print $1}'
}

list_partitions_for_disk() {
  diskutil list "/dev/$1" | awk 'NF && $NF ~ /^disk[0-9]+s[0-9]+$/ {print $NF}'
}

extract_field() {
  local key=$1
  local file=$2
  awk -F': *' -v key="$key" '
    {
      field=$1
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", field)
      if (field == key) {
        print $2
        exit
      }
    }
  ' "$file"
}

compact_size() {
  local raw=$1
  local value unit short_unit

  set -- $raw
  value=${1:-}
  unit=${2:-}

  case "$unit" in
    TB|TiB) short_unit="T" ;;
    GB|GiB) short_unit="G" ;;
    MB|MiB) short_unit="M" ;;
    KB|KiB) short_unit="K" ;;
    B|Bytes|Byte) short_unit="B" ;;
    *) short_unit="" ;;
  esac

  if [[ -n "$value" && -n "$short_unit" ]]; then
    printf '%s%s\n' "$value" "$short_unit"
  fi
}

best_info_target_for_disk() {
  local disk=$1
  local partition
  local info_file
  local mount_point

  for partition in $(list_partitions_for_disk "$disk"); do
    info_file="$TMP_DIR/$partition.txt"
    diskutil info "/dev/$partition" > "$info_file" 2>/dev/null || continue
    mount_point=$(extract_field "Mount Point" "$info_file")
    if [[ -n "$mount_point" && "$mount_point" != "Not mounted" ]]; then
      printf '%s\n' "$partition"
      return 0
    fi
  done

  for partition in $(list_partitions_for_disk "$disk"); do
    printf '%s\n' "$partition"
    return 0
  done

  printf '%s\n' "$disk"
}

TMP_DIR=$(mktemp -d)
trap 'rm -rf "$TMP_DIR"' EXIT

printf '%-8s %-6s %-8s %-8s %-12s %-16s %s\n' "DISK" "PROTO" "SIZE" "BLOCK" "FS" "MOUNT" "NAME"
printf '%-8s %-6s %-8s %-8s %-12s %-16s %s\n' "--------" "------" "--------" "--------" "------------" "----------------" "------------------------------"

FOUND=0

while IFS= read -r disk; do
  [[ -z "$disk" ]] && continue

  info_file="$TMP_DIR/$disk.txt"
  diskutil info "/dev/$disk" > "$info_file" 2>/dev/null || continue

  protocol=$(extract_field "Protocol" "$info_file")
  [[ "$protocol" != "USB" ]] && continue

  size=$(extract_field "Disk Size" "$info_file")
  block_size=$(extract_field "Device Block Size" "$info_file")
  target=$(best_info_target_for_disk "$disk")
  target_info_file="$TMP_DIR/$target.txt"
  [[ -f "$target_info_file" ]] || diskutil info "/dev/$target" > "$target_info_file" 2>/dev/null || true

  name=$(extract_field "Volume Name" "$target_info_file")
  mount_point=$(extract_field "Mount Point" "$target_info_file")
  fs=$(extract_field "File System Personality" "$target_info_file")

  if [[ -z "$name" || "$name" == "Not applicable (no file system)" ]]; then
    name=$(extract_field "Device / Media Name" "$info_file")
  fi

  [[ -z "$size" ]] && size="unknown"
  [[ -z "$name" ]] && name="unknown"
  [[ -z "$block_size" ]] && block_size="unknown"
  [[ -z "$fs" ]] && fs="unknown"
  [[ -z "$mount_point" ]] && mount_point="not-mounted"
  [[ "$mount_point" == "Not mounted" ]] && mount_point="not-mounted"

  size=$(compact_size "$size")
  block_size=$(compact_size "$block_size")

  [[ -z "$size" ]] && size="unknown"
  [[ -z "$block_size" ]] && block_size="unknown"

  printf '%-8s %-6s %-8s %-8s %-12s %-16s %s\n' "$disk" "$protocol" "$size" "$block_size" "$fs" "$mount_point" "$name"
  FOUND=1
done < <(discover_external_disks)

if [[ $FOUND -eq 0 ]]; then
  printf 'No external USB storage devices detected.\n'
fi
