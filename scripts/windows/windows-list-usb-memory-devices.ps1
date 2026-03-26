$ErrorActionPreference = 'Stop'

function Get-UsbSpeedLabel {
    param(
        [Parameter(Mandatory = $true)]
        $DiskDrive
    )

    $speed = $null

    try {
        $pnpEntity = Get-CimInstance Win32_PnPEntity -Filter "DeviceID = '$($DiskDrive.PNPDeviceID.Replace("'", "''"))'" -ErrorAction Stop
        $associations = Get-CimAssociatedInstance -InputObject $pnpEntity -ErrorAction SilentlyContinue

        foreach ($item in $associations) {
            if ($item.PSObject.Properties.Name -contains 'Speed' -and $item.Speed) {
                $speed = [double]$item.Speed
                break
            }
        }
    } catch {
    }

    if (-not $speed) {
        return 'unknown'
    }

    if ($speed -ge 1GB) { return ('{0:N1} GB/s' -f ($speed / 1GB)) }
    if ($speed -ge 1MB) { return ('{0:N1} MB/s' -f ($speed / 1MB)) }
    if ($speed -ge 1KB) { return ('{0:N1} KB/s' -f ($speed / 1KB)) }
    return ('{0:N0} B/s' -f $speed)
}

$disks = Get-Disk | Where-Object { $_.BusType -eq 'USB' }

$diskDrives = Get-CimInstance Win32_DiskDrive | Where-Object { $_.InterfaceType -eq 'USB' }

$rows = foreach ($disk in $disks) {
    $diskDrive = $diskDrives | Where-Object { $_.Index -eq $disk.Number } | Select-Object -First 1
    $partitions = Get-Partition -DiskNumber $disk.Number -ErrorAction SilentlyContinue
    $volumes = foreach ($partition in $partitions) {
        Get-Volume -Partition $partition -ErrorAction SilentlyContinue
    }

    $volume = $volumes | Where-Object { $_.DriveLetter -or $_.Path } | Select-Object -First 1

    [pscustomobject]@{
        Disk       = "Disk$($disk.Number)"
        Bus        = $disk.BusType
        Speed      = if ($diskDrive) { Get-UsbSpeedLabel -DiskDrive $diskDrive } else { 'unknown' }
        Size       = '{0:N1}{1}' -f ($disk.Size / 1GB), 'G'
        Block      = "$(if ($disk.LogicalSectorSize) { $disk.LogicalSectorSize } else { 'unknown' })B"
        FileSystem = if ($volume.FileSystem) { $volume.FileSystem } else { 'unknown' }
        Mount      = if ($volume.DriveLetter) { "$($volume.DriveLetter):" } elseif ($volume.Path) { $volume.Path } else { 'not-mounted' }
        Name       = if ($volume.FileSystemLabel) { $volume.FileSystemLabel } elseif ($disk.FriendlyName) { $disk.FriendlyName } else { 'unknown' }
    }
}

if ($rows) {
    $rows | Format-Table -AutoSize
} else {
    Write-Output 'No USB storage disks detected.'
}

$usbOnly = Get-PnpDevice -PresentOnly | Where-Object {
    $_.InstanceId -match '^USB' -and (
        $_.Class -match 'USB|DiskDrive' -or
        $_.FriendlyName -match 'Mass Storage|Flash Disk|USB Disk|Storage'
    )
}

if ($usbOnly) {
    Write-Output ""
    Write-Output 'USB-visible storage-like devices:'
    $usbOnly | Select-Object Class, FriendlyName, InstanceId, Status | Sort-Object InstanceId -Unique | Format-Table -AutoSize
}
