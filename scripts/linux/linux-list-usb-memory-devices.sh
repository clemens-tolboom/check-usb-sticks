#!/bin/sh

set -u

usb_speed_for_disk() {
  disk=$1
  sys_path=$(readlink -f "/sys/block/$disk/device" 2>/dev/null || true)

  while [ -n "$sys_path" ] && [ "$sys_path" != "/" ]; do
    if [ -r "$sys_path/speed" ]; then
      speed=$(cat "$sys_path/speed" 2>/dev/null)
      if [ -n "$speed" ]; then
        printf '%s Mb/s\n' "$speed"
        return 0
      fi
    fi
    sys_path=$(dirname "$sys_path")
  done
}

printf '%-8s %-6s %-10s %-8s %-8s %-12s %-16s %s\n' "DISK" "TRAN" "SPEED" "SIZE" "BLOCK" "FS" "MOUNT" "MODEL"
printf '%-8s %-6s %-10s %-8s %-8s %-12s %-16s %s\n' "--------" "------" "----------" "--------" "--------" "------------" "----------------" "------------------------------"

TMP_FILE=$(mktemp)
trap 'rm -f "$TMP_FILE"' EXIT HUP INT TERM

lsblk -dnr -o NAME,TRAN,SIZE,LOG-SEC,MODEL > "$TMP_FILE"

FOUND=0

while read -r name tran size block model_rest; do
  [ "${tran:-}" = "usb" ] || continue

  model=${model_rest:-unknown}
  speed=$(usb_speed_for_disk "$name")
  fs=$(lsblk -nr -o FSTYPE "/dev/$name" 2>/dev/null | awk 'NF {print; exit}')
  mount_point=$(lsblk -nr -o MOUNTPOINT "/dev/$name" 2>/dev/null | awk 'NF {print; exit}')

  [ -n "$fs" ] || fs=$(lsblk -nr -o FSTYPE "/dev/$name" 2>/dev/null | awk 'NF {print; exit}')
  [ -n "$mount_point" ] || mount_point=$(lsblk -nr -o MOUNTPOINT "/dev/$name" 2>/dev/null | awk 'NF {print; exit}')

  [ -n "$fs" ] || fs=$(lsblk -nr -o FSTYPE "/dev/${name}"?* 2>/dev/null | awk 'NF {print; exit}')
  [ -n "$mount_point" ] || mount_point=$(lsblk -nr -o MOUNTPOINT "/dev/${name}"?* 2>/dev/null | awk 'NF {print; exit}')

  [ -n "$fs" ] || fs="unknown"
  [ -n "$mount_point" ] || mount_point="not-mounted"
  [ -n "$block" ] || block="unknown"
  [ -n "$size" ] || size="unknown"
  [ -n "$speed" ] || speed="unknown"

  printf '%-8s %-6s %-10s %-8s %-8s %-12s %-16s %s\n' "$name" "$tran" "$speed" "$size" "$block" "$fs" "$mount_point" "$model"
  FOUND=1
done < "$TMP_FILE"

if [ "$FOUND" -eq 0 ]; then
  printf 'No USB block storage devices detected via lsblk.\n'
fi

if command -v lsusb >/dev/null 2>&1; then
  usb_only=$(lsusb | grep -i 'mass storage\|flash disk\|usb disk\|storage' || true)
  if [ -n "$usb_only" ]; then
    printf '\nUSB bus devices with storage-like names:\n'
    printf '%s\n' "$usb_only"
  fi
fi
