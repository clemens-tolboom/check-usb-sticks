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

list_usb_only_storage_devices() {
  [[ -x /usr/bin/python3 ]] || return 0

  system_profiler SPUSBDataType -json 2>/dev/null | /usr/bin/python3 -c '
import json
import sys

def walk(node, out):
    if isinstance(node, dict):
        name = node.get("_name", "")
        media = node.get("Media") or []
        has_media = bool(media)
        lower_name = name.lower()
        storage_like = has_media or "mass storage" in lower_name
        if storage_like and not has_media:
            out.append([
                name or "unknown",
                node.get("manufacturer", "unknown"),
                node.get("device_speed", "unknown"),
                node.get("location_id", "unknown"),
            ])
        for value in node.values():
            walk(value, out)
    elif isinstance(node, list):
        for item in node:
            walk(item, out)

payload = json.load(sys.stdin)
rows = []
walk(payload.get("SPUSBDataType", []), rows)

seen = set()
for row in rows:
    key = tuple(row)
    if key in seen:
        continue
    seen.add(key)
    print("\t".join(row))
'
}

usb_speed_for_disk() {
  local disk=$1

  [[ -x /usr/bin/python3 ]] || return 0

  system_profiler SPUSBDataType -json 2>/dev/null | /usr/bin/python3 -c '
import json
import sys

target = sys.argv[1]

def walk(node, current_speed=None):
    if isinstance(node, dict):
        speed = node.get("device_speed", current_speed)
        media = node.get("Media") or []
        for medium in media:
            if medium.get("bsd_name") == target:
                if speed:
                    print(speed)
                raise SystemExit(0)
        for value in node.values():
            walk(value, speed)
    elif isinstance(node, list):
        for item in node:
            walk(item, current_speed)

payload = json.load(sys.stdin)
walk(payload.get("SPUSBDataType", []))
' "$disk"
}

TMP_DIR=$(mktemp -d)
trap 'rm -rf "$TMP_DIR"' EXIT

printf '%-8s %-6s %-12s %-8s %-8s %-12s %-16s %s\n' "DISK" "PROTO" "SPEED" "SIZE" "BLOCK" "FS" "MOUNT" "NAME"
printf '%-8s %-6s %-12s %-8s %-8s %-12s %-16s %s\n' "--------" "------" "------------" "--------" "--------" "------------" "----------------" "------------------------------"

FOUND=0

while IFS= read -r disk; do
  [[ -z "$disk" ]] && continue

  info_file="$TMP_DIR/$disk.txt"
  diskutil info "/dev/$disk" > "$info_file" 2>/dev/null || continue

  protocol=$(extract_field "Protocol" "$info_file")
  [[ "$protocol" != "USB" ]] && continue
  speed=$(usb_speed_for_disk "$disk")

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
  [[ -z "$speed" ]] && speed="unknown"
  [[ -z "$fs" ]] && fs="unknown"
  [[ -z "$mount_point" ]] && mount_point="not-mounted"
  [[ "$mount_point" == "Not mounted" ]] && mount_point="not-mounted"

  size=$(compact_size "$size")
  block_size=$(compact_size "$block_size")

  speed=${speed//_/ }

  [[ -z "$size" ]] && size="unknown"
  [[ -z "$block_size" ]] && block_size="unknown"

  printf '%-8s %-6s %-12s %-8s %-8s %-12s %-16s %s\n' "$disk" "$protocol" "$speed" "$size" "$block_size" "$fs" "$mount_point" "$name"
  FOUND=1
done < <(discover_external_disks)

if [[ $FOUND -eq 0 ]]; then
  printf 'No external USB storage devices detected.\n'
fi

USB_ONLY_FOUND=0

while IFS=$'\t' read -r name manufacturer speed location; do
  [[ -z "$name" ]] && continue
  if [[ $USB_ONLY_FOUND -eq 0 ]]; then
    printf '\nUSB-visible storage devices without media:\n'
    printf '%-24s %-18s %-12s %s\n' "NAME" "MAKER" "SPEED" "LOCATION"
    printf '%-24s %-18s %-12s %s\n' "------------------------" "------------------" "------------" "----------------"
  fi
  printf '%-24s %-18s %-12s %s\n' "$name" "$manufacturer" "$speed" "$location"
  USB_ONLY_FOUND=1
done < <(list_usb_only_storage_devices)
