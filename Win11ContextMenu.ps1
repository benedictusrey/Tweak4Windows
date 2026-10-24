#Requires -Version 5.1
<#
.SYNOPSIS
    Switches the Windows 11 right-click context menu between the modern
    (simplified) menu and the classic (native, full) menu.

.DESCRIPTION
    Windows 11 normally shows a simplified context menu and hides the full
    native menu behind "Show more options" (Shift+F10). Windows decides which
    menu to show per user from this registry location:

        HKCU\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32

    * Modern menu:  the key above does not exist.
    * Classic menu: the key exists and its (Default) value is an empty string.

    This script changes only that per-user key. It needs no administrator
    rights, verifies every change it makes, and stores a backup of the state
    it replaced in %LOCALAPPDATA%\Win11ContextMenu\last-change.json.
    File Explorer must restart for the change to become visible; the script
    restarts it for you unless -NoRestart is given.

.PARAMETER Mode
    Menu     Interactive menu (default).
    Classic  Restore the classic (native, full) context menu.
    Modern   Restore the Windows 11 modern context menu.
    Toggle   Switch to whichever of the two menus is not active.
    Status   Show the current state and exit without changing anything.
    Restore  Re-apply the state saved before this tool's most recent change.
             Running Restore again is harmless: it never overwrites the
             backup, so it always returns to the same pre-change state.

.PARAMETER NoRestart
    Do not restart File Explorer. The registry change is still made, but the
    new menu appears only after Explorer restarts or you sign out and in.

.EXAMPLE
    .\Win11ContextMenu.ps1 -Mode Classic

.EXAMPLE
    .\Win11ContextMenu.ps1 -Mode Toggle -NoRestart

.EXAMPLE
    .\Win11ContextMenu.ps1 -Mode Status

.NOTES
    Requirements : Windows 11 (build 22000 or newer), Windows PowerShell 5.1
                   or PowerShell 7.
    Admin rights : not required (the setting is per user).
    Exit codes   : 0 success or nothing to do, 1 error, 2 unsupported OS.
#>
[CmdletBinding()]
param(
    [ValidateSet('Menu', 'Classic', 'Modern', 'Toggle', 'Status', 'Restore')]
    [string]$Mode = 'Menu',

    [switch]$NoRestart,

    # Internal test hooks. Not part of the normal user interface.
    [Parameter(DontShow)]
    [string]$ClsidPath,

    [Parameter(DontShow)]
    [string]$StateDir
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$script:DefaultClsidPath = 'Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}'
if ([string]::IsNullOrWhiteSpace($ClsidPath)) {
    $ClsidPath = $script:DefaultClsidPath
}
$script:ClsidPath = $ClsidPath.TrimEnd('\')
$script:InprocName = 'InprocServer32'
$script:InprocPath = $script:ClsidPath + '\' + $script:InprocName
$script:IsTestMode = ($script:ClsidPath -ne $script:DefaultClsidPath)
$script:NoRestart = [bool]$NoRestart

if ([string]::IsNullOrWhiteSpace($StateDir)) {
    $baseDir = $env:LOCALAPPDATA
    if ([string]::IsNullOrWhiteSpace($baseDir)) {
        $baseDir = [System.IO.Path]::GetTempPath()
    }
    $StateDir = Join-Path -Path $baseDir -ChildPath 'Win11ContextMenu'
}
$script:StateDir = $StateDir
$script:BackupFile = Join-Path -Path $script:StateDir -ChildPath 'last-change.json'

# ---------------------------------------------------------------------------
#  Console output helpers
# ---------------------------------------------------------------------------

function Write-Notice {
    param([string]$Text = '')
    Write-Host $Text
}

function Write-Success {
    param([string]$Text)
    Write-Host $Text -ForegroundColor Green
}

function Write-Caution {
    param([string]$Text)
    Write-Host $Text -ForegroundColor Yellow
}

function Write-Problem {
    param([string]$Text)
    Write-Host $Text -ForegroundColor Red
}

function Write-Heading {
    param([string]$Text)
    Write-Host ''
    Write-Host $Text -ForegroundColor Cyan
}

# ---------------------------------------------------------------------------
#  Environment detection
# ---------------------------------------------------------------------------

function Get-WindowsBuildNumber {
    $build = 0
    try {
        $value = [Microsoft.Win32.Registry]::GetValue(
            'HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion',
            'CurrentBuildNumber',
            $null)
        if ($null -ne $value) {
            $build = [int]$value
        }
    } catch {
        $build = 0
    }
    if ($build -le 0) {
        try {
            $build = [Environment]::OSVersion.Version.Build
        } catch {
            $build = 0
        }
    }
    return [int]$build
}

function Test-Windows11 {
    return ((Get-WindowsBuildNumber) -ge 22000)
}

# ---------------------------------------------------------------------------
#  Registry state, snapshot and restore helpers
# ---------------------------------------------------------------------------

function Get-ContextMenuState {
    $key = $null
    try {
        $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($script:InprocPath, $false)
        if ($null -eq $key) {
            return [pscustomobject]@{
                Kind         = 'Modern'
                HasKey       = $false
                HasDefault   = $false
                DefaultValue = $null
                Display      = 'Windows 11 modern (simplified) menu'
            }
        }

        $hasDefault = $false
        $defaultValue = $null
        if (@($key.GetValueNames()) -contains '') {
            $hasDefault = $true
            $defaultValue = $key.GetValue('', $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
        }

        if ($hasDefault -and ($defaultValue -is [string]) -and ($defaultValue.Length -eq 0)) {
            return [pscustomobject]@{
                Kind         = 'Classic'
                HasKey       = $true
                HasDefault   = $true
                DefaultValue = ''
                Display      = 'classic (native, full) menu'
            }
        }

        if (-not $hasDefault) {
            $display = 'unrecognized registration (InprocServer32 has no default value)'
        } elseif ($defaultValue -is [byte[]]) {
            $display = 'unrecognized registration (InprocServer32 default value is binary)'
        } else {
            $display = "unrecognized registration (InprocServer32 default value: '$([string]$defaultValue)')"
        }

        return [pscustomobject]@{
            Kind         = 'Custom'
            HasKey       = $true
            HasDefault   = $hasDefault
            DefaultValue = $defaultValue
            Display      = $display
        }
    } finally {
        if ($null -ne $key) {
            $key.Close()
        }
    }
}

function Get-InprocSnapshot {
    $exists = $false
    $hasParent = $false
    $entries = @()

    $parent = $null
    $key = $null
    try {
        $parent = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($script:ClsidPath, $false)
        if ($null -ne $parent) {
            $hasParent = $true
            if (@($parent.GetSubKeyNames()) -contains $script:InprocName) {
                $key = $parent.OpenSubKey($script:InprocName, $false)
            }
        }
        if ($null -ne $key) {
            $exists = $true
            foreach ($name in $key.GetValueNames()) {
                $kind = $key.GetValueKind($name)
                $data = $key.GetValue($name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
                $isBytes = $false
                $stored = $data
                if ($data -is [byte[]]) {
                    $isBytes = $true
                    $stored = [Convert]::ToBase64String($data)
                } elseif ($data -is [string[]]) {
                    $stored = @($data)
                }
                $entries += [pscustomobject]@{
                    Name    = [string]$name
                    Kind    = $kind.ToString()
                    IsBytes = $isBytes
                    Data    = $stored
                }
            }
        }
    } finally {
        if ($null -ne $key) {
            $key.Close()
        }
        if ($null -ne $parent) {
            $parent.Close()
        }
    }

    return [pscustomobject]@{
        Exists    = $exists
        HasParent = $hasParent
        Values    = @($entries)
    }
}

function Remove-InprocKey {
    $parent = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($script:ClsidPath, $true)
    if ($null -ne $parent) {
        try {
            if (@($parent.GetSubKeyNames()) -contains $script:InprocName) {
                $parent.DeleteSubKeyTree($script:InprocName, $false)
            }
        } finally {
            $parent.Close()
        }
    }

    # Remove the CLSID key itself only when this removal left it completely
    # empty. If anything else lives there, it is left untouched.
    $prune = $false
    $parent = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($script:ClsidPath, $true)
    if ($null -ne $parent) {
        try {
            $prune = ($parent.ValueCount -eq 0 -and $parent.SubKeyCount -eq 0)
        } finally {
            $parent.Close()
        }
    }
    if ($prune) {
        try {
            [Microsoft.Win32.Registry]::CurrentUser.DeleteSubKey($script:ClsidPath, $false)
        } catch {
            # An empty leftover key has no effect on the context menu.
        }
    }
}

function Test-SnapshotMatch {
    param($Actual, $Expected)

    $actualExists = ($null -ne $Actual) -and [bool]$Actual.Exists
    $expectedExists = ($null -ne $Expected) -and [bool]$Expected.Exists
    if ($actualExists -ne $expectedExists) {
        return $false
    }
    if (-not $expectedExists) {
        return $true
    }

    $actualValues = @{}
    foreach ($value in @($Actual.Values)) {
        if ($null -ne $value) {
            $actualValues[[string]$value.Name] = $value
        }
    }

    $expectedValues = @($Expected.Values | Where-Object { $null -ne $_ })
    if ($actualValues.Count -ne $expectedValues.Count) {
        return $false
    }

    foreach ($expectedValue in $expectedValues) {
        $name = [string]$expectedValue.Name
        if (-not $actualValues.ContainsKey($name)) {
            return $false
        }
        $actualValue = $actualValues[$name]
        if ([string]$actualValue.Kind -ne [string]$expectedValue.Kind) {
            return $false
        }
        if ([bool]$actualValue.IsBytes -ne [bool]$expectedValue.IsBytes) {
            return $false
        }
        if ([bool]$expectedValue.IsBytes) {
            if ([string]$actualValue.Data -ne [string]$expectedValue.Data) {
                return $false
            }
        } else {
            $actualData = @($actualValue.Data)
            $expectedData = @($expectedValue.Data)
            if ($actualData.Count -ne $expectedData.Count) {
                return $false
            }
            for ($index = 0; $index -lt $expectedData.Count; $index++) {
                if ([string]$actualData[$index] -ne [string]$expectedData[$index]) {
                    return $false
                }
            }
        }
    }

    return $true
}

# ---------------------------------------------------------------------------
#  Backup file
# ---------------------------------------------------------------------------

function Save-StateBackup {
    param(
        [Parameter(Mandatory)]
        [ValidateSet('Classic', 'Modern')]
        [string]$Action,

        [Parameter(Mandatory)]
        $Snapshot
    )

    if (-not (Test-Path -LiteralPath $script:StateDir)) {
        New-Item -ItemType Directory -Path $script:StateDir -Force | Out-Null
    }

    $record = [pscustomobject]@{
        Tool           = 'Win11ContextMenu'
        Version        = 1
        Timestamp      = (Get-Date).ToString('o')
        Action         = $Action
        Windows        = [Environment]::OSVersion.Version.ToString()
        InprocServer32 = $Snapshot
    }

    $json = ConvertTo-Json -InputObject $record -Depth 10
    $tempFile = $script:BackupFile + '.tmp'
    [System.IO.File]::WriteAllText($tempFile, $json, (New-Object System.Text.UTF8Encoding($false)))
    Move-Item -LiteralPath $tempFile -Destination $script:BackupFile -Force
}

function Read-StateBackup {
    if (-not (Test-Path -LiteralPath $script:BackupFile)) {
        throw ("No backup found at {0}. Restore is available only after this tool has changed the menu." -f $script:BackupFile)
    }

    try {
        $record = ConvertFrom-Json -InputObject ([System.IO.File]::ReadAllText($script:BackupFile))
    } catch {
        throw ("The backup file could not be read: {0}" -f $_.Exception.Message)
    }

    if ($null -eq $record -or
        -not ($record.PSObject.Properties.Name -contains 'InprocServer32') -or
        $null -eq $record.InprocServer32) {
        throw 'The backup file does not contain the expected data.'
    }

    $saved = $record.InprocServer32
    if (-not ($saved.PSObject.Properties.Name -contains 'Exists') -or
        -not ($saved.PSObject.Properties.Name -contains 'Values')) {
        throw 'The backup file does not contain the expected InprocServer32 state.'
    }

    return $record
}

# ---------------------------------------------------------------------------
#  Applying states
# ---------------------------------------------------------------------------

function Set-ClassicContextMenu {
    $key = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey($script:InprocPath)
    try {
        $key.SetValue('', '', [Microsoft.Win32.RegistryValueKind]::String)
    } finally {
        $key.Close()
    }
    if ((Get-ContextMenuState).Kind -ne 'Classic') {
        throw 'The classic menu registry value was written but could not be verified.'
    }
}

function Set-ModernContextMenu {
    Remove-InprocKey
    if ((Get-ContextMenuState).Kind -ne 'Modern') {
        throw 'The legacy context menu registration could not be removed.'
    }
}

function Apply-Snapshot {
    param([Parameter(Mandatory)]$Snapshot)

    if (-not [bool]$Snapshot.Exists) {
        Remove-InprocKey
        return
    }

    # Rebuild the key from scratch so the result is exactly the snapshot,
    # not the snapshot merged with whatever is currently there.
    Remove-InprocKey
    $key = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey($script:InprocPath)
    try {
        foreach ($value in @($Snapshot.Values)) {
            if ($null -eq $value) {
                continue
            }
            $kind = [System.Enum]::Parse([Microsoft.Win32.RegistryValueKind], [string]$value.Kind)
            if ($kind -eq [Microsoft.Win32.RegistryValueKind]::None -or
                $kind -eq [Microsoft.Win32.RegistryValueKind]::Unknown) {
                continue
            }

            if ([bool]$value.IsBytes) {
                $data = [Convert]::FromBase64String([string]$value.Data)
            } elseif ($kind -eq [Microsoft.Win32.RegistryValueKind]::MultiString) {
                $data = [string[]]@($value.Data)
            } elseif ($kind -eq [Microsoft.Win32.RegistryValueKind]::DWord) {
                $data = [int]$value.Data
            } elseif ($kind -eq [Microsoft.Win32.RegistryValueKind]::QWord) {
                $data = [long]$value.Data
            } else {
                $data = [string]$value.Data
            }

            $key.SetValue([string]$value.Name, $data, $kind)
        }
    } finally {
        $key.Close()
    }
}

function Invoke-ContextMenuChange {
    param(
        [Parameter(Mandatory)]
        [ValidateSet('Classic', 'Modern', 'Toggle', 'Restore')]
        [string]$Action
    )

    if (-not (Test-Windows11)) {
        Write-Caution ("This tool applies to Windows 11 (build 22000 or newer) only; detected build {0}. Nothing was changed." -f (Get-WindowsBuildNumber))
        return 'Unsupported'
    }

    $state = Get-ContextMenuState
    $effective = $Action

    if ($Action -eq 'Toggle') {
        if ($state.Kind -eq 'Classic') {
            $effective = 'Modern'
        } else {
            $effective = 'Classic'
        }
    }

    if ($effective -eq 'Classic' -and $state.Kind -eq 'Classic') {
        Write-Notice 'The classic (native, full) menu is already active. Nothing to do.'
        return 'NoChange'
    }

    if ($effective -eq 'Modern' -and $state.Kind -eq 'Modern') {
        Write-Notice 'The Windows 11 modern menu is already active. Nothing to do.'
        return 'NoChange'
    }

    if ($state.Kind -eq 'Custom' -and $Action -ne 'Restore') {
        Write-Caution 'An unrecognized legacy-handler registration was found; it will be saved in the backup before being replaced.'
    }

    if ($Action -eq 'Restore') {
        $backup = Read-StateBackup
        $expected = $backup.InprocServer32

        if (Test-SnapshotMatch -Actual (Get-InprocSnapshot) -Expected $expected) {
            Write-Notice 'The current state already matches the saved backup. Nothing to do.'
            return 'NoChange'
        }

        Write-Notice 'Restoring the state saved before the last change...'
        Apply-Snapshot -Snapshot $expected

        if (-not (Test-SnapshotMatch -Actual (Get-InprocSnapshot) -Expected $expected)) {
            throw ('The registry was written but verification failed. Backup kept at: ' + $script:BackupFile)
        }
    } else {
        $snapshot = Get-InprocSnapshot
        Save-StateBackup -Action $effective -Snapshot $snapshot

        if ($effective -eq 'Classic') {
            Write-Notice 'Applying the classic (native, full) context menu...'
            Set-ClassicContextMenu
        } else {
            Write-Notice 'Applying the Windows 11 modern context menu...'
            Set-ModernContextMenu
        }
    }

    Write-Success ('Done. Current state: ' + (Get-ContextMenuState).Display)
    return 'Applied'
}

# ---------------------------------------------------------------------------
#  Status display
# ---------------------------------------------------------------------------

function Show-ContextMenuStatus {
    $build = Get-WindowsBuildNumber
    $state = Get-ContextMenuState

    Write-Heading 'Windows 11 context menu'
    if ($build -gt 0) {
        Write-Notice ("  Windows build : {0}" -f $build)
    } else {
        Write-Notice '  Windows build : unknown'
    }
    Write-Notice ("  Registry key  : HKCU\{0}" -f $script:InprocPath)
    Write-Notice ("  Current state : {0}" -f $state.Display)

    switch ($state.Kind) {
        'Modern' {
            Write-Notice '  Right-click   : shows the modern menu; the full menu is under "Show more options" (Shift+F10).'
        }
        'Classic' {
            Write-Notice '  Right-click   : shows the full classic menu directly.'
        }
        default {
            Write-Caution '  Right-click   : state is not recognized; run the tool with -Mode Classic or -Mode Modern to normalize it.'
        }
    }

    if (-not (Test-Windows11)) {
        Write-Caution ("  Note          : switching requires Windows 11 (build 22000+); this PC reports build {0}." -f $build)
    }

    if (Test-Path -LiteralPath $script:BackupFile) {
        Write-Notice ("  Last backup   : {0}" -f $script:BackupFile)
    }
    Write-Notice ''
}

# ---------------------------------------------------------------------------
#  File Explorer restart
# ---------------------------------------------------------------------------

function Restart-ExplorerShell {
    $sessionId = (Get-Process -Id $PID).SessionId
    $shells = @(Get-Process -Name explorer -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $sessionId })
    if ($shells.Count -eq 0) {
        return $false
    }

    Write-Notice 'Restarting File Explorer...'
    foreach ($shell in $shells) {
        try {
            Stop-Process -Id $shell.Id -Force -ErrorAction Stop
        } catch {
            Write-Caution ("Could not stop File Explorer (process {0}): {1}" -f $shell.Id, $_.Exception.Message)
        }
    }

    $deadline = (Get-Date).AddSeconds(20)
    $running = @()
    while ((Get-Date) -lt $deadline) {
        Start-Sleep -Milliseconds 500
        $running = @(Get-Process -Name explorer -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $sessionId })
        if ($running.Count -gt 0) {
            break
        }
    }

    if ($running.Count -eq 0) {
        try {
            Start-Process -FilePath (Join-Path -Path $env:SystemRoot -ChildPath 'explorer.exe') -ErrorAction Stop
        } catch {
            Write-Caution ('Could not start File Explorer: ' + $_.Exception.Message)
            return $false
        }
        while ((Get-Date) -lt $deadline) {
            Start-Sleep -Milliseconds 500
            $running = @(Get-Process -Name explorer -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $sessionId })
            if ($running.Count -gt 0) {
                break
            }
        }
    }

    return ($running.Count -gt 0)
}

function Confirm-AndRestartExplorer {
    param([switch]$Ask)

    if ($script:NoRestart) {
        Write-Caution 'File Explorer was not restarted. Restart it or sign out and back in to see the new menu.'
        return
    }

    if ($script:IsTestMode) {
        Write-Notice 'Test mode: File Explorer restart skipped.'
        return
    }

    if ($Ask) {
        $answer = Read-Host 'Restart File Explorer now so the change takes effect? [Y/n]'
        if ($null -ne $answer -and $answer.Trim().ToLowerInvariant().StartsWith('n')) {
            Write-Caution 'Skipped restarting File Explorer. Restart it or sign out and back in to see the new menu.'
            return
        }
    }

    if (Restart-ExplorerShell) {
        Write-Success 'File Explorer restarted; the new context menu is active.'
    } else {
        Write-Caution 'File Explorer could not be restarted automatically. Restart it or sign out and back in to see the new menu.'
    }
}

# ---------------------------------------------------------------------------
#  Interactive menu
# ---------------------------------------------------------------------------

function Show-MainMenu {
    Write-Heading 'Choose an action'

    while ($true) {
        $state = Get-ContextMenuState
        Write-Notice ("Current: {0}" -f $state.Display)
        Write-Notice ''
        Write-Notice '  1  Use the classic (native, full) context menu'
        Write-Notice '  2  Use the Windows 11 modern context menu'
        Write-Notice '  3  Toggle between the two menus'
        Write-Notice '  4  Show detailed status'
        Write-Notice '  5  Restore the state from before the last change'
        Write-Notice '  Q  Quit'
        Write-Notice ''

        $choice = Read-Host 'Select'
        if ($null -eq $choice) {
            break
        }
        $choice = $choice.Trim()

        Write-Notice ''
        try {
            switch ($choice.ToLowerInvariant()) {
                '1' {
                    $result = Invoke-ContextMenuChange -Action Classic
                    if ($result -eq 'Applied') {
                        Confirm-AndRestartExplorer -Ask
                    }
                }
                '2' {
                    $result = Invoke-ContextMenuChange -Action Modern
                    if ($result -eq 'Applied') {
                        Confirm-AndRestartExplorer -Ask
                    }
                }
                '3' {
                    $result = Invoke-ContextMenuChange -Action Toggle
                    if ($result -eq 'Applied') {
                        Confirm-AndRestartExplorer -Ask
                    }
                }
                '4' {
                    Show-ContextMenuStatus
                }
                '5' {
                    $result = Invoke-ContextMenuChange -Action Restore
                    if ($result -eq 'Applied') {
                        Confirm-AndRestartExplorer -Ask
                    }
                }
                'q' {
                    return
                }
                '' {
                    # Empty input: just redraw the menu.
                }
                default {
                    Write-Caution 'Enter 1, 2, 3, 4, 5 or Q.'
                }
            }
        } catch {
            Write-Problem ('ERROR: ' + $_.Exception.Message)
        }
        Write-Notice ''
    }
}

# ---------------------------------------------------------------------------
#  Entry point
# ---------------------------------------------------------------------------

try {
    if ($Mode -eq 'Status') {
        Show-ContextMenuStatus
        exit 0
    }

    if ($Mode -eq 'Menu') {
        Write-Heading 'Windows 11 Context Menu'
        Write-Notice 'Switch between the modern Windows 11 menu and the classic native menu.'
        Show-ContextMenuStatus
        Show-MainMenu
        exit 0
    }

    $result = Invoke-ContextMenuChange -Action $Mode
    if ($result -eq 'Applied') {
        Confirm-AndRestartExplorer
        exit 0
    }
    if ($result -eq 'Unsupported') {
        exit 2
    }
    exit 0
} catch {
    Write-Problem ('ERROR: ' + $_.Exception.Message)
    exit 1
}
