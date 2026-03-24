# USB Stick Validation on macOS

This repo documents a practical workflow for checking USB sticks on a Mac for four common problems:

- poor speed
- hardware or filesystem damage
- fake or incorrect advertised size
- filesystems that are not supported by the current system

The current situation:

- host system: macOS
- devices: 8 USB sticks
- data state: unknown, so destructive tests must be delayed until each stick is confirmed empty or safe to erase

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

## Important Safety Note

Do not run full-capacity write tests until a stick is confirmed empty or you explicitly accept data loss. Those tests are the most reliable way to detect fake size, but they are destructive by design.

## Next Step

The next practical addition to this repo would be a per-stick checklist or a small script that captures `diskutil` and USB details into a report for each device.
