#!/bin/sh

set -u

SCRIPT_NAME=$(basename "$0")
TIMESTAMP=$(date +"%Y%m%d-%H%M%S")
OUTPUT_ROOT=${USB_REPORT_DIR:-"./reports"}
REPORT_DIR="$OUTPUT_ROOT/linux-$TIMESTAMP"

usage() {
  cat <<EOF
Usage: $SCRIPT_NAME [device ...]

Non-destructive Linux USB inspection.

Examples:
  ./$SCRIPT_NAME
  ./$SCRIPT_NAME sdb sdc
EOF
}

if [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]; then
  usage
  exit 0
fi

mkdir -p "$REPORT_DIR"

discover_usb_disks() {
  lsblk -dn -o NAME,TRAN | awk '$2 == "usb" {print $1}'
}

write_header() {
  {
    printf '# USB Stick Inspection Report (Linux)\n\n'
    printf -- '- generated: %s\n' "$(date -Is 2>/dev/null || date)"
    printf -- '- host: %s\n' "$(hostname)"
    printf -- '- kernel: %s\n\n' "$(uname -a)"
  } > "$REPORT_DIR/summary.txt"
}

capture() {
  label=$1
  shift
  {
    printf '### %s\n' "$label"
    "$@"
    printf '\n'
  } >> "$REPORT_DIR/summary.txt" 2>&1
}

inspect_disk() {
  disk=$1
  report="$REPORT_DIR/${disk}.txt"
  {
    printf '# Report for %s\n\n' "$disk"
    printf '## lsblk\n\n'
    lsblk -o NAME,MODEL,TRAN,SIZE,LOG-SEC,FSTYPE,MOUNTPOINT,LABEL "/dev/$disk"
    printf '\n## blkid\n\n'
    blkid "/dev/$disk"* 2>&1 || true
    printf '\n## udevadm\n\n'
    udevadm info --query=all --name "/dev/$disk"
    printf '\n## fdisk\n\n'
    fdisk -l "/dev/$disk" 2>&1 || true
    printf '\n## recent kernel messages\n\n'
    dmesg | tail -n 200 | grep -i "$disk\|usb\|scsi\|reset\|error\|I/O" || true
  } > "$report" 2>&1
}

write_header
capture "lsblk all" lsblk -o NAME,MODEL,TRAN,SIZE,LOG-SEC,FSTYPE,MOUNTPOINT,LABEL
capture "lsusb" lsusb

if [ "$#" -gt 0 ]; then
  DISKS="$*"
else
  DISKS=$(discover_usb_disks)
fi

if [ -z "$DISKS" ]; then
  printf -- '- no USB block storage devices were detected during this run\n' >> "$REPORT_DIR/summary.txt"
  printf '%s\n' "$REPORT_DIR"
  exit 0
fi

printf -- '- inspected disks: %s\n' "$DISKS" >> "$REPORT_DIR/summary.txt"

for disk in $DISKS; do
  inspect_disk "$disk"
done

printf '%s\n' "$REPORT_DIR"
