#!/bin/bash

set -u

SCRIPT_NAME=$(basename "$0")
TIMESTAMP=$(date +"%Y%m%d-%H%M%S")
OUTPUT_ROOT=${USB_REPORT_DIR:-"./reports"}
REPORT_DIR="$OUTPUT_ROOT/nonsudo-$TIMESTAMP"

usage() {
  cat <<EOF
Usage: $SCRIPT_NAME [disk-id ...]

Non-destructive macOS USB inspection without sudo.

Examples:
  ./$SCRIPT_NAME
  ./$SCRIPT_NAME disk4 disk7

Output:
  Writes a timestamped report directory under ./reports by default.
  Override with USB_REPORT_DIR=/path/to/reports
EOF
}

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  exit 0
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
    printf '# USB Stick Inspection Report (non-sudo)\n\n'
    printf -- '- generated: %s\n' "$(date -Is)"
    printf -- '- host: %s\n' "$(scutil --get ComputerName 2>/dev/null || hostname)"
    printf -- '- macOS: %s\n' "$(sw_vers -productVersion 2>/dev/null)"
    printf -- '- kernel: %s\n\n' "$(uname -a)"
  } > "$REPORT_DIR/summary.txt"
}

collect_disk() {
  local disk=$1
  local report="$REPORT_DIR/${disk}.txt"
  log "Collecting details for $disk"
  {
    printf '# Report for %s\n\n' "$disk"
    printf 'Generated: %s\n\n' "$(date -Is)"

    printf '## diskutil info\n\n'
    diskutil info "/dev/$disk"
    printf '\n## partition layout\n\n'
    diskutil list "/dev/$disk"
    printf '\n## APFS and volume details\n\n'
    diskutil apfs list "/dev/$disk" 2>&1 || true
    printf '\n## mounted filesystems matching %s\n\n' "$disk"
    mount | grep "$disk" 2>/dev/null || printf 'No mounted entries matched.\n'
    printf '\n## df for mounted volumes\n\n'
    df -h | grep "$disk" 2>/dev/null || printf 'No df entries matched.\n'
  } > "$report" 2>&1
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

write_header

run_capture "diskutil list" diskutil list
run_capture "diskutil list external physical" diskutil list external physical
run_capture "USB bus info" system_profiler SPUSBDataType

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
