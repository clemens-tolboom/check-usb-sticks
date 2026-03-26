# AGENTS

This repository is a cross-platform USB stick validation workspace. Agents working here should preserve a cautious, non-destructive workflow and keep scripts grouped by operating system.

## Objective

Help test USB memory sticks for:

- real vs fake capacity
- broken or unstable media
- unsupported filesystem or partitioning on the current OS
- practical read and write speed

## Safety Rules

- Default to non-destructive inspection first.
- Do not erase, repartition, repair, or benchmark with writes unless the user clearly says the target stick is empty or safe to destroy.
- Prefer read-only discovery and verification in the first pass.
- If a device appears on the USB bus but not as a block device, treat it as suspicious and report that state explicitly.
- Never assume a mounted volume proves the full advertised capacity is genuine.

## Repository Layout

- `scripts/macos/` for macOS shell scripts
- `scripts/linux/` for Linux shell scripts
- `scripts/windows/` for Windows PowerShell scripts
- `reports/` for generated reports, if scripts write output there

Keep new scripts inside the correct OS folder.

## What Each OS Should Cover

### macOS

Use tools such as:

- `diskutil`
- `system_profiler SPUSBDataType`
- `log show`
- `gpt`

macOS scripts should help answer:

- which USB storage devices are visible on the bus
- which devices became `diskN`
- which partitions mounted and where
- reported disk size and block size
- filesystem type and mount state
- whether a device is USB-visible but exposes no media

### Linux

Use tools such as:

- `lsblk`
- `blkid`
- `udevadm`
- `lsusb`
- `dmesg`
- `fdisk -l` or `parted -l`

Linux scripts should help answer:

- which USB mass-storage devices are attached
- which `/dev/sdX` or `/dev/nvme*` nodes belong to USB media
- size, logical block size, filesystem, transport, and mountpoint
- whether the kernel sees the USB device but no block device appears
- whether dmesg reports resets, I/O errors, or disconnect loops

### Windows

Use PowerShell and built-in storage cmdlets when possible:

- `Get-Disk`
- `Get-Partition`
- `Get-Volume`
- `Get-PnpDevice`
- `Get-CimInstance`
- `Get-WinEvent`

Windows scripts should help answer:

- which USB storage devices are connected
- which disks are removable or USB bus attached
- size, logical sector size, partition style, filesystem, and drive letter
- whether Plug and Play sees the device but storage layers do not expose a usable disk
- whether recent storage-related events hint at errors or reconnects

## Output Expectations

Prefer concise, scan-friendly tables for discovery scripts.

Suggested fields:

- device identifier
- transport or protocol
- size
- logical block size
- filesystem
- mountpoint or drive letter
- human-readable label
- state such as `mounted`, `not-mounted`, `usb-only`, or `present-no-media`

Inspection scripts may also write timestamped report folders with raw command output.

## Testing Philosophy

Suggested order:

1. list attached USB storage devices
2. inspect non-destructively
3. classify suspicious devices
4. only after erase approval, run full-capacity and write-speed tests

## Preferred Capacity Test Tools

- macOS/Linux: `f3probe`, `f3write`, `f3read`
- Windows: `H2testw` or equivalent full-capacity verification

## Preferred Speed Test Tools

- macOS: `dd`, `fio`, Blackmagic, AmorphousDiskMark
- Linux: `dd`, `fio`
- Windows: CrystalDiskMark or PowerShell plus `fsutil`/test files where appropriate

## Editing Guidance

- Keep scripts portable for their target OS.
- For shell scripts, prefer POSIX-friendly constructs unless the existing script already uses Bash-specific features.
- For PowerShell, prefer objects internally and format to a table only at output time.
- Keep output compact and useful for operators testing many sticks in sequence.
