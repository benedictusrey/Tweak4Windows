# Startup.ps1 - part of Tweak4Windows
# Enumerates and reversibly disables startup entries from Run keys and the
# Startup folders. Security software entries are intentionally read-only.

$script:T4WStartupTestRoots = @()

$script:T4WStartupSecurityPatterns = @(
    'defender', 'msmpeng', 'securityhealth', 'windefend', 'mcafee', 'norton',
    'kaspersky', 'bitdefender', 'avast', 'avg', 'eset', 'malwarebytes',
    'sophos', 'trend micro', 'webroot', 'avira', 'dr.web', 'f-secure',
    'g data', 'comodo', 'zonealarm', 'crowdstrike', 'sentinelone',
    'carbon black', 'elastic endpoint', '360 security'
)

function Get-T4WStartupFolders {
    $folders = @()
    if (-not [string]::IsNullOrWhiteSpace($env:APPDATA)) {
        $folders += [pscustomobject]@{
            Path      = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Startup'
            Source    = 'Startup folder (current user)'
            Admin     = $false
        }
    }
    if (-not [string]::IsNullOrWhiteSpace($env:ProgramData)) {
        $folders += [pscustomobject]@{
            Path      = Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs\Startup'
            Source    = 'Startup folder (all users)'
            Admin     = $true
        }
    }
    return @($folders)
}

function Get-T4WStartupRegistryViewName {
    param($View)
    if ([string]$View -eq 'Registry32') { return '32-bit' }
    return '64-bit'
}

function Open-T4WStartupBaseKey {
    param([string]$Hive, [string]$View)
    $hiveEnum = if ($Hive -eq 'HKLM') { [Microsoft.Win32.RegistryHive]::LocalMachine } else { [Microsoft.Win32.RegistryHive]::CurrentUser }
    $viewEnum = if ($View -eq 'Registry32') { [Microsoft.Win32.RegistryView]::Registry32 } else { [Microsoft.Win32.RegistryView]::Registry64 }
    return [Microsoft.Win32.RegistryKey]::OpenBaseKey($hiveEnum, $viewEnum)
}

function Get-T4WStartupSecurityFlag {
    param([string]$Name, [string]$Command)
    $text = ($Name + ' ' + $Command).ToLowerInvariant()
    foreach ($pattern in $script:T4WStartupSecurityPatterns) {
        if ($text.Contains($pattern)) { return $true }
    }
    return $false
}

function Get-T4WStartupSystemFlag {
    param([string]$Command)
    if ([string]::IsNullOrWhiteSpace($Command)) { return $false }
    $lower = $Command.ToLowerInvariant()
    $windows = if ([string]::IsNullOrWhiteSpace($env:SystemRoot)) { '' } else { $env:SystemRoot.ToLowerInvariant() }
    if (-not [string]::IsNullOrWhiteSpace($windows) -and $lower.Contains($windows + '\')) { return $true }
    if ($lower.Contains('\windowsapps\')) { return $true }
    return $false
}

function Get-T4WStartupActiveEntries {
    $entries = @()
    $seen = @{}

    $registryLocations = @(
        [pscustomobject]@{ Hive = 'HKCU'; View = 'Registry64'; Path = 'Software\Microsoft\Windows\CurrentVersion\Run'; Source = 'Registry (current user)' },
        [pscustomobject]@{ Hive = 'HKCU'; View = 'Registry64'; Path = 'Software\Microsoft\Windows\CurrentVersion\RunOnce'; Source = 'Run once (current user)' },
        [pscustomobject]@{ Hive = 'HKCU'; View = 'Registry32'; Path = 'Software\Microsoft\Windows\CurrentVersion\Run'; Source = 'Registry (current user)' },
        [pscustomobject]@{ Hive = 'HKCU'; View = 'Registry32'; Path = 'Software\Microsoft\Windows\CurrentVersion\RunOnce'; Source = 'Run once (current user)' },
        [pscustomobject]@{ Hive = 'HKLM'; View = 'Registry64'; Path = 'Software\Microsoft\Windows\CurrentVersion\Run'; Source = 'Registry (all users)' },
        [pscustomobject]@{ Hive = 'HKLM'; View = 'Registry64'; Path = 'Software\Microsoft\Windows\CurrentVersion\RunOnce'; Source = 'Run once (all users)' },
        [pscustomobject]@{ Hive = 'HKLM'; View = 'Registry32'; Path = 'Software\Microsoft\Windows\CurrentVersion\Run'; Source = 'Registry (all users, 32-bit)' },
        [pscustomobject]@{ Hive = 'HKLM'; View = 'Registry32'; Path = 'Software\Microsoft\Windows\CurrentVersion\RunOnce'; Source = 'Run once (all users, 32-bit)' }
    )

    foreach ($location in $registryLocations) {
        $base = $null
        $key = $null
        try {
            $base = Open-T4WStartupBaseKey -Hive $location.Hive -View $location.View
            $key = $base.OpenSubKey($location.Path, $false)
            if ($null -eq $key) { continue }
            foreach ($valueName in @($key.GetValueNames())) {
                if ([string]::IsNullOrWhiteSpace($valueName)) { continue }
                $viewKey = if ($location.Hive -eq 'HKLM') { $location.View } else { 'shared' }
                $dedupe = ($location.Hive + '|' + $viewKey + '|' + $location.Path + '|' + $valueName).ToLowerInvariant()
                if ($seen.ContainsKey($dedupe)) { continue }
                $seen[$dedupe] = $true
                try {
                    $kind = $key.GetValueKind($valueName)
                    $data = $key.GetValue($valueName, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
                } catch { continue }
                $command = [string]$data
                if ([string]::IsNullOrWhiteSpace($command)) { continue }
                $stored = ConvertTo-T4WStoredValue -Name $valueName -Kind $kind -Data $data
                $id = Get-T4WStableId ('Registry|' + $location.Hive + '|' + $location.View + '|' + $location.Path + '|' + $valueName)
                $isSecurity = Get-T4WStartupSecurityFlag -Name $valueName -Command $command
                $isSystem = Get-T4WStartupSystemFlag -Command $command
                $entries += [pscustomobject]@{
                    Id            = $id
                    Kind          = 'Registry'
                    Name          = $valueName
                    Command       = $command
                    Source        = $location.Source
                    Hive          = $location.Hive
                    View          = $location.View
                    RegistryPath  = $location.Path
                    ValueName     = $valueName
                    Value         = $stored
                    OriginalPath  = $null
                    BackupPath    = $null
                    RequiresAdmin = ($location.Hive -eq 'HKLM')
                    IsSecurity    = $isSecurity
                    IsSystem      = $isSystem
                    IsRunOnce     = $location.Path.EndsWith('RunOnce')
                    DisabledAt    = $null
                }
            }
        } catch {
            Write-T4WLog ('WARN startup registry scan failed for ' + $location.Source + ': ' + $_.Exception.Message)
        } finally {
            if ($null -ne $key) { $key.Close() }
            if ($null -ne $base) { $base.Close() }
        }
    }

    $shell = $null
    try { $shell = New-Object -ComObject WScript.Shell } catch { }
    foreach ($folder in @(Get-T4WStartupFolders)) {
        if (-not (Test-Path -LiteralPath $folder.Path)) { continue }
        foreach ($file in @(Get-ChildItem -LiteralPath $folder.Path -File -Force -ErrorAction SilentlyContinue)) {
            if ($file.Name -ieq 'desktop.ini') { continue }
            $command = $file.FullName
            if ($file.Extension -ieq '.lnk' -and $null -ne $shell) {
                try {
                    $shortcut = $shell.CreateShortcut($file.FullName)
                    if (-not [string]::IsNullOrWhiteSpace([string]$shortcut.TargetPath)) {
                        $command = [string]$shortcut.TargetPath
                        if (-not [string]::IsNullOrWhiteSpace([string]$shortcut.Arguments)) {
                            $command += ' ' + [string]$shortcut.Arguments
                        }
                    }
                } catch { }
            }
            $id = Get-T4WStableId ('File|' + $file.FullName.ToLowerInvariant())
            $entries += [pscustomobject]@{
                Id            = $id
                Kind          = 'File'
                Name          = $file.BaseName
                Command       = $command
                Source        = $folder.Source
                Hive          = $null
                View          = $null
                RegistryPath  = $null
                ValueName     = $null
                Value         = $null
                OriginalPath  = $file.FullName
                BackupPath    = $null
                RequiresAdmin = [bool]$folder.Admin
                IsSecurity    = (Get-T4WStartupSecurityFlag -Name $file.Name -Command $command)
                IsSystem      = (Get-T4WStartupSystemFlag -Command $command)
                IsRunOnce     = $false
                DisabledAt    = $null
            }
        }
    }
    if ($null -ne $shell) { try { [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($shell) } catch { } }

    return @($entries | Sort-Object Name, Source)
}

function Get-T4WStartupDisabledEntries {
    $entries = @()
    foreach ($id in @($script:T4WStartupDisabled.Keys)) {
        $record = $script:T4WStartupDisabled[$id]
        if ($null -eq $record) { continue }
        $entries += [pscustomobject]@{
            Id            = [string]$id
            Kind          = [string]$record.Kind
            Name          = [string]$record.Name
            Command       = [string]$record.Command
            Source        = [string]$record.Source
            Hive          = [string]$record.Hive
            View          = [string]$record.View
            RegistryPath  = [string]$record.RegistryPath
            ValueName     = [string]$record.ValueName
            Value         = $record.Value
            OriginalPath  = [string]$record.OriginalPath
            BackupPath    = [string]$record.BackupPath
            RequiresAdmin = [bool]$record.RequiresAdmin
            IsSecurity    = [bool]$record.IsSecurity
            IsSystem      = [bool]$record.IsSystem
            IsRunOnce     = [bool]$record.IsRunOnce
            DisabledAt    = [string]$record.DisabledAt
            Record        = $record
        }
    }
    return @($entries | Sort-Object Name)
}

function Get-T4WStartupSummary {
    $active = @(Get-T4WStartupActiveEntries)
    $disabled = @(Get-T4WStartupDisabledEntries)
    return [pscustomobject]@{
        Active        = $active.Count
        Disabled      = $disabled.Count
        Security      = @($active | Where-Object { $_.IsSecurity }).Count
    }
}

function Test-T4WStartupFileAllowed {
    param([string]$Path)
    $roots = @()
    foreach ($folder in @(Get-T4WStartupFolders)) { $roots += [string]$folder.Path }
    $roots += @($script:T4WStartupTestRoots)
    return (Test-T4WPathUnderRoots -Path $Path -Roots $roots)
}

function Save-T4WStartupRecord {
    param([string]$Id, $Record)
    $script:T4WStartupDisabled[$Id] = $Record
}

function Remove-T4WStartupRecord {
    param([string]$Id)
    [void]$script:T4WStartupDisabled.Remove($Id)
}

function Disable-T4WStartupEntry {
    param([Parameter(Mandatory)]$Entry)

    if ([bool]$Entry.IsSecurity) {
        throw 'Security software startup entries are protected and cannot be disabled here.'
    }
    if ([bool]$Entry.RequiresAdmin -and -not $script:T4WIsAdmin) {
        throw 'This startup entry requires administrator rights.'
    }
    if ([string]::IsNullOrWhiteSpace([string]$Entry.Id)) {
        throw 'The startup entry is missing an identifier.'
    }
    if ($script:T4WStartupDisabled.ContainsKey([string]$Entry.Id)) {
        return Get-T4WStartupDisabledEntries | Where-Object { $_.Id -eq [string]$Entry.Id }
    }

    $timestamp = (Get-Date).ToString('o')
    if ([string]$Entry.Kind -eq 'Registry') {
        $base = $null
        $key = $null
        try {
            $base = Open-T4WStartupBaseKey -Hive ([string]$Entry.Hive) -View ([string]$Entry.View)
            $key = $base.OpenSubKey([string]$Entry.RegistryPath, $true)
            if ($null -eq $key) { throw 'The startup registry key no longer exists.' }
            if (-not (@($key.GetValueNames()) -contains [string]$Entry.ValueName)) {
                throw 'The startup registry value no longer exists.'
            }
            $kind = $key.GetValueKind([string]$Entry.ValueName)
            $data = $key.GetValue([string]$Entry.ValueName, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
            $stored = ConvertTo-T4WStoredValue -Name ([string]$Entry.ValueName) -Kind $kind -Data $data

            $record = [ordered]@{
                Id            = [string]$Entry.Id
                Kind          = 'Registry'
                Name          = [string]$Entry.Name
                Command       = [string]$Entry.Command
                Source        = [string]$Entry.Source
                Hive          = [string]$Entry.Hive
                View          = [string]$Entry.View
                RegistryPath  = [string]$Entry.RegistryPath
                ValueName     = [string]$Entry.ValueName
                Value         = $stored
                OriginalPath  = $null
                BackupPath    = $null
                RequiresAdmin = [bool]$Entry.RequiresAdmin
                IsSecurity    = [bool]$Entry.IsSecurity
                IsSystem      = [bool]$Entry.IsSystem
                IsRunOnce     = [bool]$Entry.IsRunOnce
                DisabledAt    = $timestamp
            }
            Save-T4WStartupRecord -Id ([string]$Entry.Id) -Record ([pscustomobject]$record)
            if (-not (Save-T4WState)) {
                Remove-T4WStartupRecord -Id ([string]$Entry.Id)
                throw 'The startup backup could not be saved. Nothing was changed.'
            }
            try {
                $key.DeleteValue([string]$Entry.ValueName, $false)
            } catch {
                Remove-T4WStartupRecord -Id ([string]$Entry.Id)
                [void](Save-T4WState)
                throw
            }
            if (@($key.GetValueNames()) -contains [string]$Entry.ValueName) {
                Remove-T4WStartupRecord -Id ([string]$Entry.Id)
                [void](Save-T4WState)
                throw 'The startup value could not be removed.'
            }
            Write-T4WLog ('Disabled startup entry ' + $Entry.Name + ' (' + $Entry.Source + ').')
            return Get-T4WStartupDisabledEntries | Where-Object { $_.Id -eq [string]$Entry.Id }
        } finally {
            if ($null -ne $key) { $key.Close() }
            if ($null -ne $base) { $base.Close() }
        }
    }

    if ([string]$Entry.Kind -eq 'File') {
        $original = [string]$Entry.OriginalPath
        if (-not (Test-T4WStartupFileAllowed -Path $original)) {
            throw 'The startup file is not inside a recognized Startup folder.'
        }
        if (-not (Test-Path -LiteralPath $original)) {
            throw 'The startup file no longer exists.'
        }
        $backupRoot = Join-Path $script:T4WStartupBackupDir ([string]$Entry.Id)
        if (-not (Test-Path -LiteralPath $backupRoot)) {
            New-Item -ItemType Directory -Path $backupRoot -Force | Out-Null
        }
        $leaf = [System.IO.Path]::GetFileName($original)
        $backup = Join-Path $backupRoot $leaf
        if (Test-Path -LiteralPath $backup) {
            $backup = Join-Path $backupRoot (([guid]::NewGuid().ToString('N').Substring(0, 6)) + '_' + $leaf)
        }
        $record = [ordered]@{
            Id            = [string]$Entry.Id
            Kind          = 'File'
            Name          = [string]$Entry.Name
            Command       = [string]$Entry.Command
            Source        = [string]$Entry.Source
            Hive          = $null
            View          = $null
            RegistryPath  = $null
            ValueName     = $null
            Value         = $null
            OriginalPath  = $original
            BackupPath    = $backup
            RequiresAdmin = [bool]$Entry.RequiresAdmin
            IsSecurity    = [bool]$Entry.IsSecurity
            IsSystem      = [bool]$Entry.IsSystem
            IsRunOnce     = $false
            DisabledAt    = $timestamp
        }
        Save-T4WStartupRecord -Id ([string]$Entry.Id) -Record ([pscustomobject]$record)
        if (-not (Save-T4WState)) {
            Remove-T4WStartupRecord -Id ([string]$Entry.Id)
            throw 'The startup backup could not be saved. Nothing was changed.'
        }
        try {
            [System.IO.File]::Move($original, $backup)
        } catch {
            Remove-T4WStartupRecord -Id ([string]$Entry.Id)
            [void](Save-T4WState)
            throw
        }
        Write-T4WLog ('Disabled startup shortcut ' + $Entry.Name + '.')
        return Get-T4WStartupDisabledEntries | Where-Object { $_.Id -eq [string]$Entry.Id }
    }

    throw 'Unknown startup entry type.'
}

function Enable-T4WStartupEntry {
    param([Parameter(Mandatory)]$Entry)

    $id = [string]$Entry.Id
    if (-not $script:T4WStartupDisabled.ContainsKey($id)) {
        throw 'This startup entry is not recorded as disabled.'
    }
    $record = $script:T4WStartupDisabled[$id]
    if ([bool]$record.RequiresAdmin -and -not $script:T4WIsAdmin) {
        throw 'This startup entry requires administrator rights.'
    }

    if ([string]$record.Kind -eq 'Registry') {
        $base = $null
        $key = $null
        try {
            $base = Open-T4WStartupBaseKey -Hive ([string]$record.Hive) -View ([string]$record.View)
            $key = $base.CreateSubKey([string]$record.RegistryPath)
            if (@($key.GetValueNames()) -contains [string]$record.ValueName) {
                throw 'A startup value with this name already exists.'
            }
            $kind = [System.Enum]::Parse([Microsoft.Win32.RegistryValueKind], [string]$record.Value.Kind)
            $data = ConvertFrom-T4WStoredValue -Stored $record.Value
            $key.SetValue([string]$record.ValueName, $data, $kind)
            if (-not (@($key.GetValueNames()) -contains [string]$record.ValueName)) {
                throw 'The startup value could not be restored.'
            }
            Remove-T4WStartupRecord -Id $id
            [void](Save-T4WState)
            Write-T4WLog ('Restored startup entry ' + $record.Name + '.')
            return
        } finally {
            if ($null -ne $key) { $key.Close() }
            if ($null -ne $base) { $base.Close() }
        }
    }

    if ([string]$record.Kind -eq 'File') {
        $original = [string]$record.OriginalPath
        $backup = [string]$record.BackupPath
        if (-not (Test-T4WStartupFileAllowed -Path $original)) {
            throw 'The original Startup folder is not recognized.'
        }
        if (Test-Path -LiteralPath $original) {
            throw 'A file with this name already exists in the Startup folder.'
        }
        if (-not (Test-Path -LiteralPath $backup)) {
            throw 'The saved startup file is missing from the backup folder.'
        }
        $parent = Split-Path -Parent $original
        if (-not (Test-Path -LiteralPath $parent)) {
            New-Item -ItemType Directory -Path $parent -Force | Out-Null
        }
        [System.IO.File]::Move($backup, $original)
        $backupParent = Split-Path -Parent $backup
        if ((Test-Path -LiteralPath $backupParent) -and @(Get-ChildItem -LiteralPath $backupParent -Force -ErrorAction SilentlyContinue).Count -eq 0) {
            Remove-Item -LiteralPath $backupParent -Force -ErrorAction SilentlyContinue
        }
        Remove-T4WStartupRecord -Id $id
        [void](Save-T4WState)
        Write-T4WLog ('Restored startup shortcut ' + $record.Name + '.')
        return
    }

    throw 'Unknown startup entry type.'
}
