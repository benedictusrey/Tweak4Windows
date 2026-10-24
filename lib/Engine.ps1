# Engine.ps1 - part of Tweak4Windows
# Registry/service state engine with exact baselines and rollback.
# Dot-sourced by Tweak4Windows.ps1 after Set-StrictMode/ErrorActionPreference.

$script:T4WVersion = '1.0.0'
$script:T4WMinSupportedBuild = 19041
$script:T4WBuild = 0
$script:T4WUBR = 0
$script:T4WIsWin11 = $false
$script:T4WIsAdmin = $false
$script:T4WSystemInfo = $null
$script:T4WDataDir = $null
$script:T4WStateFile = $null
$script:T4WLogFile = $null
$script:T4WBaselines = @{}
$script:T4WStartupDisabled = @{}
$script:T4WQuarantineDir = $null
$script:T4WStartupBackupDir = $null
$script:T4WPrefs = @{
    Theme                 = $null
    View                  = 'overview'
    WindowWidth           = 1200
    WindowHeight          = 800
    CleanupSelected       = @('user-temp', 'browser-cache', 'error-reports', 'thumbnails', 'directx-cache')
    CleanupAgeHours       = 24
    CleanupRestartExplorer = $true
    UninstallShowSystem   = $false
    UninstallShowProtected = $false
    RecentUninstalls      = @()
    LastCleanupAt         = $null
    LastCleanupBytes      = 0
}

# ---------------------------------------------------------------------------
#  System information
# ---------------------------------------------------------------------------

function Test-T4WAdmin {
    try {
        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $principal = New-Object Security.Principal.WindowsPrincipal($identity)
        return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch {
        return $false
    }
}

function Get-T4WSystemInfo {
    $build = 0
    $ubr = 0
    $displayVersion = ''
    $editionId = ''
    $productName = ''

    try {
        $key = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SOFTWARE\Microsoft\Windows NT\CurrentVersion')
        if ($null -ne $key) {
            try {
                $build = [int]$key.GetValue('CurrentBuildNumber', 0)
                $ubr = [int]$key.GetValue('UBR', 0)
                $displayVersion = [string]$key.GetValue('DisplayVersion', '')
                $editionId = [string]$key.GetValue('EditionID', '')
                $productName = [string]$key.GetValue('ProductName', '')
            } finally {
                $key.Close()
            }
        }
    } catch {
        $build = 0
    }

    if ($build -le 0) {
        try { $build = [Environment]::OSVersion.Version.Build } catch { $build = 0 }
    }

    $isWin11 = ($build -ge 22000)
    $osName = if ($isWin11) { 'Windows 11' } else { 'Windows 10' }

    $edition = switch ($editionId) {
        'Core' { 'Home' }
        'CoreSingleLanguage' { 'Home Single Language' }
        'CoreCountrySpecific' { 'Home' }
        'Professional' { 'Pro' }
        'ProfessionalN' { 'Pro N' }
        'Enterprise' { 'Enterprise' }
        'EnterpriseN' { 'Enterprise N' }
        'Education' { 'Education' }
        'EducationN' { 'Education N' }
        'IoTEnterprise' { 'IoT Enterprise' }
        default {
            if ([string]::IsNullOrWhiteSpace($editionId)) { $productName } else { $editionId }
        }
    }

    $name = ($osName + ' ' + $edition).Trim()
    if ([string]::IsNullOrWhiteSpace($edition)) { $name = $osName }

    return [pscustomobject]@{
        OsName         = $osName
        Edition        = $edition
        Name           = $name
        DisplayVersion = $displayVersion
        Build          = $build
        UBR            = $ubr
        BuildFull      = if ($ubr -gt 0) { ('{0}.{1}' -f $build, $ubr) } else { [string]$build }
        IsWin11        = $isWin11
        IsAdmin        = (Test-T4WAdmin)
        UserName       = [Environment]::UserName
        PSVersion      = $PSVersionTable.PSVersion.ToString()
    }
}

# ---------------------------------------------------------------------------
#  Engine initialization and persisted state
# ---------------------------------------------------------------------------

function Initialize-T4WEngine {
    param([string]$DataDir)

    $script:T4WSystemInfo = Get-T4WSystemInfo
    $script:T4WBuild = [int]$script:T4WSystemInfo.Build
    $script:T4WUBR = [int]$script:T4WSystemInfo.UBR
    $script:T4WIsWin11 = [bool]$script:T4WSystemInfo.IsWin11
    $script:T4WIsAdmin = [bool]$script:T4WSystemInfo.IsAdmin

    if ([string]::IsNullOrWhiteSpace($DataDir)) {
        $base = $env:LOCALAPPDATA
        if ([string]::IsNullOrWhiteSpace($base)) { $base = [System.IO.Path]::GetTempPath() }
        $DataDir = Join-Path -Path $base -ChildPath 'Tweak4Windows'
    }

    $script:T4WDataDir = $DataDir
    $script:T4WStateFile = Join-Path -Path $DataDir -ChildPath 'state.json'
    $script:T4WLogFile = Join-Path -Path $DataDir -ChildPath 'actions.log'
    $script:T4WQuarantineDir = Join-Path -Path $DataDir -ChildPath 'Quarantine'
    $script:T4WStartupBackupDir = Join-Path -Path $DataDir -ChildPath 'StartupBackups'
    $script:T4WBaselines = @{}
    $script:T4WStartupDisabled = @{}
    $script:T4WPrefs = @{
        Theme                  = $null
        View                   = 'overview'
        WindowWidth            = 1200
        WindowHeight           = 800
        CleanupSelected        = @('user-temp', 'browser-cache', 'error-reports', 'thumbnails', 'directx-cache')
        CleanupAgeHours        = 24
        CleanupRestartExplorer = $true
        UninstallShowSystem    = $false
        UninstallShowProtected = $false
        RecentUninstalls       = @()
        LastCleanupAt          = $null
        LastCleanupBytes       = 0
    }

    if (-not (Test-Path -LiteralPath $script:T4WDataDir)) {
        New-Item -ItemType Directory -Path $script:T4WDataDir -Force | Out-Null
    }

    if (Test-Path -LiteralPath $script:T4WStateFile) {
        try {
            $raw = [System.IO.File]::ReadAllText($script:T4WStateFile)
            $obj = ConvertFrom-Json -InputObject $raw

            if ($null -ne $obj -and ($obj.PSObject.Properties.Name -contains 'Prefs') -and $null -ne $obj.Prefs) {
                foreach ($prop in $obj.Prefs.PSObject.Properties) {
                    if ($script:T4WPrefs.ContainsKey($prop.Name)) {
                        $script:T4WPrefs[$prop.Name] = $prop.Value
                    }
                }
            }

            if ($null -ne $obj -and ($obj.PSObject.Properties.Name -contains 'Tweaks') -and $null -ne $obj.Tweaks) {
                foreach ($prop in $obj.Tweaks.PSObject.Properties) {
                    $script:T4WBaselines[$prop.Name] = $prop.Value
                }
            }

            if ($null -ne $obj -and ($obj.PSObject.Properties.Name -contains 'StartupDisabled') -and $null -ne $obj.StartupDisabled) {
                foreach ($prop in $obj.StartupDisabled.PSObject.Properties) {
                    $script:T4WStartupDisabled[$prop.Name] = $prop.Value
                }
            }

            if ($script:T4WPrefs.Theme -notin @('dark', 'light')) { $script:T4WPrefs.Theme = $null }
            $width = 0
            $height = 0
            [void][int]::TryParse([string]$script:T4WPrefs.WindowWidth, [ref]$width)
            [void][int]::TryParse([string]$script:T4WPrefs.WindowHeight, [ref]$height)
            if ($width -lt 960 -or $width -gt 4000) { $script:T4WPrefs.WindowWidth = 1200 }
            if ($height -lt 600 -or $height -gt 3000) { $script:T4WPrefs.WindowHeight = 800 }

            $selected = @($script:T4WPrefs.CleanupSelected | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } | ForEach-Object { [string]$_ })
            $script:T4WPrefs.CleanupSelected = @($selected)
            $age = 24
            [void][int]::TryParse([string]$script:T4WPrefs.CleanupAgeHours, [ref]$age)
            if ($age -notin @(0, 1, 24, 168, 720)) { $age = 24 }
            $script:T4WPrefs.CleanupAgeHours = $age
            $script:T4WPrefs.CleanupRestartExplorer = [bool]$script:T4WPrefs.CleanupRestartExplorer
            $script:T4WPrefs.UninstallShowSystem = [bool]$script:T4WPrefs.UninstallShowSystem
            $script:T4WPrefs.UninstallShowProtected = [bool]$script:T4WPrefs.UninstallShowProtected
            $script:T4WPrefs.RecentUninstalls = @($script:T4WPrefs.RecentUninstalls | Where-Object { $null -ne $_ })
            $cleanupBytes = 0L
            [void][long]::TryParse([string]$script:T4WPrefs.LastCleanupBytes, [ref]$cleanupBytes)
            $script:T4WPrefs.LastCleanupBytes = $cleanupBytes
        } catch {
            try {
                $broken = $script:T4WStateFile + '.broken.' + (Get-Date).ToString('yyyyMMddHHmmss')
                Copy-Item -LiteralPath $script:T4WStateFile -Destination $broken -Force
            } catch { }
            Write-T4WLog ('WARN state file could not be read; starting fresh: ' + $_.Exception.Message)
        }
    }

    Write-T4WLog ('Session start - ' + $script:T4WSystemInfo.Name + ' build ' + $script:T4WSystemInfo.BuildFull + ' - admin=' + $script:T4WIsAdmin)
}

function Save-T4WState {
    if ([string]::IsNullOrWhiteSpace($script:T4WStateFile)) { return }

    try {
        if (-not (Test-Path -LiteralPath $script:T4WDataDir)) {
            New-Item -ItemType Directory -Path $script:T4WDataDir -Force | Out-Null
        }

        $tweaks = [ordered]@{}
        foreach ($id in ($script:T4WBaselines.Keys | Sort-Object)) {
            $tweaks[$id] = $script:T4WBaselines[$id]
        }

        $startupDisabled = [ordered]@{}
        foreach ($id in ($script:T4WStartupDisabled.Keys | Sort-Object)) {
            $startupDisabled[$id] = $script:T4WStartupDisabled[$id]
        }

        $prefs = [ordered]@{}
        foreach ($name in ($script:T4WPrefs.Keys | Sort-Object)) {
            $prefs[$name] = $script:T4WPrefs[$name]
        }

        $root = [ordered]@{
            Version         = 2
            SavedAt         = (Get-Date).ToString('o')
            Prefs           = $prefs
            Tweaks          = $tweaks
            StartupDisabled = $startupDisabled
        }

        $json = ConvertTo-Json -InputObject $root -Depth 40
        $temp = $script:T4WStateFile + '.tmp'
        [System.IO.File]::WriteAllText($temp, $json, (New-Object System.Text.UTF8Encoding($false)))
        Move-Item -LiteralPath $temp -Destination $script:T4WStateFile -Force
        return $true
    } catch {
        Write-T4WLog ('WARN could not save state: ' + $_.Exception.Message)
        return $false
    }
}

function Write-T4WLog {
    param([string]$Message)
    if ([string]::IsNullOrWhiteSpace($script:T4WLogFile)) { return }
    try {
        $line = '[' + (Get-Date).ToString('yyyy-MM-dd HH:mm:ss') + '] ' + $Message
        Add-Content -LiteralPath $script:T4WLogFile -Value $line -Encoding UTF8
    } catch { }
}

function Get-T4WPref {
    param([string]$Name, $Default = $null)
    if ($script:T4WPrefs.ContainsKey($Name)) { return $script:T4WPrefs[$Name] }
    return $Default
}

function Set-T4WPref {
    param([string]$Name, $Value)
    $script:T4WPrefs[$Name] = $Value
}

# ---------------------------------------------------------------------------
#  Registry primitives
# ---------------------------------------------------------------------------

function Get-T4WRegistryRoot {
    param([ValidateSet('HKCU', 'HKLM')][string]$Hive)
    if ($Hive -eq 'HKLM') { return [Microsoft.Win32.Registry]::LocalMachine }
    return [Microsoft.Win32.Registry]::CurrentUser
}

function ConvertTo-T4WStoredValue {
    param([string]$Name, [Microsoft.Win32.RegistryValueKind]$Kind, $Data)
    $isBytes = $false
    $stored = $Data
    if ($Data -is [byte[]]) {
        $isBytes = $true
        $stored = [Convert]::ToBase64String($Data)
    } elseif ($Data -is [string[]]) {
        $stored = @($Data)
    }
    return [pscustomobject]@{
        Name    = [string]$Name
        Kind    = $Kind.ToString()
        IsBytes = $isBytes
        Data    = $stored
    }
}

function ConvertFrom-T4WStoredValue {
    param($Stored)
    $kindName = [string]$Stored.Kind
    if ([bool]$Stored.IsBytes) {
        return [Convert]::FromBase64String([string]$Stored.Data)
    }
    switch ($kindName) {
        'DWord' { return [int]$Stored.Data }
        'QWord' { return [long]$Stored.Data }
        'MultiString' { return [string[]]@($Stored.Data) }
        'Binary' { return [Convert]::FromBase64String([string]$Stored.Data) }
        default { return [string]$Stored.Data }
    }
}

function Get-T4WRegValueInfo {
    param(
        [ValidateSet('HKCU', 'HKLM')][string]$Hive,
        [string]$Path,
        [string]$Name
    )
    $key = $null
    try {
        $key = (Get-T4WRegistryRoot $Hive).OpenSubKey($Path, $false)
        if ($null -eq $key) {
            return [pscustomobject]@{
                Hive = $Hive; Path = $Path; Name = $Name
                Exists = $false; Kind = $null; Data = $null; IsBytes = $false
            }
        }
        if (@($key.GetValueNames()) -contains $Name) {
            $kind = $key.GetValueKind($Name)
            $data = $key.GetValue($Name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
            $stored = ConvertTo-T4WStoredValue -Name $Name -Kind $kind -Data $data
            return [pscustomobject]@{
                Hive = $Hive; Path = $Path; Name = $Name
                Exists = $true; Kind = $stored.Kind; Data = $stored.Data; IsBytes = $stored.IsBytes
            }
        }
        return [pscustomobject]@{
            Hive = $Hive; Path = $Path; Name = $Name
            Exists = $false; Kind = $null; Data = $null; IsBytes = $false
        }
    } finally {
        if ($null -ne $key) { $key.Close() }
    }
}

function Set-T4WRegValue {
    param(
        [ValidateSet('HKCU', 'HKLM')][string]$Hive,
        [string]$Path,
        [string]$Name,
        [string]$Kind,
        $Data
    )
    $kindEnum = [System.Enum]::Parse([Microsoft.Win32.RegistryValueKind], $Kind)
    $typed = switch ($Kind) {
        'DWord' { [int]$Data }
        'QWord' { [long]$Data }
        'MultiString' { [string[]]@($Data) }
        'Binary' {
            if ($Data -is [byte[]]) { $Data } else { [Convert]::FromBase64String([string]$Data) }
        }
        default { [string]$Data }
    }
    $key = (Get-T4WRegistryRoot $Hive).CreateSubKey($Path)
    try {
        $key.SetValue($Name, $typed, $kindEnum)
    } finally {
        $key.Close()
    }
}

function Set-T4WStoredValue {
    param($Stored)
    $data = ConvertFrom-T4WStoredValue -Stored $Stored
    Set-T4WRegValue -Hive $Stored.Hive -Path $Stored.Path -Name ([string]$Stored.Name) -Kind ([string]$Stored.Kind) -Data $data
}

function Remove-T4WRegValue {
    param(
        [ValidateSet('HKCU', 'HKLM')][string]$Hive,
        [string]$Path,
        [string]$Name
    )
    $key = (Get-T4WRegistryRoot $Hive).OpenSubKey($Path, $true)
    if ($null -eq $key) { return }
    try {
        if (@($key.GetValueNames()) -contains $Name) {
            $key.DeleteValue($Name, $false)
        }
    } finally {
        $key.Close()
    }
}

function Remove-T4WRegKeyTree {
    param(
        [ValidateSet('HKCU', 'HKLM')][string]$Hive,
        [string]$Path,
        [switch]$PruneEmptyParent
    )

    if ([string]::IsNullOrWhiteSpace($Path)) { return }
    $root = Get-T4WRegistryRoot $Hive
    $index = $Path.LastIndexOf('\')
    $parentPath = $null
    $leaf = $null
    if ($index -lt 0) {
        $leaf = $Path
    } else {
        $parentPath = $Path.Substring(0, $index)
        $leaf = $Path.Substring($index + 1)
    }

    $parent = $null
    try {
        if ($null -eq $parentPath) {
            $root.DeleteSubKeyTree($leaf, $false)
        } else {
            $parent = $root.OpenSubKey($parentPath, $true)
            if ($null -ne $parent -and (@($parent.GetSubKeyNames()) -contains $leaf)) {
                $parent.DeleteSubKeyTree($leaf, $false)
            }
        }
    } catch {
        Write-T4WLog ('WARN could not remove key ' + $Hive + '\' + $Path + ': ' + $_.Exception.Message)
        throw
    } finally {
        if ($null -ne $parent) { $parent.Close() }
    }

    if ($PruneEmptyParent -and -not [string]::IsNullOrWhiteSpace($parentPath)) {
        $check = $null
        $isEmpty = $false
        try {
            $check = $root.OpenSubKey($parentPath, $true)
            if ($null -ne $check) {
                $isEmpty = ($check.SubKeyCount -eq 0 -and $check.ValueCount -eq 0)
            }
        } finally {
            if ($null -ne $check) { $check.Close() }
        }
        if ($isEmpty) {
            try { Remove-T4WRegKeyTree -Hive $Hive -Path $parentPath } catch { }
        }
    }
}

function Get-T4WRegKeySnapshot {
    param(
        [ValidateSet('HKCU', 'HKLM')][string]$Hive,
        [string]$Path,
        [int]$Depth = 0
    )

    $key = $null
    try {
        $key = (Get-T4WRegistryRoot $Hive).OpenSubKey($Path, $false)
        if ($null -eq $key) {
            return [pscustomobject]@{ Exists = $false; Values = @(); SubKeys = @() }
        }

        $values = @()
        foreach ($name in $key.GetValueNames()) {
            $kind = $key.GetValueKind($name)
            $data = $key.GetValue($name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
            $values += (ConvertTo-T4WStoredValue -Name $name -Kind $kind -Data $data)
        }

        $subKeys = @()
        if ($Depth -lt 12) {
            foreach ($subName in $key.GetSubKeyNames()) {
                $childPath = if ([string]::IsNullOrEmpty($Path)) { $subName } else { $Path + '\' + $subName }
                $subKeys += [pscustomobject]@{
                    Name = [string]$subName
                    Node = (Get-T4WRegKeySnapshot -Hive $Hive -Path $childPath -Depth ($Depth + 1))
                }
            }
        }

        return [pscustomobject]@{
            Exists  = $true
            Values  = @($values)
            SubKeys = @($subKeys)
        }
    } finally {
        if ($null -ne $key) { $key.Close() }
    }
}

function Restore-T4WRegKeySnapshot {
    param(
        [ValidateSet('HKCU', 'HKLM')][string]$Hive,
        [string]$Path,
        $Node
    )

    if ($null -eq $Node -or -not [bool]$Node.Exists) {
        Remove-T4WRegKeyTree -Hive $Hive -Path $Path -PruneEmptyParent
        return
    }

    Remove-T4WRegKeyTree -Hive $Hive -Path $Path
    $key = (Get-T4WRegistryRoot $Hive).CreateSubKey($Path)
    try {
        foreach ($value in @($Node.Values)) {
            if ($null -eq $value) { continue }
            $kind = [System.Enum]::Parse([Microsoft.Win32.RegistryValueKind], [string]$value.Kind)
            $data = ConvertFrom-T4WStoredValue -Stored $value
            $key.SetValue([string]$value.Name, $data, $kind)
        }
    } finally {
        $key.Close()
    }

    foreach ($sub in @($Node.SubKeys)) {
        if ($null -eq $sub) { continue }
        $childPath = $Path + '\' + [string]$sub.Name
        Restore-T4WRegKeySnapshot -Hive $Hive -Path $childPath -Node $sub.Node
    }
}

function Test-T4WValueMatch {
    param($Info, [string]$Kind, $Expected)
    if ($null -eq $Info -or -not [bool]$Info.Exists) { return $false }
    if ([string]$Info.Kind -ne $Kind) { return $false }

    switch ($Kind) {
        'DWord' { return ([int64]$Info.Data -eq [int64]$Expected) }
        'QWord' { return ([int64]$Info.Data -eq [int64]$Expected) }
        'MultiString' {
            $a = @($Info.Data); $b = @($Expected)
            if ($a.Count -ne $b.Count) { return $false }
            for ($i = 0; $i -lt $a.Count; $i++) {
                if ([string]$a[$i] -ne [string]$b[$i]) { return $false }
            }
            return $true
        }
        'Binary' {
            return ([string]$Info.Data -eq [string]$Expected)
        }
        default {
            return ([string]$Info.Data -eq [string]$Expected)
        }
    }
}

# ---------------------------------------------------------------------------
#  Services
# ---------------------------------------------------------------------------

function Get-T4WServiceInfo {
    param([string]$Name)
    $path = 'SYSTEM\CurrentControlSet\Services\' + $Name
    $startInfo = Get-T4WRegValueInfo -Hive HKLM -Path $path -Name 'Start'
    if (-not [bool]$startInfo.Exists) {
        return [pscustomobject]@{ Exists = $false; Name = $Name; StartType = $null; Status = $null }
    }

    $start = [int]$startInfo.Data
    $map = @{ 0 = 'Boot'; 1 = 'System'; 2 = 'Automatic'; 3 = 'Manual'; 4 = 'Disabled' }
    $startType = $map[$start]
    if ([string]::IsNullOrWhiteSpace($startType)) { $startType = 'Unknown' }

    $status = 'Unknown'
    try {
        $status = (Get-Service -Name $Name -ErrorAction Stop).Status.ToString()
    } catch { }

    return [pscustomobject]@{
        Exists    = $true
        Name      = $Name
        StartType = $startType
        Start     = $start
        Status    = $status
    }
}

function Set-T4WServiceState {
    param($ServiceOp, [ValidateSet('On', 'Off')][string]$Direction)

    if ($Direction -eq 'On') {
        Set-Service -Name ([string]$ServiceOp.Name) -StartupType Disabled -ErrorAction Stop
        try {
            Stop-Service -Name ([string]$ServiceOp.Name) -Force -ErrorAction Stop
        } catch {
            Write-T4WLog ('WARN service ' + $ServiceOp.Name + ' could not be stopped now: ' + $_.Exception.Message)
        }
    } else {
        Set-Service -Name ([string]$ServiceOp.Name) -StartupType ([string]$ServiceOp.OffStartup) -ErrorAction Stop
        if ([bool]$ServiceOp.StartWhenOff) {
            try {
                Start-Service -Name ([string]$ServiceOp.Name) -ErrorAction Stop
            } catch {
                Write-T4WLog ('WARN service ' + $ServiceOp.Name + ' could not be started now: ' + $_.Exception.Message)
            }
        }
    }
}

# ---------------------------------------------------------------------------
#  Baselines
# ---------------------------------------------------------------------------

function New-T4WBaseline {
    param($Tweak, [string]$StateAtCapture)

    $valueEntries = @()
    $seen = @{}
    foreach ($op in @($Tweak.Values)) {
        if ($null -eq $op) { continue }
        $key = ([string]$op.Hive + '|' + [string]$op.Path + '|' + [string]$op.Name).ToLowerInvariant()
        if ($seen.ContainsKey($key)) { continue }
        $seen[$key] = $true
        $info = Get-T4WRegValueInfo -Hive ([string]$op.Hive) -Path ([string]$op.Path) -Name ([string]$op.Name)
        $valueEntries += [pscustomobject]@{
            Hive = $info.Hive; Path = $info.Path; Name = $info.Name
            Exists = $info.Exists; Kind = $info.Kind; IsBytes = $info.IsBytes; Data = $info.Data
        }
    }

    $keyEntries = @()
    foreach ($snap in @($Tweak.SnapshotKeys)) {
        if ($null -eq $snap) { continue }
        $node = Get-T4WRegKeySnapshot -Hive ([string]$snap.Hive) -Path ([string]$snap.Path)
        $keyEntries += [pscustomobject]@{
            Hive = [string]$snap.Hive
            Path = [string]$snap.Path
            Node = $node
        }
    }

    $serviceEntries = @()
    foreach ($svc in @($Tweak.Services)) {
        if ($null -eq $svc) { continue }
        $info = Get-T4WServiceInfo -Name ([string]$svc.Name)
        if (-not [bool]$info.Exists) { continue }
        $delayPath = 'SYSTEM\CurrentControlSet\Services\' + [string]$svc.Name
        $delay = Get-T4WRegValueInfo -Hive HKLM -Path $delayPath -Name 'DelayedAutoStart'
        $serviceEntries += [pscustomobject]@{
            Name             = [string]$svc.Name
            Exists           = $true
            StartType        = $info.StartType
            Status           = $info.Status
            DelayedAutoStart = [pscustomobject]@{
                Hive = $delay.Hive; Path = $delay.Path; Name = $delay.Name
                Exists = $delay.Exists; Kind = $delay.Kind; IsBytes = $delay.IsBytes; Data = $delay.Data
            }
        }
    }

    return [pscustomobject]@{
        CapturedAt     = (Get-Date).ToString('o')
        StateAtCapture = $StateAtCapture
        Values         = @($valueEntries)
        Keys           = @($keyEntries)
        Services       = @($serviceEntries)
    }
}

function Restore-T4WBaseline {
    param([Parameter(Mandatory)]$Baseline)

    foreach ($value in @($Baseline.Values)) {
        if ($null -eq $value) { continue }
        if ([bool]$value.Exists) {
            Set-T4WStoredValue -Stored $value
        } else {
            Remove-T4WRegValue -Hive ([string]$value.Hive) -Path ([string]$value.Path) -Name ([string]$value.Name)
        }
    }

    foreach ($keyEntry in @($Baseline.Keys)) {
        if ($null -eq $keyEntry) { continue }
        Restore-T4WRegKeySnapshot -Hive ([string]$keyEntry.Hive) -Path ([string]$keyEntry.Path) -Node $keyEntry.Node
    }

    foreach ($svc in @($Baseline.Services)) {
        if ($null -eq $svc -or -not [bool]$svc.Exists) { continue }
        Set-Service -Name ([string]$svc.Name) -StartupType ([string]$svc.StartType) -ErrorAction Stop

        $delay = $svc.DelayedAutoStart
        if ($null -ne $delay) {
            if ([bool]$delay.Exists) {
                Set-T4WStoredValue -Stored $delay
            } else {
                Remove-T4WRegValue -Hive ([string]$delay.Hive) -Path ([string]$delay.Path) -Name ([string]$delay.Name)
            }
        }

        try {
            $current = Get-Service -Name ([string]$svc.Name) -ErrorAction Stop
            if ([string]$svc.Status -eq 'Running' -and $current.Status -ne 'Running') {
                Start-Service -Name ([string]$svc.Name) -ErrorAction Stop
            } elseif ([string]$svc.Status -eq 'Stopped' -and $current.Status -eq 'Running') {
                Stop-Service -Name ([string]$svc.Name) -Force -ErrorAction Stop
            }
        } catch {
            Write-T4WLog ('WARN service ' + $svc.Name + ' state could not be fully restored: ' + $_.Exception.Message)
        }
    }
}

# ---------------------------------------------------------------------------
#  Tweak evaluation
# ---------------------------------------------------------------------------

function Get-T4WAvailability {
    param($Tweak)

    if ($script:T4WBuild -lt $script:T4WMinSupportedBuild) {
        return [pscustomobject]@{ Available = $false; Reason = ('Requires Windows 10 2004 or newer (build ' + $script:T4WMinSupportedBuild + '+).') }
    }

    $scope = [string]$Tweak.Scope
    if ($scope -eq 'Win11' -and -not $script:T4WIsWin11) {
        return [pscustomobject]@{ Available = $false; Reason = 'Windows 11 only' }
    }
    if ($scope -eq 'Win10' -and $script:T4WIsWin11) {
        return [pscustomobject]@{ Available = $false; Reason = 'Windows 10 only' }
    }

    $minBuild = [int]$Tweak.MinBuild
    if ($minBuild -gt 0 -and $script:T4WBuild -lt $minBuild) {
        return [pscustomobject]@{ Available = $false; Reason = ('Requires build ' + $minBuild + ' or newer') }
    }

    $maxBuild = [int]$Tweak.MaxBuild
    if ($maxBuild -gt 0 -and $script:T4WBuild -gt $maxBuild) {
        return [pscustomobject]@{ Available = $false; Reason = ('Works up to build ' + $maxBuild) }
    }

    foreach ($svc in @($Tweak.Services)) {
        if ($null -eq $svc) { continue }
        $info = Get-T4WServiceInfo -Name ([string]$svc.Name)
        if (-not [bool]$info.Exists) {
            return [pscustomobject]@{ Available = $false; Reason = ('Service not found: ' + $svc.Name) }
        }
    }

    return [pscustomobject]@{ Available = $true; Reason = '' }
}

function Get-T4WTweakState {
    param($Tweak)

    if ($null -ne $Tweak.CustomState) {
        $raw = [string](& $Tweak.CustomState)
        if ($raw -in @('On', 'Off', 'Mixed')) { return $raw }
        return 'Off'
    }

    $total = 0
    $on = 0

    foreach ($op in @($Tweak.Values)) {
        if ($null -eq $op) { continue }
        $total++
        $info = Get-T4WRegValueInfo -Hive ([string]$op.Hive) -Path ([string]$op.Path) -Name ([string]$op.Name)
        if (Test-T4WValueMatch -Info $info -Kind ([string]$op.Kind) -Expected $op.On) { $on++ }
    }

    foreach ($svc in @($Tweak.Services)) {
        if ($null -eq $svc) { continue }
        $total++
        $info = Get-T4WServiceInfo -Name ([string]$svc.Name)
        if ([bool]$info.Exists -and [string]$info.StartType -eq [string]$svc.OnStartup) { $on++ }
    }

    if ($total -eq 0) { return 'Off' }
    if ($on -eq $total) { return 'On' }
    if ($on -eq 0) { return 'Off' }
    return 'Mixed'
}

function Get-T4WCondition {
    param($Tweak)

    try {
        $availability = Get-T4WAvailability -Tweak $Tweak
        if (-not [bool]$availability.Available) {
            return [pscustomobject]@{
                Available    = $false
                Reason       = [string]$availability.Reason
                State        = 'Unavailable'
                AdminOk      = $true
                HasBaseline  = $script:T4WBaselines.ContainsKey([string]$Tweak.Id)
                BaselineState = $null
                StateDetail  = [string]$availability.Reason
            }
        }

        $state = Get-T4WTweakState -Tweak $Tweak
        $adminOk = (-not [bool]$Tweak.RequiresAdmin) -or $script:T4WIsAdmin
        $hasBaseline = $script:T4WBaselines.ContainsKey([string]$Tweak.Id)
        $baselineState = $null
        if ($hasBaseline) {
            $baselineState = [string]$script:T4WBaselines[[string]$Tweak.Id].StateAtCapture
        }

        return [pscustomobject]@{
            Available     = $true
            Reason        = ''
            State         = $state
            AdminOk       = $adminOk
            HasBaseline   = $hasBaseline
            BaselineState = $baselineState
            StateDetail   = ''
        }
    } catch {
        return [pscustomobject]@{
            Available     = $true
            Reason        = ''
            State         = 'Error'
            AdminOk       = $true
            HasBaseline   = $script:T4WBaselines.ContainsKey([string]$Tweak.Id)
            BaselineState = $null
            StateDetail   = $_.Exception.Message
        }
    }
}

function Apply-T4WTweakTarget {
    param($Tweak, [ValidateSet('On', 'Off')][string]$Direction)

    if ($null -ne $Tweak.CustomApply) {
        & $Tweak.CustomApply $Direction
        return
    }

    foreach ($op in @($Tweak.Values)) {
        if ($null -eq $op) { continue }
        if ($Direction -eq 'On') {
            Set-T4WRegValue -Hive ([string]$op.Hive) -Path ([string]$op.Path) -Name ([string]$op.Name) -Kind ([string]$op.Kind) -Data $op.On
        } else {
            if ([bool]$op.HasOff) {
                Set-T4WRegValue -Hive ([string]$op.Hive) -Path ([string]$op.Path) -Name ([string]$op.Name) -Kind ([string]$op.Kind) -Data $op.Off
            } else {
                Remove-T4WRegValue -Hive ([string]$op.Hive) -Path ([string]$op.Path) -Name ([string]$op.Name)
            }
        }
    }

    foreach ($svc in @($Tweak.Services)) {
        if ($null -eq $svc) { continue }
        Set-T4WServiceState -ServiceOp $svc -Direction $Direction
    }
}

function Invoke-T4WTweak {
    param(
        [Parameter(Mandatory)]$Tweak,
        [ValidateSet('On', 'Off')][string]$Desired
    )

    $condition = Get-T4WCondition -Tweak $Tweak

    if (-not [bool]$condition.Available) {
        throw ('This tweak is not available on this PC: ' + $condition.Reason)
    }
    if ([bool]$Tweak.RequiresAdmin -and -not $script:T4WIsAdmin) {
        throw 'This tweak requires administrator rights.'
    }
    if ([string]$condition.State -eq $Desired) {
        return [pscustomobject]@{
            Result          = 'NoChange'
            Message         = 'Already in the requested state.'
            RestartExplorer = $false
        }
    }
    if ([string]$condition.State -eq 'Error') {
        throw ('The current state could not be read: ' + $condition.StateDetail)
    }

    $baseline = $null
    if ($script:T4WBaselines.ContainsKey([string]$Tweak.Id)) {
        $baseline = $script:T4WBaselines[[string]$Tweak.Id]
    }

    # Toggling back to the state captured before the first change restores
    # that state exactly instead of writing generic defaults.
    if ($null -ne $baseline -and [string]$baseline.StateAtCapture -eq $Desired) {
        Restore-T4WBaseline -Baseline $baseline
        [void]$script:T4WBaselines.Remove([string]$Tweak.Id)
        [void](Save-T4WState)
        Write-T4WLog ('Restored ' + $Tweak.Id + ' to its pre-change state.')
        return [pscustomobject]@{
            Result          = 'Restored'
            Message         = 'Restored the state from before Tweak4Windows changed this setting.'
            RestartExplorer = [bool]$Tweak.RestartExplorer
        }
    }

    $capturedNow = $false
    if ($null -eq $baseline) {
        $baseline = New-T4WBaseline -Tweak $Tweak -StateAtCapture ([string]$condition.State)
        $script:T4WBaselines[[string]$Tweak.Id] = $baseline
        $capturedNow = $true
        if (-not (Save-T4WState)) {
            [void]$script:T4WBaselines.Remove([string]$Tweak.Id)
            throw ('The rollback record could not be written to ' + $script:T4WStateFile + '. No change was made.')
        }
    }

    try {
        Apply-T4WTweakTarget -Tweak $Tweak -Direction $Desired
        $after = Get-T4WTweakState -Tweak $Tweak
        if ($after -ne $Desired) {
            throw ('Verification failed: expected ' + $Desired + ' but Windows reports ' + $after + '.')
        }
    } catch {
        $failure = $_.Exception.Message
        try {
            Restore-T4WBaseline -Baseline $baseline
            [void]$script:T4WBaselines.Remove([string]$Tweak.Id)
            [void](Save-T4WState)
            Write-T4WLog ('Rolled back ' + $Tweak.Id + ' after an error.')
        } catch {
            Write-T4WLog ('ERROR rollback failed for ' + $Tweak.Id + ': ' + $_.Exception.Message)
        }
        Write-T4WLog ('ERROR ' + $Tweak.Id + ' -> ' + $Desired + ': ' + $failure)
        throw
    }

    [void](Save-T4WState)
    $message = if ($Desired -eq 'On') { 'Applied.' } else { 'Turned off.' }
    Write-T4WLog ('Changed ' + $Tweak.Id + ' -> ' + $Desired + ' (baseline captured now: ' + $capturedNow + ')')
    return [pscustomobject]@{
        Result          = 'Applied'
        Message         = $message
        RestartExplorer = [bool]$Tweak.RestartExplorer
    }
}

function Get-T4WBaselineCount {
    return $script:T4WBaselines.Count
}

function Invoke-T4WRevertAll {
    $ids = @($script:T4WBaselines.Keys)
    if ($ids.Count -eq 0) {
        return [pscustomobject]@{ Restored = 0; Failed = @(); Message = 'There are no tracked changes to revert.' }
    }

    $ordered = @($ids | Sort-Object { [datetime]$script:T4WBaselines[$_].CapturedAt } -Descending)
    $restored = 0
    $failed = @()

    foreach ($id in $ordered) {
        $baseline = $script:T4WBaselines[$id]
        try {
            Restore-T4WBaseline -Baseline $baseline
            [void]$script:T4WBaselines.Remove($id)
            $restored++
            Write-T4WLog ('Reverted ' + $id + ' to its pre-change state.')
        } catch {
            $failed += [pscustomobject]@{ Id = $id; Error = $_.Exception.Message }
            Write-T4WLog ('ERROR revert failed for ' + $id + ': ' + $_.Exception.Message)
        }
    }

    [void](Save-T4WState)
    $message = if ($failed.Count -eq 0) { ('Reverted ' + $restored + ' tracked change(s).') } else { ('Reverted ' + $restored + ' change(s); ' + $failed.Count + ' failed.') }
    return [pscustomobject]@{ Restored = $restored; Failed = @($failed); Message = $message }
}

function Get-T4WChangeSummary {
    param($Tweak)
    $parts = @()
    $valueCount = @($Tweak.Values | Where-Object { $null -ne $_ }).Count
    if ($valueCount -gt 0) {
        $parts += ('Writes ' + $valueCount + ' registry value' + $(if ($valueCount -eq 1) { '' } else { 's' }) + '.')
    }
    if (@($Tweak.SnapshotKeys | Where-Object { $null -ne $_ }).Count -gt 0) {
        $parts += 'Snapshots the affected registry key so it can be restored exactly.'
    }
    if (@($Tweak.Services | Where-Object { $null -ne $_ }).Count -gt 0) {
        $names = (@($Tweak.Services | ForEach-Object { $_.Name }) -join ', ')
        $parts += ('Changes service startup: ' + $names + '.')
    }
    if ([bool]$Tweak.RequiresAdmin) { $parts += 'Requires administrator rights.' }
    if ([bool]$Tweak.RestartExplorer) { $parts += 'File Explorer restarts to apply it.' }
    return ($parts -join ' ')
}

function Get-T4WTweakTechnicalDetail {
    param($Tweak)
    $lines = @()
    $seen = @{}
    foreach ($op in @($Tweak.Values)) {
        if ($null -eq $op) { continue }
        $line = [string]$op.Hive + '\' + [string]$op.Path + '\' + [string]$op.Name
        if (-not $seen.ContainsKey($line)) { $seen[$line] = $true; $lines += $line }
    }
    foreach ($snap in @($Tweak.SnapshotKeys)) {
        if ($null -eq $snap) { continue }
        $line = [string]$snap.Hive + '\' + [string]$snap.Path
        if (-not $seen.ContainsKey($line)) { $seen[$line] = $true; $lines += $line }
    }
    foreach ($svc in @($Tweak.Services)) {
        if ($null -eq $svc) { continue }
        $lines += ('Service: ' + $svc.Name)
    }
    if ($lines.Count -eq 0) { return '' }
    return ($lines -join [Environment]::NewLine)
}

# ---------------------------------------------------------------------------
#  Shell utilities
# ---------------------------------------------------------------------------

function Restart-T4WExplorer {
    $sessionId = (Get-Process -Id $PID).SessionId
    $shells = @(Get-Process -Name explorer -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $sessionId })
    if ($shells.Count -eq 0) {
        return [pscustomobject]@{ Success = $false; Message = 'File Explorer is not running in this session.' }
    }

    foreach ($shell in $shells) {
        try {
            Stop-Process -Id $shell.Id -Force -ErrorAction Stop
        } catch {
            Write-T4WLog ('WARN could not stop Explorer pid ' + $shell.Id + ': ' + $_.Exception.Message)
        }
    }

    $deadline = (Get-Date).AddSeconds(20)
    $running = @()
    while ((Get-Date) -lt $deadline) {
        Start-Sleep -Milliseconds 400
        $running = @(Get-Process -Name explorer -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $sessionId })
        if ($running.Count -gt 0) { break }
    }

    if ($running.Count -eq 0) {
        try {
            Start-Process -FilePath (Join-Path $env:SystemRoot 'explorer.exe') -ErrorAction Stop
        } catch {
            Write-T4WLog ('ERROR could not start Explorer: ' + $_.Exception.Message)
            return [pscustomobject]@{ Success = $false; Message = 'File Explorer could not be restarted.' }
        }
        while ((Get-Date) -lt $deadline) {
            Start-Sleep -Milliseconds 400
            $running = @(Get-Process -Name explorer -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $sessionId })
            if ($running.Count -gt 0) { break }
        }
    }

    if ($running.Count -gt 0) {
        Write-T4WLog 'Restarted File Explorer.'
        return [pscustomobject]@{ Success = $true; Message = 'File Explorer restarted.' }
    }

    return [pscustomobject]@{ Success = $false; Message = 'File Explorer did not come back automatically.' }
}

function New-T4WRestorePoint {
    if (-not $script:T4WIsAdmin) {
        throw 'Creating a restore point requires administrator rights.'
    }
    try {
        Checkpoint-Computer -Description 'Tweak4Windows checkpoint' -RestorePointType 'MODIFY_SETTINGS' -ErrorAction Stop
        Write-T4WLog 'Created a system restore point.'
        return [pscustomobject]@{ Success = $true; Message = 'A system restore point was created.' }
    } catch {
        Write-T4WLog ('ERROR restore point failed: ' + $_.Exception.Message)
        return [pscustomobject]@{ Success = $false; Message = ('Could not create a restore point: ' + $_.Exception.Message) }
    }
}

function Get-T4WReport {
    param($Catalog)

    $lines = @()
    $info = $script:T4WSystemInfo
    $lines += 'Tweak4Windows ' + $script:T4WVersion + ' system report'
    $lines += 'Generated: ' + (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
    $lines += 'Windows: ' + $info.Name + ' ' + $info.DisplayVersion + ' (build ' + $info.BuildFull + ')'
    $lines += 'User: ' + $info.UserName + '   Admin: ' + $script:T4WIsAdmin
    $lines += 'PowerShell: ' + $info.PSVersion
    $lines += 'Data folder: ' + $script:T4WDataDir
    $lines += 'Tracked changes: ' + (Get-T4WBaselineCount)
    $lines += ''
    $lines += 'Tweak states:'

    foreach ($tweak in @($Catalog.Tweaks)) {
        $condition = Get-T4WCondition -Tweak $tweak
        $lines += ('  [{0,-10}] {1,-32} {2}' -f $condition.State, $tweak.Id, $tweak.Name)
        if (-not [bool]$condition.Available -and -not [string]::IsNullOrWhiteSpace($condition.Reason)) {
            $lines += ('               ' + $condition.Reason)
        }
    }

    $lines += ''
    $lines += 'Last 25 log lines:'
    if (Test-Path -LiteralPath $script:T4WLogFile) {
        $logLines = @(Get-Content -LiteralPath $script:T4WLogFile -Tail 25 -ErrorAction SilentlyContinue)
        foreach ($logLine in $logLines) { $lines += ('  ' + $logLine) }
    } else {
        $lines += '  (no log yet)'
    }

    return ($lines -join [Environment]::NewLine)
}
