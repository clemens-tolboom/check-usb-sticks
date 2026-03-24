#!/bin/bash

set -u

SCRIPT_NAME=$(basename "$0")
TIMESTAMP=$(date +"%Y%m%d-%H%M%S")
OUTPUT_ROOT=${USB_REPORT_DIR:-"./reports"}
REPORT_DIR="$OUTPUT_ROOT/sudo-$TIMESTAMP"

usage() {
  cat <<EOF
Usage: sudo $SCRIPT_NAME [disk-id ...]

Deeper non-destructive macOS USB inspection with sudo.

Examples:
  sudo ./$SCRIPT_NAME
  sudo ./$SCRIPT_NAME disk4 disk7

Output:
  Writes a timestamped report directory under ./reports by default.
  Override with USB_REPORT_DIR=/path/to/reports
EOF
}

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  exit 0
fi

if [[ ${EUID:-$(id -u)} -ne 0 ]]; then
  printf 'This script must be run with sudo.\n' >&2
  exit 1
fi

mkdir -p "$REPORT_DIR"

log() {
  printf '[%s] %s\n' "$(date +"%H:%M:%S")" "$*"
}

run_capture() {
  local label=$1
  shift
  {
    printf '### %s\n' "$label"
    printf '$'
    for arg in "$@"; do
      printf ' %q' "$arg"
    done
    printf '\n\n'
    "$@"
  } >> "$REPORT_DIR/summary.txt" 2>&1
  printf '\n' >> "$REPORT_DIR/summary.txt"
}

write_header() {
  {
    printf '# USB Stick Inspection Report (sudo)\n\n'
    printf -- '- generated: %s\n' "$(date -Is)"
    printf -- '- host: %s\n' "$(scutil --get ComputerName 2>/dev/null || hostname)"
    printf -- '- macOS: %s\n' "$(sw_vers -productVersion 2>/dev/null)"
    printf -- '- kernel: %s\n\n' "$(uname -a)"
  } > "$REPORT_DIR/summary.txt"
}

discover_external_disks() {
  diskutil list external physical | awk '/^\/dev\/disk/ {sub("/dev/", "", $1); print $1}'
}

load_disks() {
  DISKS=()
  while IFS= read -r disk; do
    [[ -n "$disk" ]] && DISKS+=("$disk")
  done < <(discover_external_disks)
}

list_volumes_for_disk() {
  diskutil list "/dev/$1" | awk '/Apple_APFS|Apple_HFS|Microsoft Basic Data|Windows_FAT_32|Windows_NTFS|Linux Filesystem|EFI/ {print $NF}'
}

verify_volume_if_mounted() {
  local identifier=$1
  local mount_point

  mount_point=$(diskutil info "$identifier" 2>/dev/null | awk -F': *' '/Mount Point/ {print $2; exit}')
  if [[ -n "$mount_point" && "$mount_point" != "Not mounted" ]]; then
    printf '\n## diskutil verifyVolume %s\n\n' "$mount_point"
    diskutil verifyVolume "$mount_point"
  else
    printf '\n## diskutil verifyVolume %s\n\nSkipped: not mounted.\n' "$identifier"
  fi
}

collect_disk() {
  local disk=$1
  local report="$REPORT_DIR/${disk}.txt"
  local volume

  log "Collecting deep checks for $disk"
  {
    printf '# Report for %s\n\n' "$disk"
    printf 'Generated: %s\n\n' "$(date -Is)"

    printf '## diskutil info\n\n'
    diskutil info "/dev/$disk"
    printf '\n## partition layout\n\n'
    diskutil list "/dev/$disk"
    printf '\n## gpt header and partition map\n\n'
    gpt -r show "/dev/$disk"
    printf '\n## verify disk\n\n'
    diskutil verifyDisk "/dev/$disk"
    printf '\n## APFS and volume details\n\n'
    diskutil apfs list "/dev/$disk" 2>&1 || true
    for volume in $(list_volumes_for_disk "$disk"); do
      verify_volume_if_mounted "$volume"
    done
  } > "$report" 2>&1
}

write_header

run_capture "diskutil list" diskutil list
run_capture "diskutil list external physical" diskutil list external physical
run_capture "USB bus info" system_profiler SPUSBDataType
run_capture "recent disk arbitration logs" log show --style compact --last 20m --predicate 'process == "diskarbitrationd"'

if [[ $# -gt 0 ]]; then
  DISKS=("$@")
else
  load_disks
fi

if [[ ${#DISKS[@]} -eq 0 ]]; then
  log "No external physical disks found."
  printf -- '- no external physical disks were detected during this run\n' >> "$REPORT_DIR/summary.txt"
  printf '%s\n' "$REPORT_DIR"
  exit 0
fi

printf -- '- inspected disks: %s\n' "${DISKS[*]}" >> "$REPORT_DIR/summary.txt"

for disk in "${DISKS[@]}"; do
  collect_disk "$disk"
done

log "Report written to $REPORT_DIR"
printf '%s\n' "$REPORT_DIR"
