# HealthIndex.ps1 - part of Tweak4Windows
# A transparent, read-only health index built from measurable Windows signals.
# Every check has an explicit weight, a 0..1 score, and an explanation. Missing
# checks are excluded from the weighted mean and lower the reported coverage.

$script:T4WHealthIndexCache = $null
$script:T4WHealthIndexCacheAt = [datetime]::MinValue
$script:T4WHealthIndexCacheSeconds = 30
$script:T4WSecuritySnapshotCache = $null
$script:T4WSecuritySnapshotAt = [datetime]::MinValue
$script:T4WHealthIndexGroups = @(
    [pscustomobject]@{ Id = 'performance'; Name = 'Performance'; Weight = 250 },
    [pscustomobject]@{ Id = 'stability';   Name = 'Stability';   Weight = 300 },
    [pscustomobject]@{ Id = 'security';    Name = 'Security';    Weight = 250 },
    [pscustomobject]@{ Id = 'maintenance'; Name = 'Maintenance'; Weight = 200 }
)

function Limit-T4WHealthScore {
    param([object]$Score)
    if ($null -eq $Score) { return $null }
    try {
        $value = [double]$Score
        if ([double]::IsNaN($value) -or [double]::IsInfinity($value)) { return $null }
        if ($value -lt 0) { return 0.0 }
        if ($value -gt 1) { return 1.0 }
        return $value
    } catch {
        return $null
    }
}

function Get-T4WHealthGrade {
    param([int]$Score, [int]$Coverage = 100)
    $label = if ($Score -ge 900) { 'Excellent' }
        elseif ($Score -ge 800) { 'Good' }
        elseif ($Score -ge 700) { 'Fair' }
        elseif ($Score -ge 600) { 'Needs attention' }
        else { 'At risk' }
    if ($Coverage -lt 70) { $label += ' (partial)' }
    return $label
}

function New-T4WHealthCheck {
    param(
        [string]$Id,
        [string]$Group,
        [string]$Label,
        [int]$Weight,
        [object]$Score = $null,
        [string]$Value = 'Unavailable',
        [string]$Detail = '',
        [string]$Advice = '',
        [string]$Source = ''
    )
    $clean = Limit-T4WHealthScore -Score $Score
    $status = if ($null -eq $clean) { 'unavailable' }
        elseif ($clean -ge 0.85) { 'good' }
        elseif ($clean -ge 0.55) { 'watch' }
        else { 'attention' }
    return [pscustomobject]@{
        Id     = $Id
        Group  = $Group
        Label  = $Label
        Weight = $Weight
        Score  = $clean
        Value  = $Value
        Detail = $Detail
        Advice = $Advice
        Source = $Source
        Status = $status
    }
}

function Get-T4WProcessorLoadPercent {
    try {
        $values = @(Get-CimInstance -ClassName Win32_Processor -OperationTimeoutSec 8 -ErrorAction Stop |
            ForEach-Object { [double]$_.LoadPercentage })
        if ($values.Count -gt 0) {
            return [math]::Min(100.0, [math]::Max(0.0, (($values | Measure-Object -Average).Average)))
        }
    } catch { }
    return $null
}

function Get-T4WEventCountSafe {
    param(
        [string]$LogName,
        [int[]]$Id = @(),
        [int]$Level = 0,
        [int]$Days = 7,
        [int]$MaxEvents = 100
    )
    $filter = @{
        LogName   = $LogName
        StartTime = (Get-Date).AddDays(-1 * $Days)
    }
    if (@($Id).Count -gt 0) { $filter['Id'] = @($Id) }
    if ($Level -gt 0) { $filter['Level'] = $Level }
    try {
        $events = @(Get-WinEvent -FilterHashtable $filter -MaxEvents $MaxEvents -ErrorAction Stop)
        return $events.Count
    } catch {
        $message = [string]$_.Exception.Message
        if ($message -match 'No events were found|No matching events') { return 0 }
        return $null
    }
}

function Get-T4WSecuritySnapshot {
    param([switch]$Force)

    $cache = $script:T4WSecuritySnapshotCache
    $cacheAt = $script:T4WSecuritySnapshotAt
    if (-not $Force -and $null -ne $cache -and ((Get-Date) - $cacheAt).TotalSeconds -lt 30) {
        return $cache
    }

    # Antivirus: Security Center gives us all registered AV products. The
    # scanner-enabled bit is 0x1000 in the documented productState bitmask.
    $av = [pscustomobject]@{
        Available = $false
        Enabled   = $null
        Name      = ''
        Products  = @()
        Source    = ''
        Detail    = 'Windows Security Center did not return an antivirus product.'
    }
    try {
        $products = @(Get-CimInstance -Namespace 'root\SecurityCenter2' -ClassName AntiVirusProduct -ErrorAction Stop)
        if ($products.Count -gt 0) {
            $items = @()
            foreach ($product in $products) {
                $state = 0
                try { $state = [uint32]$product.productState } catch { }
                $items += [pscustomobject]@{
                    Name    = [string]$product.displayName
                    Enabled = (($state -band 0x1000) -ne 0)
                    State   = $state
                }
            }
            $active = @($items | Where-Object { $_.Enabled })
            $names = if ($active.Count -gt 0) { @($active | ForEach-Object { $_.Name }) } else { @($items | ForEach-Object { $_.Name }) }
            $av = [pscustomobject]@{
                Available = $true
                Enabled   = ($active.Count -gt 0)
                Name      = ((@($names) | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) }) -join ', ')
                Products  = @($items)
                Source    = 'Windows Security Center'
                Detail    = if ($active.Count -gt 0) { 'At least one registered antivirus product reports real-time protection on.' } else { 'Antivirus products are registered, but none report real-time protection on.' }
            }
        }
    } catch {
        $av.Detail = ('Windows Security Center: ' + $_.Exception.Message)
    }
    if (-not $av.Available) {
        try {
            $defender = Get-MpComputerStatus -ErrorAction Stop
            $av = [pscustomobject]@{
                Available = $true
                Enabled   = [bool]$defender.RealTimeProtectionEnabled
                Name      = 'Microsoft Defender'
                Products  = @([pscustomobject]@{ Name = 'Microsoft Defender'; Enabled = [bool]$defender.RealTimeProtectionEnabled; State = 0 })
                Source    = 'Microsoft Defender status'
                Detail    = 'Microsoft Defender reports its own real-time protection state.'
            }
        } catch { }
    }

    $firewallProfiles = @()
    $firewallAvailable = $false
    foreach ($profileName in @('DomainProfile', 'StandardProfile', 'PublicProfile')) {
        $path = 'SYSTEM\CurrentControlSet\Services\SharedAccess\Parameters\FirewallPolicy\' + $profileName
        try {
            $key = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($path)
            if ($null -ne $key) {
                try {
                    $value = $key.GetValue('EnableFirewall', $null)
                    if ($null -ne $value) {
                        $firewallProfiles += [pscustomobject]@{ Name = $profileName; Enabled = ([int]$value -eq 1) }
                        $firewallAvailable = $true
                    }
                } finally { $key.Close() }
            }
        } catch { }
    }
    if (-not $firewallAvailable) {
        try {
            foreach ($profile in @(Get-NetFirewallProfile -ErrorAction Stop)) {
                $firewallProfiles += [pscustomobject]@{ Name = [string]$profile.Name; Enabled = [bool]$profile.Enabled }
            }
            $firewallAvailable = ($firewallProfiles.Count -gt 0)
        } catch { }
    }
    $enabledFirewall = @($firewallProfiles | Where-Object { $_.Enabled }).Count
    $firewall = [pscustomobject]@{
        Available = $firewallAvailable
        Profiles  = @($firewallProfiles)
        Enabled   = $enabledFirewall
        Total     = $firewallProfiles.Count
        AllOn     = ($firewallAvailable -and $firewallProfiles.Count -gt 0 -and $enabledFirewall -eq $firewallProfiles.Count)
        Detail    = if ($firewallAvailable) { ([string]$enabledFirewall + ' of ' + $firewallProfiles.Count + ' firewall profiles on.') } else { 'Firewall profile state could not be read.' }
    }

    $uac = [pscustomobject]@{ Available = $false; Enabled = $null; Detail = 'UAC state could not be read.' }
    try {
        $key = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System')
        if ($null -ne $key) {
            try {
                $value = $key.GetValue('EnableLUA', $null)
                if ($null -ne $value) {
                    $uac = [pscustomobject]@{ Available = $true; Enabled = ([int]$value -eq 1); Detail = 'User Account Control is controlled by EnableLUA.' }
                }
            } finally { $key.Close() }
        }
    } catch { }

    $secureBoot = [pscustomobject]@{ Available = $false; Applicable = $false; Enabled = $null; State = 'Unavailable'; Detail = 'Secure Boot state could not be read.' }
    try {
        $path = 'HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\State'
        if (Test-Path -LiteralPath $path) {
            $state = Get-ItemProperty -Path $path -Name 'UEFISecureBootEnabled' -ErrorAction Stop
            if ($state.PSObject.Properties.Name -contains 'UEFISecureBootEnabled') {
                $enabled = ([int]$state.UEFISecureBootEnabled -eq 1)
                $secureBoot = [pscustomobject]@{
                    Available  = $true
                    Applicable = $true
                    Enabled    = $enabled
                    State      = if ($enabled) { 'On' } else { 'Off' }
                    Detail     = 'UEFI Secure Boot state from the Windows Secure Boot policy store.'
                }
            }
        } else {
            $secureBoot = [pscustomobject]@{
                Available  = $false
                Applicable = $false
                Enabled    = $null
                State      = 'Not applicable'
                Detail     = 'The UEFI Secure Boot policy store is not present. This PC may use legacy firmware.'
            }
        }
    } catch {
        $secureBoot = [pscustomobject]@{
            Available  = $false
            Applicable = $false
            Enabled    = $null
            State      = 'Unavailable'
            Detail     = ('Secure Boot state could not be read: ' + $_.Exception.Message)
        }
    }

    $tpm = [pscustomobject]@{ Available = $false; Present = $null; Ready = $null; State = 'Needs administrator'; Version = ''; Detail = 'TPM details require an elevated Tweak4Windows session.' }
    if ($script:T4WIsAdmin) {
        try {
            $tpmInfo = Get-CimInstance -Namespace 'root\cimv2\Security\MicrosoftTpm' -ClassName Win32_Tpm -OperationTimeoutSec 8 -ErrorAction Stop | Select-Object -First 1
            if ($null -ne $tpmInfo) {
                $ready = [bool]$tpmInfo.IsEnabled_InitialValue -and [bool]$tpmInfo.IsActivated_InitialValue
                $tpm = [pscustomobject]@{
                    Available = $true
                    Present   = $true
                    Ready     = $ready
                    State     = if ($ready) { 'Ready' } else { 'Present, not ready' }
                    Version   = ([string]$tpmInfo.SpecVersion).Trim()
                    Detail    = 'TPM status from Win32_Tpm.'
                }
            } else {
                $tpm = [pscustomobject]@{ Available = $true; Present = $false; Ready = $null; State = 'Not present'; Version = ''; Detail = 'No TPM instance was returned.' }
            }
        } catch {
            $tpm = [pscustomobject]@{ Available = $false; Present = $null; Ready = $null; State = 'Unavailable'; Version = ''; Detail = ('TPM query failed: ' + $_.Exception.Message) }
        }
    }

    $vbs = [pscustomobject]@{ Available = $false; Status = ''; Running = @(); Detail = 'Device Guard information is unavailable on this edition.' }
    try {
        $deviceGuard = Get-CimInstance -Namespace 'root\cimv2' -ClassName Win32_DeviceGuard -OperationTimeoutSec 8 -ErrorAction Stop | Select-Object -First 1
        if ($null -ne $deviceGuard) {
            $statusCode = [int]$deviceGuard.VirtualizationBasedSecurityStatus
            $statusText = switch ($statusCode) {
                2 { 'Running' }
                1 { 'Enabled, not running' }
                0 { 'Off' }
                default { 'Unknown' }
            }
            $vbs = [pscustomobject]@{
                Available = $true
                Status    = $statusText
                Running   = @($deviceGuard.SecurityServicesRunning)
                Detail    = 'Virtualization-based security status from Win32_DeviceGuard.'
            }
        }
    } catch { }

    $posture = @(
        [pscustomobject]@{
            Label  = 'Antivirus'
            Value  = if ($av.Available) { if ($av.Enabled) { if ([string]::IsNullOrWhiteSpace($av.Name)) { 'Active' } else { $av.Name } } else { 'Off' } } else { 'Unavailable' }
            Tone   = if ($av.Available) { if ($av.Enabled) { 'good' } else { 'danger' } } else { 'dim' }
            Detail = $av.Detail
        },
        [pscustomobject]@{
            Label  = 'Firewall'
            Value  = if ($firewall.Available) { if ($firewall.AllOn) { 'All profiles on' } elseif ($firewall.Enabled -gt 0) { [string]$firewall.Enabled + ' of ' + $firewall.Total + ' on' } else { 'Off' } } else { 'Unavailable' }
            Tone   = if ($firewall.Available) { if ($firewall.AllOn) { 'good' } elseif ($firewall.Enabled -gt 0) { 'watch' } else { 'danger' } } else { 'dim' }
            Detail = $firewall.Detail
        },
        [pscustomobject]@{
            Label  = 'Secure Boot'
            Value  = $secureBoot.State
            Tone   = if (-not $secureBoot.Available) { 'dim' } elseif ($secureBoot.Enabled) { 'good' } else { 'danger' }
            Detail = $secureBoot.Detail
        },
        [pscustomobject]@{
            Label  = 'User Account Control'
            Value  = if ($uac.Available) { if ($uac.Enabled) { 'On' } else { 'Off' } } else { 'Unknown' }
            Tone   = if ($uac.Available) { if ($uac.Enabled) { 'good' } else { 'danger' } } else { 'dim' }
            Detail = $uac.Detail
        },
        [pscustomobject]@{
            Label  = 'TPM'
            Value  = $tpm.State
            Tone   = if ($tpm.Available) { if ($tpm.Ready) { 'good' } elseif ($tpm.Present -eq $false) { 'watch' } else { 'dim' } } else { 'dim' }
            Detail = $tpm.Detail
        }
    )

    $result = [pscustomobject]@{
        Antivirus = $av
        Firewall  = $firewall
        Uac       = $uac
        SecureBoot = $secureBoot
        Tpm       = $tpm
        Vbs       = $vbs
        Posture   = @($posture)
    }
    $script:T4WSecuritySnapshotCache = $result
    $script:T4WSecuritySnapshotAt = Get-Date
    return $result
}

function Get-T4WStorageHealthSnapshot {
    $disks = @()
    $errors = @()
    # The Storage namespace is much faster than the Get-PhysicalDisk cmdlet;
    # use it first so a dashboard refresh does not wait on module startup.
    try {
        $physical = @(Get-CimInstance -Namespace 'root\Microsoft\Windows\Storage' -ClassName MSFT_PhysicalDisk -OperationTimeoutSec 8 -ErrorAction Stop)
        foreach ($disk in $physical) {
            $healthCode = [int]$disk.HealthStatus
            $healthText = switch ($healthCode) { 0 { 'Healthy' } 1 { 'Warning' } 2 { 'Unhealthy' } default { 'Unknown' } }
            $mediaText = switch ([int]$disk.MediaType) { 3 { 'HDD' } 4 { 'SSD' } 5 { 'SCM' } default { 'Unspecified' } }
            $busText = switch ([int]$disk.BusType) { 3 { 'ATA' } 7 { 'USB' } 8 { 'RAID' } 11 { 'SATA' } 17 { 'NVMe' } default { 'Other' } }
            $disks += [pscustomobject]@{
                Name   = [string]$disk.FriendlyName
                Media  = $mediaText
                Bus    = $busText
                Health = $healthText
                Size   = [long]$disk.Size
            }
        }
    } catch {
        $errors += $_.Exception.Message
    }
    if ($disks.Count -eq 0) {
        try {
            $physical = @(Get-PhysicalDisk -ErrorAction Stop)
            foreach ($disk in $physical) {
                try {
                    $disks += [pscustomobject]@{
                        Name   = [string]$disk.FriendlyName
                        Media  = [string]$disk.MediaType
                        Bus    = [string]$disk.BusType
                        Health = [string]$disk.HealthStatus
                        Size   = [long]$disk.Size
                    }
                } catch { }
            }
        } catch {
            $errors += $_.Exception.Message
        }
    }
    $known = @($disks | Where-Object { $_.Health -in @('Healthy', 'Warning', 'Unhealthy') })
    $warning = @($known | Where-Object { $_.Health -eq 'Warning' }).Count
    $unhealthy = @($known | Where-Object { $_.Health -eq 'Unhealthy' }).Count
    $available = ($known.Count -gt 0)
    $score = $null
    if ($available) {
        if ($unhealthy -gt 0) { $score = 0.0 }
        elseif ($warning -gt 0) { $score = 0.4 }
        else { $score = 1.0 }
    }
    return [pscustomobject]@{
        Available = $available
        Disks     = @($disks)
        Warnings  = $warning
        Unhealthy = $unhealthy
        Score     = $score
        Errors    = @($errors)
        Detail    = if ($available) { ([string]$known.Count + ' physical disk(s) reported; ' + $warning + ' warning(s), ' + $unhealthy + ' unhealthy.') } else { 'Windows Storage did not return a health status for any physical disk.' }
    }
}

function Get-T4WPendingRebootSnapshot {
    $cbs = $false
    $wu = $false
    $available = $true
    try { $cbs = Test-Path -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending' } catch { $available = $false }
    try { $wu = Test-Path -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired' } catch { $available = $false }
    $pending = ($cbs -or $wu)
    $parts = @()
    if ($cbs) { $parts += 'component servicing' }
    if ($wu) { $parts += 'Windows Update' }
    return [pscustomobject]@{
        Available = $available
        Pending   = if ($available) { $pending } else { $null }
        Cbs       = $cbs
        Wu        = $wu
        Detail    = if (-not $available) { 'Pending-reboot flags could not be read.' } elseif ($pending) { 'A restart is pending for ' + ($parts -join ' and ') + '.' } else { 'No component-servicing or Windows Update restart is pending.' }
    }
}

function New-T4WHealthGroupResult {
    param($Definition, [object[]]$Checks)
    $groupChecks = @($Checks | Where-Object { $_.Group -eq $Definition.Id })
    $weight = 0
    $availableWeight = 0
    $earned = 0.0
    foreach ($check in $groupChecks) {
        $weight += [int]$check.Weight
        if ($null -ne $check.Score) {
            $availableWeight += [int]$check.Weight
            $earned += ([double]$check.Score * [int]$check.Weight)
        }
    }
    $ratio = if ($availableWeight -gt 0) { $earned / $availableWeight } else { $null }
    return [pscustomobject]@{
        Id              = $Definition.Id
        Name            = $Definition.Name
        Weight          = [int]$Definition.Weight
        CheckWeight     = $weight
        AvailableWeight = $availableWeight
        Ratio           = $ratio
        Points          = if ($null -ne $ratio) { [int][math]::Round($ratio * [int]$Definition.Weight) } else { $null }
        Coverage        = if ($weight -gt 0) { [int][math]::Round(($availableWeight / $weight) * 100) } else { 0 }
        Checks          = @($groupChecks)
    }
}

function New-T4WHealthIndex {
    param([object[]]$Checks)

    $allChecks = @($Checks)
    $totalWeight = 0
    $availableWeight = 0
    $earned = 0.0
    foreach ($check in $allChecks) {
        $weight = [int]$check.Weight
        if ($weight -le 0) { continue }
        $totalWeight += $weight
        if ($null -ne $check.Score) {
            $availableWeight += $weight
            $earned += ([double]$check.Score * $weight)
        }
    }

    $overall = if ($availableWeight -gt 0) { [int][math]::Round(($earned / $availableWeight) * 1000.0) } else { $null }
    $coverage = if ($totalWeight -gt 0) { [int][math]::Round(($availableWeight / $totalWeight) * 100) } else { 0 }
    $groups = @()
    foreach ($definition in @($script:T4WHealthIndexGroups)) {
        $groups += (New-T4WHealthGroupResult -Definition $definition -Checks $allChecks)
    }

    $attention = @($allChecks | Where-Object { $_.Status -in @('attention', 'watch') } |
        Sort-Object @{ Expression = { if ($null -eq $_.Score) { 0 } else { ([int]$_.Weight) * (1.0 - [double]$_.Score) } }; Descending = $true })

    return [pscustomobject]@{
        Score          = $overall
        Grade          = if ($null -ne $overall) { Get-T4WHealthGrade -Score $overall -Coverage $coverage } else { 'Unavailable' }
        Coverage       = $coverage
        TotalWeight    = $totalWeight
        AvailableWeight = $availableWeight
        Groups         = @($groups)
        Checks         = @($allChecks)
        Attention      = @($attention)
        GeneratedAt    = Get-Date
        IsPartial      = ($coverage -lt 100)
    }
}

function Get-T4WHealthChecks {
    param([switch]$UseSnapshotCpu, [object]$CpuPercent = $null)
    $snapshot = Get-T4WHealthSnapshot
    $security = Get-T4WSecuritySnapshot
    $storage = Get-T4WStorageHealthSnapshot
    $reboot = Get-T4WPendingRebootSnapshot
    $checks = @()

    $cpu = $null
    $cpuIsAverage = ($null -ne $CpuPercent)
    if ($null -ne $CpuPercent) {
        try { $cpu = [double]$CpuPercent } catch { $cpu = $null }
    }
    if ($null -eq $cpu -and $UseSnapshotCpu) { $cpu = $snapshot.CpuPercent }
    if ($null -eq $cpu) { $cpu = Get-T4WProcessorLoadPercent }
    if ($null -eq $cpu) { $cpu = $snapshot.CpuPercent }
    $cpuScore = $null
    if ($null -ne $cpu) {
        $cpuScore = if ($cpu -le 20) { 1.0 } elseif ($cpu -le 40) { 0.85 } elseif ($cpu -le 65) { 0.55 } elseif ($cpu -le 85) { 0.25 } else { 0.0 }
    }
    $checks += New-T4WHealthCheck -Id 'performance-cpu' -Group 'performance' -Label 'Processor load' -Weight 100 -Score $cpuScore `
        -Value $(if ($null -ne $cpu) { ('{0:0}%' -f $cpu) } else { 'Unavailable' }) `
        -Detail $(if ($null -ne $snapshot.Cores -and [int]$snapshot.Cores -gt 0) {
            ($(if ($cpuIsAverage) { 'Recent processor load across ' } else { 'Current processor load across ' }) + $snapshot.Cores + ' logical cores.')
        } else { 'Recent processor load.' }) `
        -Advice 'Open Task Manager and review processes if this stays high while the PC is idle.' `
        -Source 'Win32_Processor load percentage'

    $memoryScore = $null
    $memoryDetail = 'Physical memory information is unavailable.'
    $memoryValue = 'Unavailable'
    if ([long]$snapshot.TotalMemory -gt 0) {
        $availablePercent = ([double]$snapshot.FreeMemory / [double]$snapshot.TotalMemory) * 100.0
        $usedPercent = 100.0 - $availablePercent
        $memoryScore = if ($availablePercent -ge 30) { 1.0 } elseif ($availablePercent -ge 20) { 0.8 } elseif ($availablePercent -ge 12) { 0.5 } elseif ($availablePercent -ge 6) { 0.2 } else { 0.0 }
        $memoryValue = ('{0:0}% used' -f $usedPercent)
        $memoryDetail = (Format-T4WBytes -Bytes ([long]$snapshot.UsedMemory) + ' used of ' + (Format-T4WBytes -Bytes ([long]$snapshot.TotalMemory)) + '; ' + ('{0:0}' -f $availablePercent) + '% available.')
    }
    $checks += New-T4WHealthCheck -Id 'performance-memory' -Group 'performance' -Label 'Memory headroom' -Weight 80 -Score $memoryScore `
        -Value $memoryValue -Detail $memoryDetail `
        -Advice 'Close unused applications or add memory if available memory stays under 10%.' `
        -Source 'GlobalMemoryStatusEx'

    $diskScore = $null
    $diskDetail = 'System drive information is unavailable.'
    $diskValue = 'Unavailable'
    if ([long]$snapshot.DiskTotal -gt 0) {
        $freePercent = ([double]$snapshot.DiskFree / [double]$snapshot.DiskTotal) * 100.0
        $freeGb = [double]$snapshot.DiskFree / 1GB
        $diskScore = if ($freePercent -ge 25) { 1.0 } elseif ($freePercent -ge 15) { 0.8 } elseif ($freePercent -ge 8) { 0.5 } elseif ($freePercent -ge 4) { 0.2 } else { 0.0 }
        if ($freeGb -lt 5) { $diskScore = [math]::Min($diskScore, 0.2) }
        elseif ($freeGb -lt 10) { $diskScore = [math]::Min($diskScore, 0.5) }
        $diskValue = ('{0:0}% free' -f $freePercent)
        $diskDetail = (Format-T4WBytes -Bytes ([long]$snapshot.DiskFree) + ' free of ' + (Format-T4WBytes -Bytes ([long]$snapshot.DiskTotal)) + ' on ' + $snapshot.DiskName + '.')
    }
    $checks += New-T4WHealthCheck -Id 'performance-disk' -Group 'performance' -Label 'System drive free space' -Weight 70 -Score $diskScore `
        -Value $diskValue -Detail $diskDetail `
        -Advice 'Use Cleanup or move large personal files to another drive.' `
        -Source 'System drive free space'

    $criticalSystem = Get-T4WEventCountSafe -LogName 'System' -Level 1 -Days 7
    $criticalApp = Get-T4WEventCountSafe -LogName 'Application' -Level 1 -Days 7
    $critical = $null
    if ($null -ne $criticalSystem -or $null -ne $criticalApp) {
        $critical = [int](@($criticalSystem, $criticalApp) | Where-Object { $null -ne $_ } | Measure-Object -Sum).Sum
    }
    $criticalScore = $null
    if ($null -ne $critical) {
        $criticalScore = if ($critical -eq 0) { 1.0 } elseif ($critical -le 2) { 0.7 } elseif ($critical -le 5) { 0.4 } else { 0.1 }
    }
    $checks += New-T4WHealthCheck -Id 'stability-critical' -Group 'stability' -Label 'Critical events, 7 days' -Weight 150 -Score $criticalScore `
        -Value $(if ($null -ne $critical) { ([string]$critical + ' event(s)') } else { 'Unavailable' }) `
        -Detail $(if ($null -ne $critical) { 'Critical-level events in the System and Application logs during the last 7 days.' } else { 'The System or Application event log could not be read.' }) `
        -Advice 'Open Event Viewer and review the critical entries before they repeat.' `
        -Source 'Windows Event Log, Level 1'

    $unexpected = Get-T4WEventCountSafe -LogName 'System' -Id @(41) -Days 30
    $unexpectedScore = $null
    if ($null -ne $unexpected) {
        $unexpectedScore = if ($unexpected -eq 0) { 1.0 } elseif ($unexpected -eq 1) { 0.65 } elseif ($unexpected -eq 2) { 0.35 } else { 0.0 }
    }
    $checks += New-T4WHealthCheck -Id 'stability-shutdowns' -Group 'stability' -Label 'Unexpected shutdowns, 30 days' -Weight 150 -Score $unexpectedScore `
        -Value $(if ($null -ne $unexpected) { ([string]$unexpected + ' event(s)') } else { 'Unavailable' }) `
        -Detail $(if ($null -ne $unexpected) { 'Kernel-Power event 41 records a shutdown Windows did not complete cleanly.' } else { 'The System event log could not be read.' }) `
        -Advice 'Check power delivery, cooling, and recent crash dumps if this keeps increasing.' `
        -Source 'Windows Event Log, Kernel-Power event 41'

    $avScore = if ($security.Antivirus.Available) { if ($security.Antivirus.Enabled) { 1.0 } else { 0.25 } } else { $null }
    $avValue = if ($security.Antivirus.Available) { if ($security.Antivirus.Enabled) { ($security.Antivirus.Name + ' active').Trim() } else { 'Registered, protection off' } } else { 'Unavailable' }
    $checks += New-T4WHealthCheck -Id 'security-antivirus' -Group 'security' -Label 'Antivirus protection' -Weight 90 -Score $avScore `
        -Value $avValue -Detail $security.Antivirus.Detail `
        -Advice 'Open Windows Security and turn on real-time protection or repair your antivirus product.' `
        -Source $security.Antivirus.Source

    $firewallScore = if ($security.Firewall.Available) { if ($security.Firewall.AllOn) { 1.0 } elseif ($security.Firewall.Enabled -gt 0) { 0.5 } else { 0.0 } } else { $null }
    $checks += New-T4WHealthCheck -Id 'security-firewall' -Group 'security' -Label 'Firewall' -Weight 80 -Score $firewallScore `
        -Value $(if ($security.Firewall.Available) { if ($security.Firewall.AllOn) { 'All profiles on' } else { ([string]$security.Firewall.Enabled + ' of ' + $security.Firewall.Total + ' on') } } else { 'Unavailable' }) `
        -Detail $security.Firewall.Detail `
        -Advice 'Open Windows Security and enable Windows Firewall for every network profile.' `
        -Source 'Windows Firewall policy'

    $uacScore = if ($security.Uac.Available) { if ($security.Uac.Enabled) { 1.0 } else { 0.0 } } else { $null }
    $checks += New-T4WHealthCheck -Id 'security-uac' -Group 'security' -Label 'User Account Control' -Weight 40 -Score $uacScore `
        -Value $(if ($security.Uac.Available) { if ($security.Uac.Enabled) { 'On' } else { 'Off' } } else { 'Unknown' }) `
        -Detail $security.Uac.Detail `
        -Advice 'Turn UAC back on in Windows security settings; Tweak4Windows never disables it.' `
        -Source 'EnableLUA policy'

    $secureBootScore = if ($security.SecureBoot.Available) { if ($security.SecureBoot.Enabled) { 1.0 } else { 0.0 } } else { $null }
    $checks += New-T4WHealthCheck -Id 'security-secureboot' -Group 'security' -Label 'Secure Boot' -Weight 40 -Score $secureBootScore `
        -Value $security.SecureBoot.State -Detail $security.SecureBoot.Detail `
        -Advice 'Check the firmware setup if Secure Boot is off; legacy firmware cannot enable it.' `
        -Source 'Secure Boot policy store'

    $rebootScore = if ($reboot.Available) { if ($reboot.Pending) { 0.35 } else { 1.0 } } else { $null }
    $checks += New-T4WHealthCheck -Id 'maintenance-reboot' -Group 'maintenance' -Label 'Pending restart' -Weight 100 -Score $rebootScore `
        -Value $(if (-not $reboot.Available) { 'Unknown' } elseif ($reboot.Pending) { 'Restart pending' } else { 'No restart pending' }) `
        -Detail $reboot.Detail `
        -Advice 'Restart when convenient so servicing and updates can finish.' `
        -Source 'CBS and Windows Update flags'

    $storageValue = if ($storage.Available) { if ($storage.Unhealthy -gt 0) { 'Unhealthy disk' } elseif ($storage.Warnings -gt 0) { [string]$storage.Warnings + ' warning(s)' } else { 'Healthy' } } else { 'Unavailable' }
    $checks += New-T4WHealthCheck -Id 'maintenance-storage' -Group 'maintenance' -Label 'Storage health' -Weight 100 -Score $storage.Score `
        -Value $storageValue -Detail $storage.Detail `
        -Advice 'Back up important data and check the drive vendor tools if Windows reports a warning.' `
        -Source 'Windows Storage health status'

    return @($checks)
}

function Get-T4WSystemHealthIndex {
    param([switch]$Force, [switch]$UseSnapshotCpu, [object]$CpuPercent = $null)

    if (-not $Force -and $null -eq $CpuPercent -and $null -ne $script:T4WHealthIndexCache -and ((Get-Date) - $script:T4WHealthIndexCacheAt).TotalSeconds -lt $script:T4WHealthIndexCacheSeconds) {
        return $script:T4WHealthIndexCache
    }

    $security = Get-T4WSecuritySnapshot
    $checks = @(Get-T4WHealthChecks -UseSnapshotCpu:$UseSnapshotCpu -CpuPercent $CpuPercent)
    $index = New-T4WHealthIndex -Checks $checks
    $index | Add-Member -NotePropertyName Security -NotePropertyValue $security -Force
    $script:T4WHealthIndexCache = $index
    $script:T4WHealthIndexCacheAt = Get-Date
    return $index
}

function Clear-T4WHealthIndexCache {
    $script:T4WHealthIndexCache = $null
    $script:T4WHealthIndexCacheAt = [datetime]::MinValue
    $script:T4WSecuritySnapshotCache = $null
    $script:T4WSecuritySnapshotAt = [datetime]::MinValue
}

function Get-T4WHealthMethodText {
    $lines = @(
        'Tweak4Windows system index',
        '',
        'The index is a weighted mean of measurable health signals, reported on a 0-1000 scale.',
        'It is a diagnostic heuristic, not a hardware benchmark. It does not run a CPU or disk benchmark.',
        '',
        'Performance (250 points)',
        '  100  Processor load',
        '   80  Memory headroom',
        '   70  System drive free space',
        '',
        'Stability (300 points)',
        '  150  Critical System and Application events, last 7 days',
        '  150  Unexpected shutdowns (Kernel-Power 41), last 30 days',
        '',
        'Security (250 points)',
        '   90  Antivirus protection reported by Windows',
        '   80  Firewall profiles',
        '   40  User Account Control',
        '   40  Secure Boot, when the firmware exposes it',
        '',
        'Maintenance (200 points)',
        '  100  Pending restart',
        '  100  Windows Storage disk health',
        '',
        'Checks that cannot be read are excluded from the weighted mean and shown as unavailable.',
        'Coverage reports how much of the 1,000 points could actually be measured. A partial reading',
        'is normalized over the measured points, so it is a narrower reading, not a perfect one.',
        '',
        'Thresholds are intentionally conservative. A high current CPU load can lower the reading',
        'without meaning the PC is unhealthy; use the live trace to see whether it is sustained.',
        '',
        'No score is uploaded. Everything is read locally each time the page refreshes.'
    )
    return ($lines -join [Environment]::NewLine)
}
