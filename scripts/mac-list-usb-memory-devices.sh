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

extract_field() {
  local key=$1
  local file=$2
  awk -F': *' -v key="$key" '$1 == key {print $2; exit}' "$file"
}

TMP_DIR=$(mktemp -d)
trap 'rm -rf "$TMP_DIR"' EXIT

printf '%-8s %-6s %-12s %-12s %-16s %s\n' "DISK" "PROTO" "SIZE" "FS" "MOUNT" "NAME"
printf '%-8s %-6s %-12s %-12s %-16s %s\n' "--------" "------" "------------" "------------" "----------------" "------------------------------"

FOUND=0

while IFS= read -r disk; do
  [[ -z "$disk" ]] && continue

  info_file="$TMP_DIR/$disk.txt"
  diskutil info "/dev/$disk" > "$info_file" 2>/dev/null || continue

  protocol=$(extract_field "Protocol" "$info_file")
  [[ "$protocol" != "USB" ]] && continue

  size=$(extract_field "Disk Size" "$info_file")
  name=$(extract_field "Device / Media Name" "$info_file")
  mount_point=$(extract_field "Mount Point" "$info_file")
  fs=$(extract_field "File System Personality" "$info_file")

  [[ -z "$size" ]] && size="unknown"
  [[ -z "$name" ]] && name="unknown"
  [[ -z "$fs" ]] && fs="unknown"
  [[ -z "$mount_point" ]] && mount_point="not-mounted"
  [[ "$mount_point" == "Not mounted" ]] && mount_point="not-mounted"

  printf '%-8s %-6s %-12s %-12s %-16s %s\n' "$disk" "$protocol" "$size" "$fs" "$mount_point" "$name"
  FOUND=1
done < <(discover_external_disks)

if [[ $FOUND -eq 0 ]]; then
  printf 'No external USB storage devices detected.\n'
fi
