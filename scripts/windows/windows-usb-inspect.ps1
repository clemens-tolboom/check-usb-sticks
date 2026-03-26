$ErrorActionPreference = 'Stop'

$timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$outputRoot = if ($env:USB_REPORT_DIR) { $env:USB_REPORT_DIR } else { '.\reports' }
$reportDir = Join-Path $outputRoot "windows-$timestamp"
New-Item -ItemType Directory -Force -Path $reportDir | Out-Null

function Write-Section {
    param(
        [string]$Title,
        [scriptblock]$Script,
        [string]$Path
    )

    Add-Content -Path $Path -Value "### $Title"
    & $Script 2>&1 | Out-String | Add-Content -Path $Path
    Add-Content -Path $Path -Value ""
}

$summary = Join-Path $reportDir 'summary.txt'
Set-Content -Path $summary -Value "# USB Stick Inspection Report (Windows)`n"
Add-Content -Path $summary -Value "- generated: $(Get-Date -Format o)"
Add-Content -Path $summary -Value "- host: $env:COMPUTERNAME"
Add-Content -Path $summary -Value ""

Write-Section -Title 'USB disks' -Path $summary -Script { Get-Disk | Where-Object BusType -eq 'USB' | Format-List * }
Write-Section -Title 'USB PnP devices' -Path $summary -Script { Get-PnpDevice -PresentOnly | Where-Object InstanceId -match '^USB' | Format-Table -AutoSize }

$targetDisks = if ($args.Count -gt 0) {
    $args | ForEach-Object { $_ -replace '^Disk', '' }
} else {
    (Get-Disk | Where-Object BusType -eq 'USB').Number
}

if (-not $targetDisks) {
    Add-Content -Path $summary -Value '- no USB disks were detected during this run'
    Write-Output $reportDir
    return
}

Add-Content -Path $summary -Value "- inspected disks: $($targetDisks -join ', ')"

foreach ($diskNumber in $targetDisks) {
    $path = Join-Path $reportDir "disk$diskNumber.txt"
    Set-Content -Path $path -Value "# Report for Disk$diskNumber`n"

    Write-Section -Title 'Get-Disk' -Path $path -Script { Get-Disk -Number $diskNumber | Format-List * }
    Write-Section -Title 'Get-Partition' -Path $path -Script { Get-Partition -DiskNumber $diskNumber | Format-Table -AutoSize }
    Write-Section -Title 'Get-Volume' -Path $path -Script {
        Get-Partition -DiskNumber $diskNumber | ForEach-Object { Get-Volume -Partition $_ -ErrorAction SilentlyContinue } | Format-Table -AutoSize
    }
    Write-Section -Title 'PnP device' -Path $path -Script {
        Get-CimInstance Win32_DiskDrive | Where-Object { $_.Index -eq [int]$diskNumber } | Format-List *
    }
    Write-Section -Title 'Recent storage events' -Path $path -Script {
        Get-WinEvent -LogName System -MaxEvents 200 |
            Where-Object { $_.ProviderName -match 'disk|storahci|Kernel-PnP|partmgr|Ntfs' } |
            Select-Object TimeCreated, ProviderName, Id, LevelDisplayName, Message |
            Format-List
    }
}

Write-Output $reportDir
