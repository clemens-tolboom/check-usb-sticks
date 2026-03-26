# USB Stick Validation

This repo documents a practical workflow for checking USB sticks on macOS, Linux, and Windows for four common problems:

- poor speed
- hardware or filesystem damage
- fake or incorrect advertised size
- filesystems that are not supported by the current system

The current situation:

- primary host system right now: macOS
- devices: 8 USB sticks
- data state: unknown, so destructive tests must be delayed until each stick is confirmed empty or safe to erase

## Repository Layout

- `scripts/macos/` for macOS discovery and inspection scripts
- `scripts/linux/` for Linux discovery and inspection scripts
- `scripts/windows/` for Windows PowerShell discovery and inspection scripts
- `reports/` for generated output

## Problem Space

USB sticks often fail in ways that look similar at first:

- A slow stick may simply use cheap flash and still be healthy.
- A damaged stick may mount intermittently, throw I/O errors, or disconnect under load.
- A counterfeit stick may report a larger size than it can really store, then silently corrupt data once writes pass the real capacity.
- A healthy stick may appear "broken" on macOS when the real issue is an unsupported or partially supported filesystem.

Because these failure modes overlap, the safest process is to start with non-destructive inspection and only move to write-heavy validation after confirming the device can be erased.

## Goals

For each of the 8 sticks, determine:

1. whether macOS detects the hardware correctly
2. whether the stick mounts and which filesystem it uses
3. whether the reported size looks plausible
4. whether there are signs of corruption or read/write errors
5. whether performance is acceptable for its class
6. whether the stick is incompatible with macOS rather than actually broken

## Plan

### Phase 1: Inventory every stick without changing data

For each stick, record:

- physical identifier and capacity reported by macOS
- USB bus information and negotiated link speed
- partition map and filesystem type
- whether it mounts automatically
- whether Finder can read files from it

Useful macOS commands:

```bash
diskutil list
diskutil info /dev/diskN
diskutil info /Volumes/NAME
system_profiler SPUSBDataType
```

What to look for:

- size reported by the device vs size of partitions
- exFAT, FAT32, APFS, HFS+, NTFS, ext-family, or unknown filesystems
- abnormal behavior such as repeated attach/detach events or mount failure

### Phase 2: Separate unsupported filesystems from actual faults

On macOS, support differs by filesystem:

- FAT32: supported
- exFAT: supported
- APFS: supported
- HFS+: supported
- NTFS: usually read-only by default
- ext2/ext3/ext4: not supported natively

Interpretation:

- If the stick appears in `diskutil list` but does not mount, it may still be healthy.
- If the filesystem is unsupported, the issue is compatibility, not necessarily hardware failure.
- If the partition map is damaged or unreadable, further verification is needed.

### Phase 3: Run non-destructive health checks first

Before any erase-based testing, use macOS verification tools:

```bash
diskutil verifyDisk /dev/diskN
diskutil verifyVolume /Volumes/NAME
```

Also watch for:

- read errors
- timeout messages
- unexpected disconnects
- Finder copy failures during small read tests

These symptoms usually indicate damage, unstable power, a bad enclosure/controller, or failing flash.

### Phase 4: Classify erase status

Before full validation, sort the sticks into two groups:

- unknown data, do not erase
- confirmed empty or approved for erase

This is the key decision point because the most reliable fake-capacity and write-speed tests require writing across large parts of the device.

### Phase 5: Capacity validation for erase-safe sticks

If a stick is empty or can be erased, verify real capacity instead of trusting the label.

Recommended tool on macOS:

- F3 (`f3probe`, `f3write`, `f3read`)

Typical usage:

```bash
brew install f3
```

For an empty, unmounted target device, `f3probe` is the fastest counterfeit-size check. For a mounted filesystem, `f3write` followed by `f3read` validates usable capacity with real files.

Expected interpretation:

- passes fully: reported capacity is likely genuine
- fails beyond a threshold: likely fake or failing media
- data mismatches: corruption or bad flash

### Phase 6: Performance testing

Measure speed only after basic detection and integrity checks.

Options on macOS:

- Blackmagic Disk Speed Test
- AmorphousDiskMark
- `dd` for simple sequential tests
- `fio` for more controlled CLI benchmarks

Practical notes:

- USB 2.0 sticks may be normal at low speeds
- cheap USB 3.x sticks often have decent read speed but very poor sustained write speed
- speed drops after the cache fills are common and should be noted

For non-destructive cases, read testing is safer than write testing.

### Phase 7: Record a result for each stick

Use a simple per-device outcome:

- healthy
- healthy but slow
- unsupported filesystem on macOS
- suspected fake capacity
- suspected hardware or flash failure
- needs retest with erase approval

Suggested fields for each stick:

- label or serial
- advertised size
- detected size
- filesystem
- mount status
- verification result
- speed result
- final classification

## Recommended Operating Order

For 8 sticks, use this sequence:

1. inspect all 8 non-destructively
2. label and document each one
3. separate unsupported filesystems from suspicious devices
4. identify which sticks are safe to erase
5. run F3 on erase-safe sticks
6. benchmark the sticks that pass integrity testing
7. summarize results in a table

## Scripts

### macOS

#### `scripts/macos/mac-list-usb-memory-devices.sh`

Purpose:

- quick discovery of attached USB storage devices
- no sudo required
- no verification and no writes
- prints disk identifier, protocol, negotiated USB speed, size, block size, filesystem, mount status, and device name

Usage:

```bash
./scripts/macos/mac-list-usb-memory-devices.sh
```

Best use:

- run this before the inspection scripts
- use it to identify which `diskN` values belong to your USB sticks

#### `scripts/macos/mac-usb-inspect.sh`

Purpose:

- safe first-pass inventory
- no sudo required
- no write operations
- collects USB bus, `diskutil`, mount, and capacity details

Usage:

```bash
./scripts/macos/mac-usb-inspect.sh
./scripts/macos/mac-usb-inspect.sh disk4 disk7
```

Output:

- writes a timestamped report directory under `./reports/`
- creates one summary file plus one file per inspected disk

Best use:

- run this first on all 8 sticks
- use it to identify filesystem type, mount state, and obvious mismatches

#### `scripts/macos/mac-sudo-usb-inspect.sh`

Purpose:

- deeper non-destructive inspection
- requires sudo
- adds `verifyDisk`, GPT map inspection, mounted volume verification, and recent disk arbitration logs

Usage:

```bash
sudo ./scripts/macos/mac-sudo-usb-inspect.sh
sudo ./scripts/macos/mac-sudo-usb-inspect.sh disk4 disk7
```

Output:

- writes a timestamped report directory under `./reports/`
- creates one summary file plus one file per inspected disk

Best use:

- run this on sticks that look suspicious in the non-sudo pass
- use it when a stick fails to mount, reports odd partitions, or may have filesystem damage

### Report Location

By default, both scripts write into `./reports/`. You can override that location:

```bash
USB_REPORT_DIR="$HOME/usb-reports" ./scripts/macos/mac-usb-inspect.sh
sudo USB_REPORT_DIR="$HOME/usb-reports" ./scripts/macos/mac-sudo-usb-inspect.sh
```

### Safety

- both scripts are read-only in intent
- neither script performs erase, format, repair, or full-capacity write tests
- the sudo version verifies disks and mounted volumes, which can take time on damaged media

### Linux

#### `scripts/linux/linux-list-usb-memory-devices.sh`

Purpose:

- list USB block devices seen by Linux
- show negotiated USB speed, size, logical block size, filesystem, mountpoint, and model
- optionally show storage-like USB bus devices from `lsusb`

Usage:

```bash
./scripts/linux/linux-list-usb-memory-devices.sh
```

#### `scripts/linux/linux-usb-inspect.sh`

Purpose:

- collect non-destructive Linux inspection reports
- capture `lsblk`, `blkid`, `udevadm`, `fdisk`, and recent kernel messages

Usage:

```bash
./scripts/linux/linux-usb-inspect.sh
./scripts/linux/linux-usb-inspect.sh sdb sdc
```

Notes:

- some commands are more useful with `sudo`
- the script does not erase or repair disks

### Windows

#### `scripts/windows/windows-list-usb-memory-devices.ps1`

Purpose:

- list USB disks from Windows storage cmdlets
- show negotiated or reported link speed, size, logical sector size, filesystem, drive letter, and friendly label
- also show USB-visible storage-like PnP devices

Usage:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\windows\windows-list-usb-memory-devices.ps1
```

#### `scripts/windows/windows-usb-inspect.ps1`

Purpose:

- collect non-destructive Windows inspection reports
- capture `Get-Disk`, `Get-Partition`, `Get-Volume`, PnP details, and recent storage-related events

Usage:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\windows\windows-usb-inspect.ps1
powershell -ExecutionPolicy Bypass -File .\scripts\windows\windows-usb-inspect.ps1 Disk2 Disk3
```

Notes:

- reports are written under `reports\windows-*`
- run PowerShell as Administrator for the most complete output

## Important Safety Note

Do not run full-capacity write tests until a stick is confirmed empty or you explicitly accept data loss. Those tests are the most reliable way to detect fake size, but they are destructive by design.

## Next Step

The next practical addition to this repo would be a per-stick checklist or a small script that captures `diskutil` and USB details into a report for each device.
