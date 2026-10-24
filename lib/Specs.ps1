# Specs.ps1 - part of Tweak4Windows
# Read-only hardware and Windows inventory. Each source is queried defensively;
# a missing class or access restriction produces an "Unavailable" value rather
# than a failed page. Serial numbers and MAC addresses stay hidden until asked.

$script:T4WSpecsCache = $null
$script:T4WSpecsCacheAt = [datetime]::MinValue
$script:T4WSpecsCacheSeconds = 60

function Get-T4WSpecsCim {
    param([string]$ClassName, [string]$Namespace = 'root\cimv2', [int]$Timeout = 8)
    try {
        return @(Get-CimInstance -Namespace $Namespace -ClassName $ClassName -OperationTimeoutSec $Timeout -ErrorAction Stop)
    } catch {
        return @()
    }
}

function Get-T4WSpecsCimFirst {
    param([string]$ClassName, [string]$Namespace = 'root\cimv2', [int]$Timeout = 8)
    $items = @(Get-T4WSpecsCim -ClassName $ClassName -Namespace $Namespace -Timeout $Timeout)
    if ($items.Count -gt 0) { return $items[0] }
    return $null
}

function ConvertTo-T4WSpecDateTime {
    param($Value)
    if ($null -eq $Value) { return $null }
    if ($Value -is [datetime]) { return [datetime]$Value }
    try {
        return [System.Management.ManagementDateTimeConverter]::ToDateTime([string]$Value)
    } catch {
        try { return [datetime]::Parse([string]$Value) } catch { return $null }
    }
}

function Format-T4WSpecDate {
    param($Value)
    $date = ConvertTo-T4WSpecDateTime -Value $Value
    if ($null -eq $date) { return 'Unavailable' }
    return $date.ToString('MMM d, yyyy')
}

function Get-T4WSpecArchitectureName {
    param($Value)
    switch ([int]$Value) {
        0 { return 'x86' }
        1 { return 'MIPS' }
        2 { return 'Alpha' }
        3 { return 'PowerPC' }
        5 { return 'ARM' }
        6 { return 'Itanium' }
        9 { return 'x64' }
        12 { return 'ARM64' }
        default { return 'Unknown' }
    }
}

function Get-T4WSpecMemoryTypeName {
    param($Value)
    switch ([int]$Value) {
        18 { return 'DDR' }
        19 { return 'DDR2' }
        20 { return 'DDR2 FB-DIMM' }
        24 { return 'DDR3' }
        25 { return 'FBD2' }
        26 { return 'DDR4' }
        27 { return 'LPDDR' }
        28 { return 'LPDDR2' }
        29 { return 'LPDDR3' }
        30 { return 'LPDDR4' }
        32 { return 'HBM' }
        33 { return 'HBM2' }
        34 { return 'DDR5' }
        35 { return 'LPDDR5' }
        36 { return 'HBM3' }
        default { return 'Unknown' }
    }
}

function Get-T4WSpecMemoryFormFactor {
    param($Value)
    switch ([int]$Value) {
        8 { return 'DIMM' }
        12 { return 'SODIMM' }
        13 { return 'SRIMM' }
        24 { return 'FB-DIMM' }
        default { return 'Unknown' }
    }
}

function Get-T4WSpecChassisName {
    param($Value)
    switch ([int]$Value) {
        1 { return 'Other' }
        2 { return 'Unknown' }
        3 { return 'Desktop' }
        4 { return 'Low-profile desktop' }
        5 { return 'Pizza box' }
        6 { return 'Mini tower' }
        7 { return 'Tower' }
        8 { return 'Portable' }
        9 { return 'Laptop' }
        10 { return 'Notebook' }
        11 { return 'Handheld' }
        12 { return 'Docking station' }
        13 { return 'All-in-one' }
        14 { return 'Sub-notebook' }
        15 { return 'Space-saving' }
        16 { return 'Lunch box' }
        17 { return 'Main server chassis' }
        18 { return 'Expansion chassis' }
        19 { return 'Sub-chassis' }
        20 { return 'Bus expansion chassis' }
        21 { return 'Peripheral chassis' }
        22 { return 'RAID chassis' }
        23 { return 'Rack mount chassis' }
        24 { return 'Sealed-case PC' }
        30 { return 'Tablet' }
        31 { return 'Convertible' }
        32 { return 'Detachable' }
        35 { return 'Mini PC' }
        36 { return 'Stick PC' }
        default { return 'Unknown' }
    }
}

function Get-T4WSpecComputerType {
    param($Value)
    switch ([int]$Value) {
        1 { return 'Desktop' }
        2 { return 'Mobile' }
        3 { return 'Workstation' }
        4 { return 'Enterprise server' }
        5 { return 'SOHO server' }
        6 { return 'Appliance' }
        7 { return 'Performance server' }
        8 { return 'Maximum' }
        default { return 'Unknown' }
    }
}

function ConvertFrom-T4WMonitorId {
    param($Value)
    if ($null -eq $Value) { return '' }
    $chars = @()
    foreach ($item in @($Value)) {
        try {
            $code = [int]$item
            if ($code -gt 0 -and $code -lt 0x10000) { $chars += [char]$code }
        } catch { }
    }
    return (($chars -join '').Trim())
}

function Format-T4WNetworkSpeed {
    param($BitsPerSecond)
    try {
        $speed = [double]$BitsPerSecond
        if ($speed -le 0 -or $speed -ge 1e12) { return 'Unknown' }
        if ($speed -ge 1e9) { return ('{0:0.##} Gbps' -f ($speed / 1e9)) }
        if ($speed -ge 1e6) { return ('{0:0.##} Mbps' -f ($speed / 1e6)) }
        if ($speed -ge 1e3) { return ('{0:0.##} Kbps' -f ($speed / 1e3)) }
        return ('{0:0} bps' -f $speed)
    } catch { return 'Unknown' }
}

function Get-T4WSpecNetworkStatus {
    param($Value)
    switch ([int]$Value) {
        0 { return 'Disconnected' }
        1 { return 'Connecting' }
        2 { return 'Connected' }
        3 { return 'Disconnecting' }
        4 { return 'Hardware not present' }
        5 { return 'Hardware disabled' }
        6 { return 'Hardware malfunction' }
        7 { return 'Media disconnected' }
        8 { return 'Authenticating' }
        9 { return 'Authentication succeeded' }
        10 { return 'Authentication failed' }
        11 { return 'Invalid address' }
        12 { return 'Credentials required' }
        default { return 'Unknown' }
    }
}

function Get-T4WSpecBatteryStatus {
    param($Value)
    switch ([int]$Value) {
        1 { return 'Discharging' }
        2 { return 'On AC power' }
        3 { return 'Fully charged' }
        4 { return 'Low' }
        5 { return 'Critical' }
        6 { return 'Charging' }
        7 { return 'Charging, high' }
        8 { return 'Charging, low' }
        9 { return 'Charging, critical' }
        10 { return 'Undefined' }
        11 { return 'Partially charged' }
        default { return 'Unknown' }
    }
}

function Get-T4WSpecGpuMemoryMap {
    $map = @{}
    try {
        $base = 'SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}'
        $root = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($base)
        if ($null -ne $root) {
            try {
                foreach ($name in @($root.GetSubKeyNames())) {
                    $key = $root.OpenSubKey($name)
                    if ($null -eq $key) { continue }
                    try {
                        $desc = [string]$key.GetValue('DriverDesc', '')
                        $value = $key.GetValue('HardwareInformation.qwMemorySize', $null)
                        if (-not [string]::IsNullOrWhiteSpace($desc) -and $null -ne $value) {
                            if ($value -is [byte[]]) {
                                if ($value.Length -ge 8) { $bytes = [BitConverter]::ToUInt64($value, 0) } else { $bytes = 0 }
                            } else {
                                $bytes = [uint64]$value
                            }
                            if ($bytes -gt 0) { $map[$desc.ToLowerInvariant()] = [long]$bytes }
                        }
                    } finally { $key.Close() }
                }
            } finally { $root.Close() }
        }
    } catch { }
    return $map
}

function Get-T4WSpecsSnapshot {
    $errors = @()

    $computer = Get-T4WSpecsCimFirst -ClassName 'Win32_ComputerSystem'
    $product = Get-T4WSpecsCimFirst -ClassName 'Win32_ComputerSystemProduct'
    $os = Get-T4WSpecsCimFirst -ClassName 'Win32_OperatingSystem'
    $bios = Get-T4WSpecsCimFirst -ClassName 'Win32_BIOS'
    $board = Get-T4WSpecsCimFirst -ClassName 'Win32_BaseBoard'
    $enclosure = Get-T4WSpecsCimFirst -ClassName 'Win32_SystemEnclosure'
    $processorInfo = @(Get-T4WSpecsCim -ClassName 'Win32_Processor')
    $memoryInfo = @(Get-T4WSpecsCim -ClassName 'Win32_PhysicalMemory')
    $memoryArray = Get-T4WSpecsCimFirst -ClassName 'Win32_PhysicalMemoryArray'
    $videoInfo = @(Get-T4WSpecsCim -ClassName 'Win32_VideoController')
    $monitorInfo = @(Get-T4WSpecsCim -ClassName 'WmiMonitorID' -Namespace 'root\wmi')
    $diskInfo = @(Get-T4WSpecsCim -ClassName 'MSFT_PhysicalDisk' -Namespace 'root\Microsoft\Windows\Storage')
    $logicalInfo = @(Get-T4WSpecsCim -ClassName 'Win32_LogicalDisk')
    $networkInfo = @(Get-T4WSpecsCim -ClassName 'Win32_NetworkAdapter')
    $networkConfigInfo = @(Get-T4WSpecsCim -ClassName 'Win32_NetworkAdapterConfiguration')
    $soundInfo = @(Get-T4WSpecsCim -ClassName 'Win32_SoundDevice')
    $batteryInfo = Get-T4WSpecsCimFirst -ClassName 'Win32_Battery'
    $thermalInfo = @(Get-T4WSpecsCim -ClassName 'MSAcpi_ThermalZoneTemperature' -Namespace 'root\wmi')

    $chassisType = $null
    if ($null -ne $enclosure -and @($enclosure.ChassisTypes).Count -gt 0) {
        $chassisType = Get-T4WSpecChassisName -Value @($enclosure.ChassisTypes)[0]
    }

    $manufacturer = if ($null -ne $computer) { ([string]$computer.Manufacturer).Trim() } else { '' }
    $model = if ($null -ne $computer) { ([string]$computer.Model).Trim() } else { '' }
    $serial = if ($null -ne $product) { ([string]$product.IdentifyingNumber).Trim() } else { '' }
    $uuid = if ($null -ne $product) { ([string]$product.UUID).Trim() } else { '' }
    $boardSerial = if ($null -ne $board) { ([string]$board.SerialNumber).Trim() } else { '' }
    $biosSerial = if ($null -ne $bios) { ([string]$bios.SerialNumber).Trim() } else { '' }

    $processorList = @()
    foreach ($processor in $processorInfo) {
        $processorList += [pscustomobject]@{
            Name          = ([string]$processor.Name).Trim()
            Manufacturer  = ([string]$processor.Manufacturer).Trim()
            Cores         = [int]$processor.NumberOfCores
            Threads       = [int]$processor.NumberOfLogicalProcessors
            MaxClockMHz   = [int]$processor.MaxClockSpeed
            CurrentClockMHz = [int]$processor.CurrentClockSpeed
            Socket        = ([string]$processor.SocketDesignation).Trim()
            L2KB          = [int]$processor.L2CacheSize
            L3KB          = [int]$processor.L3CacheSize
            Architecture  = Get-T4WSpecArchitectureName -Value $processor.Architecture
            AddressWidth  = [int]$processor.AddressWidth
            Virtualization = [string]$processor.VirtualizationFirmwareEnabled
            ProcessorId   = ([string]$processor.ProcessorId).Trim()
        }
    }

    $memoryModules = @()
    foreach ($module in $memoryInfo) {
        $speed = 0
        try {
            if ([int]$module.ConfiguredClockSpeed -gt 0) { $speed = [int]$module.ConfiguredClockSpeed }
            elseif ([int]$module.Speed -gt 0) { $speed = [int]$module.Speed }
        } catch { }
        $memoryModules += [pscustomobject]@{
            Slot         = (([string]$module.DeviceLocator).Trim())
            Bank         = (([string]$module.BankLabel).Trim())
            Capacity     = [long]$module.Capacity
            Speed        = $speed
            Type         = Get-T4WSpecMemoryTypeName -Value $module.SMBIOSMemoryType
            FormFactor   = Get-T4WSpecMemoryFormFactor -Value $module.FormFactor
            Manufacturer = (([string]$module.Manufacturer).Trim())
            PartNumber   = (([string]$module.PartNumber).Trim())
            Serial       = (([string]$module.SerialNumber).Trim())
        }
    }
    $memoryTotal = 0L
    foreach ($module in $memoryModules) { $memoryTotal += [long]$module.Capacity }
    if ($memoryTotal -le 0 -and $null -ne $computer) { try { $memoryTotal = [long]$computer.TotalPhysicalMemory } catch { } }
    $slotCount = 0
    $maxMemory = 0L
    if ($null -ne $memoryArray) {
        try { $slotCount = [int]$memoryArray.MemoryDevices } catch { }
        try { $maxMemory = [long]$memoryArray.MaxCapacityEx * 1KB } catch { }
    }

    $gpuMap = Get-T4WSpecGpuMemoryMap
    $graphics = @()
    foreach ($gpu in $videoInfo) {
        $gpuName = ([string]$gpu.Name).Trim()
        $vram = 0L
        $vramExact = $false
        if ($gpuMap.ContainsKey($gpuName.ToLowerInvariant())) {
            $vram = [long]$gpuMap[$gpuName.ToLowerInvariant()]
            $vramExact = $true
        } elseif ($null -ne $gpu.AdapterRAM) {
            try { $vram = [long]$gpu.AdapterRAM } catch { }
        }
        $width = 0
        $height = 0
        $refresh = 0
        try { $width = [int]$gpu.CurrentHorizontalResolution } catch { }
        try { $height = [int]$gpu.CurrentVerticalResolution } catch { }
        try { $refresh = [int]$gpu.CurrentRefreshRate } catch { }
        $graphics += [pscustomobject]@{
            Name         = $gpuName
            Manufacturer = ([string]$gpu.AdapterCompatibility).Trim()
            VramBytes    = $vram
            VramExact    = $vramExact
            DriverVersion = ([string]$gpu.DriverVersion).Trim()
            DriverDate   = (ConvertTo-T4WSpecDateTime -Value $gpu.DriverDate)
            VideoProcessor = ([string]$gpu.VideoProcessor).Trim()
            Width        = $width
            Height       = $height
            RefreshRate  = $refresh
            Status       = ([string]$gpu.Status).Trim()
        }
    }
    $graphics = @($graphics | Sort-Object @{ Expression = { if ([int]$_.Width -gt 0) { 0 } else { 1 } } }, Name)

    $monitors = @()
    foreach ($monitor in $monitorInfo) {
        $monitorName = ConvertFrom-T4WMonitorId -Value $monitor.UserFriendlyName
        $monitorVendor = ConvertFrom-T4WMonitorId -Value $monitor.ManufacturerName
        $monitorSerial = ConvertFrom-T4WMonitorId -Value $monitor.SerialNumberID
        if ([string]::IsNullOrWhiteSpace($monitorName) -and [string]::IsNullOrWhiteSpace($monitorVendor)) { continue }
        $monitors += [pscustomobject]@{
            Manufacturer = $monitorVendor
            Name         = $monitorName
            Serial       = $monitorSerial
            Year         = $monitor.YearOfManufacture
        }
    }

    $disks = @()
    foreach ($disk in $diskInfo) {
        $healthCode = [int]$disk.HealthStatus
        $healthText = switch ($healthCode) { 0 { 'Healthy' } 1 { 'Warning' } 2 { 'Unhealthy' } default { 'Unknown' } }
        $mediaText = switch ([int]$disk.MediaType) { 3 { 'HDD' } 4 { 'SSD' } 5 { 'SCM' } default { 'Unspecified' } }
        $busText = switch ([int]$disk.BusType) { 3 { 'ATA' } 7 { 'USB' } 8 { 'RAID' } 11 { 'SATA' } 17 { 'NVMe' } 18 { 'SCM' } default { 'Other' } }
        $disks += [pscustomobject]@{
            Name         = ([string]$disk.FriendlyName).Trim()
            Model        = ([string]$disk.Model).Trim()
            Media        = $mediaText
            Bus          = $busText
            Health       = $healthText
            Size         = [long]$disk.Size
            Firmware     = ([string]$disk.FirmwareVersion).Trim()
            Serial       = ([string]$disk.SerialNumber).Trim()
            Location     = ([string]$disk.PhysicalLocation).Trim()
            SectorSize   = [int]$disk.PhysicalSectorSize
        }
    }
    if ($disks.Count -eq 0) {
        foreach ($disk in @(Get-T4WSpecsCim -ClassName 'Win32_DiskDrive')) {
            $disks += [pscustomobject]@{
                Name     = ([string]$disk.Model).Trim()
                Model    = ([string]$disk.Model).Trim()
                Media    = ([string]$disk.MediaType).Trim()
                Bus      = ([string]$disk.InterfaceType).Trim()
                Health   = ([string]$disk.Status).Trim()
                Size     = [long]$disk.Size
                Firmware = ([string]$disk.FirmwareRevision).Trim()
                Serial   = ([string]$disk.SerialNumber).Trim()
                Location = ([string]$disk.DeviceID).Trim()
                SectorSize = 0
            }
        }
    }

    $volumes = @()
    foreach ($volume in $logicalInfo) {
        $volumes += [pscustomobject]@{
            Drive       = ([string]$volume.DeviceID).TrimEnd(':')
            Label       = ([string]$volume.VolumeName).Trim()
            FileSystem  = ([string]$volume.FileSystem).Trim()
            Size        = [long]$volume.Size
            Free        = [long]$volume.FreeSpace
            DriveType   = switch ([int]$volume.DriveType) { 2 { 'Removable' } 3 { 'Local disk' } 4 { 'Network' } 5 { 'Optical' } 6 { 'RAM disk' } default { 'Other' } }
        }
    }

    $network = @()
    $configByIndex = @{}
    foreach ($config in $networkConfigInfo) {
        try { $configByIndex[[int]$config.Index] = $config } catch { }
    }
    foreach ($adapter in $networkInfo) {
        if ($null -eq $adapter.PhysicalAdapter -or -not [bool]$adapter.PhysicalAdapter) { continue }
        $config = $null
        try { $config = $configByIndex[[int]$adapter.Index] } catch { }
        $ipv4 = @()
        $ipv6 = @()
        $gateway = @()
        $dns = @()
        $dhcp = $null
        if ($null -ne $config) {
            try { $ipv4 = @($config.IPAddress | Where-Object { $_ -match '^[0-9a-fA-F:.]+$' -and $_ -notmatch ':' }) } catch { }
            try { $ipv6 = @($config.IPAddress | Where-Object { $_ -match ':' }) } catch { }
            try { $gateway = @($config.DefaultIPGateway | Where-Object { $_ }) } catch { }
            try { $dns = @($config.DNSServerSearchOrder | Where-Object { $_ }) } catch { }
            try { $dhcp = [bool]$config.DHCPEnabled } catch { }
        }
        $network += [pscustomobject]@{
            Name        = ([string]$adapter.Name).Trim()
            Description = ([string]$adapter.Description).Trim()
            Status      = Get-T4WSpecNetworkStatus -Value $adapter.NetConnectionStatus
            Speed       = Format-T4WNetworkSpeed -BitsPerSecond $adapter.Speed
            Mac         = ([string]$adapter.MACAddress).Trim()
            AdapterType = ([string]$adapter.AdapterType).Trim()
            IPv4        = @($ipv4)
            IPv6        = @($ipv6)
            Gateway     = @($gateway)
            DNS         = @($dns)
            Dhcp        = $dhcp
        }
    }
    $network = @($network | Sort-Object Name)

    $audio = @()
    foreach ($device in $soundInfo) {
        $audio += [pscustomobject]@{
            Name         = ([string]$device.Name).Trim()
            Manufacturer = ([string]$device.Manufacturer).Trim()
            Status       = ([string]$device.Status).Trim()
        }
    }

    $battery = $null
    if ($null -ne $batteryInfo) {
        $charge = $null
        try { $charge = [int]$batteryInfo.EstimatedChargeRemaining } catch { }
        $designCapacity = 0
        $fullCapacity = 0
        $cycleCount = $null
        try {
            $static = Get-T4WSpecsCimFirst -ClassName 'BatteryStaticData' -Namespace 'root\wmi'
            if ($null -ne $static) {
                try { $designCapacity = [int]$static.DesignedCapacity } catch { }
                try { $cycleCount = [int]$static.CycleCount } catch { }
            }
            $full = Get-T4WSpecsCimFirst -ClassName 'BatteryFullChargedCapacity' -Namespace 'root\wmi'
            if ($null -ne $full) { try { $fullCapacity = [int]$full.FullChargedCapacity } catch { } }
        } catch { }
        $batteryHealth = $null
        if ($designCapacity -gt 0 -and $fullCapacity -gt 0) {
            $batteryHealth = [math]::Round(($fullCapacity / $designCapacity) * 100)
        }
        $battery = [pscustomobject]@{
            Name           = ([string]$batteryInfo.Name).Trim()
            Charge         = $charge
            Status         = Get-T4WSpecBatteryStatus -Value $batteryInfo.BatteryStatus
            EstimatedMinutes = if ($null -ne $batteryInfo.EstimatedRunTime) { [int]$batteryInfo.EstimatedRunTime } else { $null }
            DesignCapacity = $designCapacity
            FullCapacity   = $fullCapacity
            HealthPercent  = $batteryHealth
            CycleCount     = $cycleCount
        }
    }

    $thermal = @()
    foreach ($zone in $thermalInfo) {
        try {
            $celsius = ([double]$zone.CurrentTemperature / 10.0) - 273.15
            if ($celsius -gt -50 -and $celsius -lt 200) {
                $thermal += [pscustomobject]@{
                    Zone        = ([string]$zone.InstanceName).Trim()
                    Temperature = [math]::Round($celsius, 1)
                }
            }
        } catch { }
    }

    $directXVersion = 'Unavailable'
    try {
        $key = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SOFTWARE\Microsoft\DirectX')
        if ($null -ne $key) {
            try {
                $value = [string]$key.GetValue('Version', '')
                if (-not [string]::IsNullOrWhiteSpace($value)) { $directXVersion = $value.Trim() }
            } finally { $key.Close() }
        }
    } catch { }

    $security = Get-T4WSecuritySnapshot
    $osName = $script:T4WSystemInfo.Name
    $osVersion = [string]$script:T4WSystemInfo.DisplayVersion
    $osBuild = [string]$script:T4WSystemInfo.BuildFull
    $osArchitecture = if ($null -ne $os) { ([string]$os.OSArchitecture).Trim() } else { [string]$env:PROCESSOR_ARCHITECTURE }
    $installDate = if ($null -ne $os) { ConvertTo-T4WSpecDateTime -Value $os.InstallDate } else { $null }
    $lastBoot = if ($null -ne $os) { ConvertTo-T4WSpecDateTime -Value $os.LastBootUpTime } else { $null }
    $uptime = if ($null -ne $lastBoot) { Format-T4WUptime -Milliseconds ([long]((Get-Date) - $lastBoot).TotalMilliseconds) } else { 'Unknown' }

    $memoryTypes = @($memoryModules | Where-Object { $_.Type -ne 'Unknown' } | ForEach-Object { $_.Type } | Select-Object -Unique)
    $memorySpeeds = @($memoryModules | Where-Object { $_.Speed -gt 0 } | ForEach-Object { $_.Speed } | Select-Object -Unique)
    $typeSummary = if ($memoryTypes.Count -gt 0) { $memoryTypes -join ', ' } else { 'Unknown' }
    $speedSummary = if ($memorySpeeds.Count -gt 0) { (@($memorySpeeds | Sort-Object) -join ' / ') + ' MT/s' } else { 'Unknown' }

    $snapshot = [pscustomobject]@{
        GeneratedAt = Get-Date
        System = [pscustomobject]@{
            Manufacturer = $manufacturer
            Model        = $model
            SystemType   = if ($null -ne $computer) { Get-T4WSpecComputerType -Value $computer.PCSystemType } else { 'Unknown' }
            Chassis      = if ($null -ne $chassisType) { $chassisType } else { 'Unknown' }
            ChassisManufacturer = if ($null -ne $enclosure) { ([string]$enclosure.Manufacturer).Trim() } else { '' }
            Serial       = $serial
            Uuid         = $uuid
            BoardSerial  = $boardSerial
            BiosSerial   = $biosSerial
        }
        Os = [pscustomobject]@{
            Name         = $osName
            Edition      = $script:T4WSystemInfo.Edition
            Version      = $osVersion
            Build        = $osBuild
            Architecture = $osArchitecture
            InstallDate  = $installDate
            LastBoot     = $lastBoot
            Uptime       = $uptime
            WindowsDir   = if ($null -ne $os) { ([string]$os.WindowsDirectory).Trim() } else { '' }
            SystemDrive  = [string]$env:SystemDrive
            DirectX      = $directXVersion
        }
        Firmware = [pscustomobject]@{
            BiosVendor  = if ($null -ne $bios) { ([string]$bios.Manufacturer).Trim() } else { 'Unknown' }
            BiosVersion = if ($null -ne $bios) { ([string]$bios.SMBIOSBIOSVersion).Trim() } else { 'Unknown' }
            BiosDate    = if ($null -ne $bios) { Format-T4WSpecDate -Value $bios.ReleaseDate } else { 'Unknown' }
            BiosSerial  = $biosSerial
            BoardVendor = if ($null -ne $board) { ([string]$board.Manufacturer).Trim() } else { 'Unknown' }
            BoardProduct = if ($null -ne $board) { ([string]$board.Product).Trim() } else { 'Unknown' }
            BoardVersion = if ($null -ne $board) { ([string]$board.Version).Trim() } else { '' }
            BoardSerial  = $boardSerial
            SecureBoot   = $security.SecureBoot.State
            Tpm          = $security.Tpm
        }
        Processors = @($processorList)
        Memory = [pscustomobject]@{
            TotalBytes   = $memoryTotal
            ModuleCount  = $memoryModules.Count
            SlotCount    = $slotCount
            MaxCapacity  = $maxMemory
            TypeSummary  = $typeSummary
            SpeedSummary = $speedSummary
            Modules      = @($memoryModules)
        }
        Graphics = @($graphics)
        Monitors = @($monitors)
        Storage = [pscustomobject]@{
            Disks = @($disks)
            Volumes = @($volumes)
            ReliabilityNote = 'Windows Storage health is shown. Detailed temperature, wear, and error counters may require administrator rights or drive-vendor tools.'
        }
        Network = @($network)
        Audio = @($audio)
        Battery = $battery
        Thermal = [pscustomobject]@{ Zones = @($thermal); Available = ($thermal.Count -gt 0); Note = if ($thermal.Count -gt 0) { 'ACPI thermal zone readings as exposed by the firmware.' } else { 'No reliable ACPI thermal zone is exposed on this PC. Temperatures and fan speeds require vendor sensor drivers and are not read by Tweak4Windows.' } }
        Security = $security
        Errors = @($errors)
    }
    return $snapshot
}

function Get-T4WSystemSpecs {
    param([switch]$Force)
    if (-not $Force -and $null -ne $script:T4WSpecsCache -and ((Get-Date) - $script:T4WSpecsCacheAt).TotalSeconds -lt $script:T4WSpecsCacheSeconds) {
        return $script:T4WSpecsCache
    }
    $snapshot = Get-T4WSpecsSnapshot
    $script:T4WSpecsCache = $snapshot
    $script:T4WSpecsCacheAt = Get-Date
    return $snapshot
}

function Clear-T4WSpecsCache {
    $script:T4WSpecsCache = $null
    $script:T4WSpecsCacheAt = [datetime]::MinValue
}

function Get-T4WSpecsReport {
    param($Specs, [switch]$IncludeIdentifiers)

    $lines = @()
    $lines += ('Tweak4Windows ' + $script:T4WVersion + ' system specifications')
    $lines += ('Generated: ' + ([datetime]$Specs.GeneratedAt).ToString('yyyy-MM-dd HH:mm:ss'))
    $lines += ('Identifiers: ' + $(if ($IncludeIdentifiers) { 'included' } else { 'hidden' }))
    $lines += ''

    $lines += 'System'
    $lines += ('  Manufacturer: ' + $Specs.System.Manufacturer)
    $lines += ('  Model: ' + $Specs.System.Model)
    $lines += ('  System type: ' + $Specs.System.SystemType)
    $lines += ('  Chassis: ' + $Specs.System.Chassis)
    if ($IncludeIdentifiers) {
        $lines += ('  Serial number: ' + $Specs.System.Serial)
        $lines += ('  Hardware UUID: ' + $Specs.System.Uuid)
    }
    $lines += ''

    $lines += 'Windows'
    $lines += ('  Edition: ' + $Specs.Os.Name)
    $lines += ('  Version: ' + $Specs.Os.Version)
    $lines += ('  Build: ' + $Specs.Os.Build)
    $lines += ('  Architecture: ' + $Specs.Os.Architecture)
    $lines += ('  Installed: ' + $(if ($null -ne $Specs.Os.InstallDate) { $Specs.Os.InstallDate.ToString('yyyy-MM-dd') } else { 'Unavailable' }))
    $lines += ('  Last boot: ' + $(if ($null -ne $Specs.Os.LastBoot) { $Specs.Os.LastBoot.ToString('yyyy-MM-dd HH:mm') } else { 'Unavailable' }))
    $lines += ('  Uptime: ' + $Specs.Os.Uptime)
    $lines += ('  DirectX: ' + $Specs.Os.DirectX)
    $lines += ''

    $lines += 'Firmware'
    $lines += ('  BIOS: ' + $Specs.Firmware.BiosVendor + ' ' + $Specs.Firmware.BiosVersion + ' (' + $Specs.Firmware.BiosDate + ')')
    $lines += ('  Board: ' + $Specs.Firmware.BoardVendor + ' ' + $Specs.Firmware.BoardProduct + ' ' + $Specs.Firmware.BoardVersion)
    $lines += ('  Secure Boot: ' + $Specs.Firmware.SecureBoot)
    $lines += ('  TPM: ' + $Specs.Firmware.Tpm.State)
    $lines += ''

    $lines += 'Processor'
    if (@($Specs.Processors).Count -eq 0) { $lines += '  Unavailable' }
    foreach ($processor in @($Specs.Processors)) {
        $lines += ('  ' + $processor.Name)
        $lines += ('    Cores / threads: ' + $processor.Cores + ' / ' + $processor.Threads)
        $lines += ('    Max clock: ' + ('{0:0.00} GHz' -f ($processor.MaxClockMHz / 1000.0)))
        $lines += ('    Cache: L2 ' + [math]::Round($processor.L2KB / 1024.0, 1) + ' MB, L3 ' + [math]::Round($processor.L3KB / 1024.0, 1) + ' MB')
        $lines += ('    Socket: ' + $processor.Socket + '   Architecture: ' + $processor.Architecture)
        $lines += ('    Address width: ' + $processor.AddressWidth + '-bit')
    }
    $lines += ''

    $lines += 'Memory'
    $lines += ('  Installed: ' + (Format-T4WBytes -Bytes $Specs.Memory.TotalBytes) + ' in ' + $Specs.Memory.ModuleCount + ' module(s)')
    $lines += ('  Type: ' + $Specs.Memory.TypeSummary + '   Speed: ' + $Specs.Memory.SpeedSummary)
    if ($Specs.Memory.SlotCount -gt 0) { $lines += ('  Slots: ' + $Specs.Memory.ModuleCount + ' used of ' + $Specs.Memory.SlotCount) }
    if ($Specs.Memory.MaxCapacity -gt 0) { $lines += ('  Maximum: ' + (Format-T4WBytes -Bytes $Specs.Memory.MaxCapacity)) }
    foreach ($module in @($Specs.Memory.Modules)) {
        $identifier = if ($IncludeIdentifiers -and -not [string]::IsNullOrWhiteSpace($module.Serial)) { ' [serial ' + $module.Serial + ']' } else { '' }
        $lines += ('  Module ' + $module.Slot + ': ' + (Format-T4WBytes -Bytes $module.Capacity) + ' ' + $module.Type + ' ' + $module.Speed + ' MT/s ' + $module.FormFactor + ' ' + $module.Manufacturer + ' ' + $module.PartNumber + $identifier)
    }
    $lines += ''

    $lines += 'Graphics'
    if (@($Specs.Graphics).Count -eq 0) { $lines += '  Unavailable' }
    foreach ($gpu in @($Specs.Graphics)) {
        $vram = if ($gpu.VramBytes -gt 0) { Format-T4WBytes -Bytes $gpu.VramBytes + $(if ($gpu.VramExact) { '' } else { ' reported' }) } else { 'Not reported' }
        $display = if ($gpu.Width -gt 0) { ([string]$gpu.Width + ' x ' + $gpu.Height + ' @ ' + $gpu.RefreshRate + ' Hz') } else { 'No active display reported' }
        $lines += ('  ' + $gpu.Name + '   VRAM: ' + $vram + '   Driver: ' + $gpu.DriverVersion + ' (' + $gpu.DriverDate + ')')
        $lines += ('    Display: ' + $display)
    }
    if (@($Specs.Monitors).Count -gt 0) {
        $lines += '  Monitors:'
        foreach ($monitor in @($Specs.Monitors)) {
            $serial = if ($IncludeIdentifiers -and -not [string]::IsNullOrWhiteSpace($monitor.Serial)) { ' [serial ' + $monitor.Serial + ']' } else { '' }
            $lines += ('    ' + $monitor.Manufacturer + ' ' + $monitor.Name + ' (' + $monitor.Year + ')' + $serial)
        }
    }
    $lines += ''

    $lines += 'Storage'
    if (@($Specs.Storage.Disks).Count -eq 0) { $lines += '  No physical disk inventory available.' }
    foreach ($disk in @($Specs.Storage.Disks)) {
        $identifier = if ($IncludeIdentifiers -and -not [string]::IsNullOrWhiteSpace($disk.Serial)) { ' [serial ' + $disk.Serial + ']' } else { '' }
        $lines += ('  ' + $disk.Name + ': ' + (Format-T4WBytes -Bytes $disk.Size) + ' ' + $disk.Media + ' ' + $disk.Bus + ' health=' + $disk.Health + ' firmware=' + $disk.Firmware + $identifier)
    }
    foreach ($volume in @($Specs.Storage.Volumes)) {
        $lines += ('  Volume ' + $volume.Drive + ': ' + $volume.Label + ' ' + $volume.FileSystem + ' ' + (Format-T4WBytes -Bytes $volume.Free) + ' free of ' + (Format-T4WBytes -Bytes $volume.Size))
    }
    $lines += ('  Note: ' + $Specs.Storage.ReliabilityNote)
    $lines += ''

    $lines += 'Network'
    if (@($Specs.Network).Count -eq 0) { $lines += '  No physical network adapter inventory available.' }
    foreach ($adapter in @($Specs.Network)) {
        $lines += ('  ' + $adapter.Name + ' (' + $adapter.Description + ')')
        $lines += ('    Status: ' + $adapter.Status + '   Link: ' + $adapter.Speed + '   Type: ' + $adapter.AdapterType)
        if ($IncludeIdentifiers) { $lines += ('    MAC: ' + $adapter.Mac) }
        if (@($adapter.IPv4).Count -gt 0) { $lines += ('    IPv4: ' + (@($adapter.IPv4) -join ', ')) }
        if (@($adapter.IPv6).Count -gt 0) { $lines += ('    IPv6: ' + (@($adapter.IPv6) -join ', ')) }
        if (@($adapter.Gateway).Count -gt 0) { $lines += ('    Gateway: ' + (@($adapter.Gateway) -join ', ')) }
        if ($null -ne $adapter.Dhcp) { $lines += ('    DHCP: ' + $(if ($adapter.Dhcp) { 'Yes' } else { 'No' })) }
    }
    $lines += ''

    $lines += 'Audio'
    if (@($Specs.Audio).Count -eq 0) { $lines += '  No audio devices reported.' }
    foreach ($device in @($Specs.Audio)) {
        $lines += ('  ' + $device.Name + ' - ' + $device.Manufacturer + ' (' + $device.Status + ')')
    }
    $lines += ''

    $lines += 'Power'
    if ($null -eq $Specs.Battery) {
        $lines += '  No battery detected. This is normal on a desktop.'
    } else {
        $lines += ('  Battery: ' + $Specs.Battery.Name)
        $lines += ('  Charge: ' + $(if ($null -ne $Specs.Battery.Charge) { [string]$Specs.Battery.Charge + '%' } else { 'Unknown' }) + '   Status: ' + $Specs.Battery.Status)
        if ($Specs.Battery.DesignCapacity -gt 0) { $lines += ('  Design capacity: ' + $Specs.Battery.DesignCapacity + ' mWh') }
        if ($Specs.Battery.FullCapacity -gt 0) { $lines += ('  Full charge capacity: ' + $Specs.Battery.FullCapacity + ' mWh') }
        if ($null -ne $Specs.Battery.HealthPercent) { $lines += ('  Battery health: ' + $Specs.Battery.HealthPercent + '%') }
        if ($null -ne $Specs.Battery.CycleCount) { $lines += ('  Cycle count: ' + $Specs.Battery.CycleCount) }
    }
    $lines += ''

    $lines += 'Security'
    foreach ($row in @($Specs.Security.Posture)) {
        $lines += ('  ' + $row.Label + ': ' + $row.Value)
    }
    $lines += ('  Virtualization-based security: ' + $(if ($Specs.Security.Vbs.Available) { $Specs.Security.Vbs.Status } else { 'Unavailable' }))
    $lines += ''

    $lines += 'Thermal'
    if ($Specs.Thermal.Available) {
        foreach ($zone in @($Specs.Thermal.Zones)) { $lines += ('  ' + $zone.Zone + ': ' + $zone.Temperature + ' C') }
    } else {
        $lines += ('  ' + $Specs.Thermal.Note)
    }

    if (@($Specs.Errors).Count -gt 0) {
        $lines += ''
        $lines += 'Unavailable fields'
        foreach ($errorText in @($Specs.Errors)) { $lines += ('  ' + [string]$errorText) }
    }

    return ($lines -join [Environment]::NewLine)
}
