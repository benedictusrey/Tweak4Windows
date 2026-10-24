# Health.ps1 - part of Tweak4Windows
# Fast, read-only system metrics for the Overview page.

$script:T4WHealthInitialized = $false
$script:T4WCpuCounter = $null
$script:T4WHealthStatic = $null

try {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

[StructLayout(LayoutKind.Sequential)]
public struct T4WMemoryStatusEx {
    public uint dwLength;
    public uint dwMemoryLoad;
    public ulong ullTotalPhys;
    public ulong ullAvailPhys;
    public ulong ullTotalPageFile;
    public ulong ullAvailPageFile;
    public ulong ullTotalVirtual;
    public ulong ullAvailVirtual;
    public ulong ullAvailExtendedVirtual;
}

public static class T4WHealthNative {
    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern bool GlobalMemoryStatusEx(ref T4WMemoryStatusEx buffer);

    [DllImport("kernel32.dll")]
    public static extern ulong GetTickCount64();
}
'@ -ErrorAction SilentlyContinue
} catch { }

function Format-T4WUptime {
    param([long]$Milliseconds)
    if ($Milliseconds -lt 0) { return 'unknown' }
    $span = [TimeSpan]::FromMilliseconds($Milliseconds)
    if ($span.TotalDays -ge 1) {
        return ('{0}d {1}h {2}m' -f [int]$span.Days, [int]$span.Hours, [int]$span.Minutes)
    }
    if ($span.TotalHours -ge 1) {
        return ('{0}h {1}m' -f [int]$span.Hours, [int]$span.Minutes)
    }
    return ('{0}m' -f [int]$span.Minutes)
}

function Initialize-T4WHealth {
    if ($script:T4WHealthInitialized) { return }
    $script:T4WHealthInitialized = $true

    $cpuName = 'Processor'
    $cores = 0
    $battery = $null
    try {
        $processor = Get-CimInstance -ClassName Win32_Processor -ErrorAction Stop | Select-Object -First 1
        if ($null -ne $processor) {
            $cpuName = [string]$processor.Name
            $cores = [int]$processor.NumberOfLogicalProcessors
        }
    } catch { }
    try {
        $batteryInfo = Get-CimInstance -ClassName Win32_Battery -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($null -ne $batteryInfo) {
            $battery = [pscustomobject]@{
                Charge = [int]$batteryInfo.EstimatedChargeRemaining
                Status = [int]$batteryInfo.BatteryStatus
            }
        }
    } catch { }

    $script:T4WHealthStatic = [pscustomobject]@{
        CpuName = $cpuName
        Cores   = $cores
        Battery = $battery
    }

    try {
        $counter = New-Object System.Diagnostics.PerformanceCounter('Processor Information', '% Processor Utility', '_Total')
        [void]$counter.NextValue()
        $script:T4WCpuCounter = $counter
    } catch {
        try {
            $counter = New-Object System.Diagnostics.PerformanceCounter('Processor', '% Processor Time', '_Total')
            [void]$counter.NextValue()
            $script:T4WCpuCounter = $counter
        } catch {
            $script:T4WCpuCounter = $null
        }
    }
}

function Get-T4WHealthSnapshot {
    Initialize-T4WHealth

    $cpuPercent = $null
    if ($null -ne $script:T4WCpuCounter) {
        try {
            $cpuPercent = [double]$script:T4WCpuCounter.NextValue()
            if ($cpuPercent -lt 0) { $cpuPercent = 0 }
            if ($cpuPercent -gt 100) { $cpuPercent = 100 }
        } catch {
            $cpuPercent = $null
        }
    }
    if ($null -eq $cpuPercent) {
        try {
            $values = @(Get-CimInstance -ClassName Win32_Processor -ErrorAction Stop | Select-Object -ExpandProperty LoadPercentage)
            if ($values.Count -gt 0) {
                $cpuPercent = [double](($values | Measure-Object -Average).Average)
            }
        } catch { }
    }

    $totalMemory = 0L
    $freeMemory = 0L
    try {
        $status = New-Object T4WMemoryStatusEx
        $status.dwLength = [uint32][System.Runtime.InteropServices.Marshal]::SizeOf([type][T4WMemoryStatusEx])
        if ([T4WHealthNative]::GlobalMemoryStatusEx([ref]$status)) {
            $totalMemory = [long]$status.ullTotalPhys
            $freeMemory = [long]$status.ullAvailPhys
        }
    } catch { }
    if ($totalMemory -le 0) {
        try {
            $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
            $totalMemory = [long]$os.TotalVisibleMemorySize * 1024L
            $freeMemory = [long]$os.FreePhysicalMemory * 1024L
        } catch { }
    }

    $uptimeMs = 0L
    try { $uptimeMs = [long][T4WHealthNative]::GetTickCount64() } catch { }

    $diskTotal = 0L
    $diskFree = 0L
    $diskName = [string]$env:SystemDrive
    try {
        $drive = New-Object System.IO.DriveInfo(($env:SystemDrive + '\'))
        $diskTotal = [long]$drive.TotalSize
        $diskFree = [long]$drive.AvailableFreeSpace
        $diskName = [string]$drive.Name
    } catch { }

    $processCount = 0
    $topProcesses = @()
    try {
        $processes = @(Get-Process -ErrorAction SilentlyContinue)
        $processCount = $processes.Count
        $topProcesses = @($processes | Sort-Object -Property WorkingSet64 -Descending | Select-Object -First 5 | ForEach-Object {
            [pscustomobject]@{
                Name = [string]$_.ProcessName
                Id = [int]$_.Id
                WorkingSet = [long]$_.WorkingSet64
            }
        })
    } catch { }

    return [pscustomobject]@{
        CpuPercent    = $cpuPercent
        TotalMemory   = $totalMemory
        FreeMemory    = $freeMemory
        UsedMemory    = [Math]::Max(0L, $totalMemory - $freeMemory)
        UptimeMs      = $uptimeMs
        Uptime        = (Format-T4WUptime -Milliseconds $uptimeMs)
        DiskName      = $diskName
        DiskTotal     = $diskTotal
        DiskFree      = $diskFree
        DiskUsed      = [Math]::Max(0L, $diskTotal - $diskFree)
        ProcessCount  = $processCount
        TopProcesses  = @($topProcesses)
        CpuName       = if ($null -ne $script:T4WHealthStatic) { [string]$script:T4WHealthStatic.CpuName } else { 'Processor' }
        Cores         = if ($null -ne $script:T4WHealthStatic) { [int]$script:T4WHealthStatic.Cores } else { 0 }
        Battery       = if ($null -ne $script:T4WHealthStatic) { $script:T4WHealthStatic.Battery } else { $null }
    }
}
