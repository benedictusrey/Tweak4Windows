#Requires -Version 5.1
<#
.SYNOPSIS
    Tweak4Windows - a local, reversible tweak utility for Windows 11 and 10.

.DESCRIPTION
    Opens a desktop interface for browsing and toggling Windows settings.
    Every tweak that Tweak4Windows changes is snapshotted first, so the exact
    previous registry values, keys, and service startup types can be restored.
    The portable EXE launches the app without a console window; a tray icon
    keeps Open, About, and Exit available while the app is running.

.PARAMETER SelfTest
    Runs catalog validation and isolated engine tests without opening the UI.
    Test registry data is written under HKCU\Software\Tweak4WindowsSelfTest and
    removed afterwards.

.PARAMETER RenderShot
    Internal design check. Builds the window off-screen and writes a PNG to the
    given path, then exits without touching settings.

.PARAMETER RenderTheme
    dark or light - used together with RenderShot.

.PARAMETER RenderView
    overview (Dashboard), specs, all, a category id, or a page id such as
    cleanup, uninstall, startup, tools, or about - used together with RenderShot.

.PARAMETER DataDir
    Internal override for the state folder (used by tests).

.EXAMPLE
    .\Tweak4Windows.ps1 -SelfTest

.NOTES
    Windows PowerShell 5.1 (STA) or PowerShell 7 with -STA for the UI.
    No internet access is used. State is stored under %LOCALAPPDATA%\Tweak4Windows.
#>
[CmdletBinding()]
param(
    [switch]$SelfTest,
    [Parameter(DontShow)][switch]$UiSelfTest,
    [string]$RenderShot,
    [ValidateSet('dark', 'light')][string]$RenderTheme = 'dark',
    [string]$RenderView = 'all',
    [Parameter(DontShow)][int]$RenderWidth = 1200,
    [Parameter(DontShow)][int]$RenderHeight = 800,
    [Parameter(DontShow)][switch]$SmokeTest,
    [Parameter(DontShow)][string]$DataDir
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$script:T4WRoot = $PSScriptRoot
. (Join-Path $script:T4WRoot 'lib\Engine.ps1')
. (Join-Path $script:T4WRoot 'TweakCatalog.ps1')
. (Join-Path $script:T4WRoot 'lib\Operations.ps1')
. (Join-Path $script:T4WRoot 'lib\Cleanup.ps1')
. (Join-Path $script:T4WRoot 'lib\Startup.ps1')
. (Join-Path $script:T4WRoot 'lib\Uninstall.ps1')
. (Join-Path $script:T4WRoot 'lib\Health.ps1')
. (Join-Path $script:T4WRoot 'lib\HealthIndex.ps1')
. (Join-Path $script:T4WRoot 'lib\Specs.ps1')

try {
    Initialize-T4WEngine -DataDir $DataDir
    $script:T4WCatalog = Get-T4WCatalog
} catch {
    Write-Host ('Tweak4Windows could not start: ' + $_.Exception.Message) -ForegroundColor Red
    exit 1
}

# ---------------------------------------------------------------------------
#  Self-test
# ---------------------------------------------------------------------------

function Add-T4WSelfTestResult {
    param([string]$Name, [bool]$Ok, [string]$Detail = '')
    $script:T4WSelfTestResults += [pscustomobject]@{ Name = $Name; Ok = $Ok; Detail = $Detail }
    if ($Ok) {
        Write-Host ('  PASS  ' + $Name) -ForegroundColor Green
    } else {
        Write-Host ('  FAIL  ' + $Name + '  ' + $Detail) -ForegroundColor Red
    }
}

function Test-T4WSelfTestValue {
    param($Info, [string]$ExpectedKind, $ExpectedData)
    if (-not [bool]$Info.Exists) { return $false }
    if ([string]$Info.Kind -ne $ExpectedKind) { return $false }
    if ($ExpectedKind -eq 'DWord' -or $ExpectedKind -eq 'QWord') {
        return ([int64]$Info.Data -eq [int64]$ExpectedData)
    }
    return ([string]$Info.Data -eq [string]$ExpectedData)
}

function Invoke-T4WSelfTest {
    $script:T4WSelfTestResults = @()
    $selfTestData = Join-Path ([System.IO.Path]::GetTempPath()) ('Tweak4WindowsSelfTest_' + [guid]::NewGuid().ToString('N'))
    $testRoot = 'Software\Tweak4WindowsSelfTest'
    $toolsTestRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('Tweak4WindowsToolsSelfTest_' + [guid]::NewGuid().ToString('N'))

    Write-Host ''
    Write-Host 'Tweak4Windows self-test'
    Write-Host ('  ' + $script:T4WSystemInfo.Name + '  build ' + $script:T4WSystemInfo.BuildFull + '  admin=' + $script:T4WIsAdmin)
    Write-Host ''

    Write-Host 'Catalog validation' -ForegroundColor Cyan
    $categories = @{}
    foreach ($category in @($script:T4WCatalog.Categories)) {
        if ($categories.ContainsKey($category.Id)) {
            Add-T4WSelfTestResult ('category id ' + $category.Id) $false 'duplicate category id'
        } else {
            $categories[$category.Id] = $category
        }
        if ([string]::IsNullOrWhiteSpace($category.Name)) {
            Add-T4WSelfTestResult ('category name ' + $category.Id) $false 'missing name'
        }
    }

    $ids = @{}
    $valueOwners = @{}
    $catalogErrors = 0
    foreach ($tweak in @($script:T4WCatalog.Tweaks)) {
        if ($ids.ContainsKey($tweak.Id)) {
            Add-T4WSelfTestResult ('tweak id ' + $tweak.Id) $false 'duplicate tweak id'
            $catalogErrors++
            continue
        }
        $ids[$tweak.Id] = $true

        if (-not $categories.ContainsKey($tweak.Category)) {
            Add-T4WSelfTestResult ('tweak category ' + $tweak.Id) $false ('unknown category ' + $tweak.Category)
            $catalogErrors++
        }
        if ([string]::IsNullOrWhiteSpace($tweak.Name) -or [string]::IsNullOrWhiteSpace($tweak.Description)) {
            Add-T4WSelfTestResult ('tweak copy ' + $tweak.Id) $false 'missing name or description'
            $catalogErrors++
        }
        $declarativeChange = (@($tweak.Values).Count + @($tweak.Services).Count) -gt 0
        $hasWork = $declarativeChange -or (@($tweak.SnapshotKeys).Count -gt 0) -or ($null -ne $tweak.CustomApply)
        if ($declarativeChange -and $null -ne $tweak.CustomApply) {
            Add-T4WSelfTestResult ('tweak shape ' + $tweak.Id) $false 'custom apply cannot be combined with value/service operations'
            $catalogErrors++
        }
        if (-not $hasWork) {
            Add-T4WSelfTestResult ('tweak shape ' + $tweak.Id) $false 'no operations defined'
            $catalogErrors++
        }
        if ($null -ne $tweak.CustomApply -and @($tweak.SnapshotKeys).Count -eq 0) {
            Add-T4WSelfTestResult ('tweak shape ' + $tweak.Id) $false 'custom apply needs SnapshotKeys so rollback can restore it'
            $catalogErrors++
        }

        foreach ($op in @($tweak.Values)) {
            if ([string]::IsNullOrWhiteSpace($op.Path) -or [string]::IsNullOrWhiteSpace($op.Kind)) {
                Add-T4WSelfTestResult ('value op ' + $tweak.Id) $false 'missing path or kind'
                $catalogErrors++
            }
            if ($op.HasOff -and $null -eq $op.Off) {
                Add-T4WSelfTestResult ('value op off ' + $tweak.Id) $false 'Off declared but empty'
                $catalogErrors++
            }
            $opId = ([string]$op.Hive + '|' + [string]$op.Path + '|' + [string]$op.Name).ToLowerInvariant()
            if ($valueOwners.ContainsKey($opId) -and $valueOwners[$opId] -ne $tweak.Id) {
                Add-T4WSelfTestResult ('overlap ' + $tweak.Id) $true ('also changed by ' + $valueOwners[$opId])
            } else {
                $valueOwners[$opId] = $tweak.Id
            }
        }

        try {
            $condition = Get-T4WCondition -Tweak $tweak
            Add-T4WSelfTestResult ('state ' + $tweak.Id + ' [' + $condition.State + ']') ($condition.State -ne 'Error') ([string]$condition.StateDetail)
        } catch {
            Add-T4WSelfTestResult ('state ' + $tweak.Id) $false $_.Exception.Message
            $catalogErrors++
        }
    }

    $available = 0
    foreach ($tweak in @($script:T4WCatalog.Tweaks)) {
        $condition = Get-T4WCondition -Tweak $tweak
        if ([bool]$condition.Available) { $available++ }
    }
    Add-T4WSelfTestResult ('catalog loaded (' + @($script:T4WCatalog.Tweaks).Count + ' tweaks, ' + $available + ' available)') ($catalogErrors -eq 0) ($catalogErrors.ToString() + ' catalog error(s)')

    Write-Host ''
    Write-Host 'Engine isolation tests' -ForegroundColor Cyan
    try {
        try { Remove-T4WRegKeyTree -Hive HKCU -Path $testRoot } catch { }

        $valuesPath = $testRoot + '\Values'
        $snapshotPath = $testRoot + '\Snapshot'

        Set-T4WRegValue -Hive HKCU -Path $valuesPath -Name 'Dword' -Kind 'DWord' -Data 5
        Set-T4WRegValue -Hive HKCU -Path $valuesPath -Name 'Str' -Kind 'String' -Data 'original'
        Set-T4WRegValue -Hive HKCU -Path $snapshotPath -Name '' -Kind 'String' -Data ''
        Set-T4WRegValue -Hive HKCU -Path $snapshotPath -Name 'ChildVal' -Kind 'String' -Data 'keep'
        Set-T4WRegValue -Hive HKCU -Path ($snapshotPath + '\Sub') -Name 'Leaf' -Kind 'String' -Data 'leaf'

        Initialize-T4WEngine -DataDir $selfTestData

        $testTweak = New-T4WTweak -Id 'selftest-values' -Name 'Self-test values' -Description 'Internal engine test.' -Category 'system' `
            -Values @(
                (New-T4WRegOp 'HKCU' $valuesPath 'Dword' 'DWord' 1 0),
                (New-T4WRegOp 'HKCU' $valuesPath 'Str' 'String' 'changed' 'restored'),
                (New-T4WRegOp 'HKCU' $valuesPath 'Missing' 'DWord' 42)
            ) `
            -SnapshotKeys @((New-T4WKeySnapshot 'HKCU' $snapshotPath))

        $initial = Get-T4WCondition -Tweak $testTweak
        Add-T4WSelfTestResult ('initial state Off') ([string]$initial.State -eq 'Off') ([string]$initial.State)

        $applyResult = Invoke-T4WTweak -Tweak $testTweak -Desired 'On'
        $on = Get-T4WCondition -Tweak $testTweak
        $dwordOn = Get-T4WRegValueInfo -Hive HKCU -Path $valuesPath -Name 'Dword'
        $strOn = Get-T4WRegValueInfo -Hive HKCU -Path $valuesPath -Name 'Str'
        $missingOn = Get-T4WRegValueInfo -Hive HKCU -Path $valuesPath -Name 'Missing'
        $applyOk = ([string]$on.State -eq 'On') -and
            (Test-T4WSelfTestValue $dwordOn 'DWord' 1) -and
            (Test-T4WSelfTestValue $strOn 'String' 'changed') -and
            (Test-T4WSelfTestValue $missingOn 'DWord' 42) -and
            ((Get-T4WBaselineCount) -eq 1) -and
            ($applyResult -isnot [array]) -and
            ([string]$applyResult.Result -eq 'Applied')
        Add-T4WSelfTestResult 'apply On writes values, captures a baseline, and returns one result' $applyOk

        # Remove the snapshotted key behind the engine's back. Toggling back
        # must restore it exactly from the baseline.
        Remove-T4WRegKeyTree -Hive HKCU -Path $snapshotPath
        $restoreResult = Invoke-T4WTweak -Tweak $testTweak -Desired 'Off'
        $dwordBack = Get-T4WRegValueInfo -Hive HKCU -Path $valuesPath -Name 'Dword'
        $strBack = Get-T4WRegValueInfo -Hive HKCU -Path $valuesPath -Name 'Str'
        $missingBack = Get-T4WRegValueInfo -Hive HKCU -Path $valuesPath -Name 'Missing'
        $snapDefault = Get-T4WRegValueInfo -Hive HKCU -Path $snapshotPath -Name ''
        $snapChild = Get-T4WRegValueInfo -Hive HKCU -Path $snapshotPath -Name 'ChildVal'
        $snapLeaf = Get-T4WRegValueInfo -Hive HKCU -Path ($snapshotPath + '\Sub') -Name 'Leaf'
        $restoreOk = (Test-T4WSelfTestValue $dwordBack 'DWord' 5) -and
            (Test-T4WSelfTestValue $strBack 'String' 'original') -and
            (-not [bool]$missingBack.Exists) -and
            (Test-T4WSelfTestValue $snapDefault 'String' '') -and
            (Test-T4WSelfTestValue $snapChild 'String' 'keep') -and
            (Test-T4WSelfTestValue $snapLeaf 'String' 'leaf') -and
            ((Get-T4WBaselineCount) -eq 0) -and
            ($restoreResult -isnot [array]) -and
            ([string]$restoreResult.Result -eq 'Restored')
        Add-T4WSelfTestResult 'toggling back restores exact values, key, and subkey' $restoreOk

        [void](Invoke-T4WTweak -Tweak $testTweak -Desired 'On')
        $revert = Invoke-T4WRevertAll
        $dwordReverted = Get-T4WRegValueInfo -Hive HKCU -Path $valuesPath -Name 'Dword'
        $revertOk = ([int]$revert.Restored -eq 1) -and
            ((Get-T4WBaselineCount) -eq 0) -and
            (Test-T4WSelfTestValue $dwordReverted 'DWord' 5)
        Add-T4WSelfTestResult 'revert all removes tracked changes' $revertOk

        # Write the On state without a baseline, then invoke Off. The engine
        # must capture a baseline and restore it later.
        Set-T4WRegValue -Hive HKCU -Path $valuesPath -Name 'Dword' -Kind 'DWord' -Data 1
        Set-T4WRegValue -Hive HKCU -Path $valuesPath -Name 'Str' -Kind 'String' -Data 'changed'
        Set-T4WRegValue -Hive HKCU -Path $valuesPath -Name 'Missing' -Kind 'DWord' -Data 42
        [void](Invoke-T4WTweak -Tweak $testTweak -Desired 'Off')
        $dwordOff = Get-T4WRegValueInfo -Hive HKCU -Path $valuesPath -Name 'Dword'
        $missingOff = Get-T4WRegValueInfo -Hive HKCU -Path $valuesPath -Name 'Missing'
        $offOk = ((Get-T4WBaselineCount) -eq 1) -and
            (Test-T4WSelfTestValue $dwordOff 'DWord' 0) -and
            (-not [bool]$missingOff.Exists)
        Add-T4WSelfTestResult 'Off without a prior baseline deletes values correctly' $offOk

        [void](Invoke-T4WRevertAll)
        $dwordFinal = Get-T4WRegValueInfo -Hive HKCU -Path $valuesPath -Name 'Dword'
        $missingFinal = Get-T4WRegValueInfo -Hive HKCU -Path $valuesPath -Name 'Missing'
        $finalOk = ((Get-T4WBaselineCount) -eq 0) -and
            (Test-T4WSelfTestValue $dwordFinal 'DWord' 1) -and
            (Test-T4WSelfTestValue $missingFinal 'DWord' 42)
        Add-T4WSelfTestResult 'revert restores a state that predated the app change' $finalOk

        $script:T4WSelfTestCustomPath = $testRoot + '\Custom'
        $customTweak = New-T4WTweak -Id 'selftest-custom' -Name 'Self-test custom' -Description 'Internal custom test.' -Category 'system' `
            -SnapshotKeys @((New-T4WKeySnapshot 'HKCU' $script:T4WSelfTestCustomPath)) `
            -CustomState {
                $v = Get-T4WRegValueInfo -Hive HKCU -Path $script:T4WSelfTestCustomPath -Name 'State'
                if ([bool]$v.Exists -and [int]$v.Data -eq 1) { return 'On' }
                return 'Off'
            } `
            -CustomApply {
                param($Direction)
                $value = if ($Direction -eq 'On') { 1 } else { 0 }
                Set-T4WRegValue -Hive HKCU -Path $script:T4WSelfTestCustomPath -Name 'State' -Kind 'DWord' -Data $value
            }

        $customBefore = Get-T4WCondition -Tweak $customTweak
        [void](Invoke-T4WTweak -Tweak $customTweak -Desired 'On')
        $customOn = Get-T4WCondition -Tweak $customTweak
        [void](Invoke-T4WTweak -Tweak $customTweak -Desired 'Off')
        $customAfter = Get-T4WCondition -Tweak $customTweak
        $customStateValue = Get-T4WRegValueInfo -Hive HKCU -Path $script:T4WSelfTestCustomPath -Name 'State'
        $customOk = ([string]$customBefore.State -eq 'Off') -and
            ([string]$customOn.State -eq 'On') -and
            ([string]$customAfter.State -eq 'Off') -and
            (-not [bool]$customStateValue.Exists) -and
            ((Get-T4WBaselineCount) -eq 0)
        Add-T4WSelfTestResult 'custom state and custom apply round-trip' $customOk

        $stateExists = Test-Path -LiteralPath (Join-Path $selfTestData 'state.json')
        Add-T4WSelfTestResult 'state file written' $stateExists

        Write-Host ''
        Write-Host 'Tool engine isolation tests' -ForegroundColor Cyan
        New-Item -ItemType Directory -Path $toolsTestRoot -Force | Out-Null
        $script:T4WQuarantineTestRoots = @($toolsTestRoot)
        $script:T4WStartupTestRoots = @($toolsTestRoot)

        # Cleanup with age and pattern filtering in a synthetic tree.
        $cleanRoot = Join-Path $toolsTestRoot 'CleanupRoot'
        New-Item -ItemType Directory -Path (Join-Path $cleanRoot 'sub') -Force | Out-Null
        $cleanOld = Join-Path $cleanRoot 'old.tmp'
        $cleanNew = Join-Path $cleanRoot 'sub\new.tmp'
        $cleanKeep = Join-Path $cleanRoot 'keep.log'
        Set-Content -LiteralPath $cleanOld -Value ('x' * 1024)
        Set-Content -LiteralPath $cleanNew -Value ('y' * 1024)
        Set-Content -LiteralPath $cleanKeep -Value ('z' * 256)
        (Get-Item -LiteralPath $cleanOld).LastWriteTime = (Get-Date).AddDays(-3)
        (Get-Item -LiteralPath $cleanNew).LastWriteTime = (Get-Date).AddDays(-3)
        $cleanupCategory = New-T4WCleanupCategory -Id 'selftest-clean' -Name 'Self-test cleanup' -Description 'Internal cleanup test.' -Roots @($cleanRoot) -Patterns @('*.tmp') -AgeApplies
        $cleanupScan = @(Get-T4WCleanupScan -Categories @($cleanupCategory) -AgeHours 24)
        $cleanupResult = Invoke-T4WCleanup -Categories @($cleanupCategory) -AgeHours 24
        $cleanupOk = ($cleanupScan[0].FileCount -eq 2) -and
            ($cleanupResult.Files -eq 2) -and
            (-not (Test-Path -LiteralPath $cleanOld)) -and
            (-not (Test-Path -LiteralPath $cleanNew)) -and
            (Test-Path -LiteralPath $cleanKeep)
        Add-T4WSelfTestResult 'cleanup scan and delete honor age and patterns' $cleanupOk

        # Quarantine move and restore.
        $quarantineSource = Join-Path $toolsTestRoot 'AcmeWidget'
        New-Item -ItemType Directory -Path $quarantineSource -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $quarantineSource 'data.txt') -Value ('q' * 512)
        $quarantineBatch = New-T4WQuarantineBatch -Source 'Self-test' -Entries @([pscustomobject]@{
            Path = $quarantineSource; Kind = 'Directory'; SizeBytes = 512
            Reason = 'self-test'; Confidence = 'High'
        })
        $quarantineList = @(Get-T4WQuarantineBatches)
        $quarantineRestore = if ($quarantineList.Count -gt 0) { Restore-T4WQuarantineBatch -Batch $quarantineList[0] } else { $null }
        $quarantineOk = ($quarantineBatch.Moved -eq 1) -and
            ($quarantineList.Count -eq 1) -and
            ($null -ne $quarantineRestore -and $quarantineRestore.Restored -eq 1) -and
            (Test-Path -LiteralPath (Join-Path $quarantineSource 'data.txt'))
        Add-T4WSelfTestResult 'quarantine moves and restores a folder' $quarantineOk

        # Startup registry backup and restore.
        $startupKey = $testRoot + '\StartupRun'
        Set-T4WRegValue -Hive HKCU -Path $startupKey -Name 'AcmeStartup' -Kind 'String' -Data 'C:\Acme\app.exe'
        $startupEntry = [pscustomobject]@{
            Id = Get-T4WStableId ('Registry|HKCU|Registry64|' + $startupKey + '|AcmeStartup')
            Kind = 'Registry'; Name = 'AcmeStartup'; Command = 'C:\Acme\app.exe'; Source = 'Self-test'
            Hive = 'HKCU'; View = 'Registry64'; RegistryPath = $startupKey; ValueName = 'AcmeStartup'
            RequiresAdmin = $false; IsSecurity = $false; IsSystem = $false; IsRunOnce = $false
        }
        [void](Disable-T4WStartupEntry -Entry $startupEntry)
        $startupValueOff = Get-T4WRegValueInfo -Hive HKCU -Path $startupKey -Name 'AcmeStartup'
        $startupDisabledList = @(Get-T4WStartupDisabledEntries)
        $startupOffOk = (-not [bool]$startupValueOff.Exists) -and ($startupDisabledList.Count -eq 1)
        Enable-T4WStartupEntry -Entry $startupDisabledList[0]
        $startupValueOn = Get-T4WRegValueInfo -Hive HKCU -Path $startupKey -Name 'AcmeStartup'
        $startupOk = $startupOffOk -and [bool]$startupValueOn.Exists -and ([string]$startupValueOn.Data -eq 'C:\Acme\app.exe')
        Add-T4WSelfTestResult 'startup registry disable and restore' $startupOk

        # Startup folder shortcut backup and restore.
        $startupFolder = Join-Path $toolsTestRoot 'StartupFolder'
        New-Item -ItemType Directory -Path $startupFolder -Force | Out-Null
        $startupFile = Join-Path $startupFolder 'Acme Widget.lnk'
        Set-Content -LiteralPath $startupFile -Value 'placeholder'
        $fileEntry = [pscustomobject]@{
            Id = Get-T4WStableId ('File|' + $startupFile.ToLowerInvariant())
            Kind = 'File'; Name = 'Acme Widget'; Command = 'C:\Acme\app.exe'; Source = 'Self-test folder'
            Hive = $null; View = $null; RegistryPath = $null; ValueName = $null
            OriginalPath = $startupFile; BackupPath = $null
            RequiresAdmin = $false; IsSecurity = $false; IsSystem = $false; IsRunOnce = $false
        }
        [void](Disable-T4WStartupEntry -Entry $fileEntry)
        $fileMoved = -not (Test-Path -LiteralPath $startupFile)
        $fileDisabledList = @(Get-T4WStartupDisabledEntries | Where-Object { $_.Id -eq $fileEntry.Id })
        if ($fileDisabledList.Count -gt 0) { Enable-T4WStartupEntry -Entry $fileDisabledList[0] }
        $fileStartupOk = $fileMoved -and (Test-Path -LiteralPath $startupFile)
        Add-T4WSelfTestResult 'startup shortcut disable and restore' $fileStartupOk

        # Program and Appx enumeration are read-only.
        $programCount = @(Get-T4WInstalledPrograms).Count
        Add-T4WSelfTestResult ('installed program enumeration (' + $programCount + ')') ($programCount -gt 0)
        $storeAppCount = @(Get-T4WStoreApps -IncludeProtected).Count
        Add-T4WSelfTestResult ('Windows app enumeration (' + $storeAppCount + ')') ($storeAppCount -gt 0)

        # Leftover scanner against a synthetic tree.
        $leftoverRoot = Join-Path $toolsTestRoot 'LeftoverRoot'
        $leftoverTarget = Join-Path $leftoverRoot 'AcmeWidget'
        New-Item -ItemType Directory -Path $leftoverTarget -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $leftoverTarget 'left.bin') -Value ('l' * 256)
        $leftoverScan = Find-T4WLeftoverCandidates -DisplayName 'AcmeWidget' -Publisher 'Acme' `
            -Roots @([pscustomobject]@{ Path = $leftoverRoot; Depth = 2; Admin = $false; Label = 'Self-test' }) -SkipStartMenu
        $leftoverMatches = @($leftoverScan.Candidates | Where-Object { $_.Path -eq $leftoverTarget })
        $leftoverOk = ($leftoverMatches.Count -eq 1) -and ([string]$leftoverMatches[0].Confidence -eq 'High')
        Add-T4WSelfTestResult 'leftover scanner finds a high-confidence match' $leftoverOk

        $health = Get-T4WHealthSnapshot
        $healthOk = ([long]$health.TotalMemory -gt 0) -and ([long]$health.DiskTotal -gt 0) -and (@($health.TopProcesses).Count -gt 0)
        Add-T4WSelfTestResult 'health metrics are available' $healthOk

        # Deterministic index math: weights, normalization, and missing checks.
        $modelGroups = @(
            @{ Id = 'performance'; Weight = 250 },
            @{ Id = 'stability'; Weight = 300 },
            @{ Id = 'security'; Weight = 250 },
            @{ Id = 'maintenance'; Weight = 200 }
        )
        $modelChecks = @()
        for ($i = 0; $i -lt $modelGroups.Count; $i++) {
            $modelChecks += New-T4WHealthCheck -Id ('model-' + $i) -Group $modelGroups[$i].Id -Label ('Model ' + $i) -Weight $modelGroups[$i].Weight -Score 1.0
        }
        $perfectIndex = New-T4WHealthIndex -Checks $modelChecks
        $partialChecks = @($modelChecks)
        $partialChecks[2] = New-T4WHealthCheck -Id 'model-2' -Group 'security' -Label 'Model 2' -Weight 250 -Score $null
        $partialIndex = New-T4WHealthIndex -Checks $partialChecks
        $zeroIndex = New-T4WHealthIndex -Checks @($modelChecks | ForEach-Object {
            New-T4WHealthCheck -Id $_.Id -Group $_.Group -Label $_.Label -Weight $_.Weight -Score 0.0
        })
        $indexModelOk = ($perfectIndex.Score -eq 1000) -and ($perfectIndex.Coverage -eq 100) -and
            ($partialIndex.Score -eq 1000) -and ($partialIndex.Coverage -eq 75) -and
            ($zeroIndex.Score -eq 0) -and ($perfectIndex.TotalWeight -eq 1000) -and (@($perfectIndex.Groups).Count -eq 4)
        Add-T4WSelfTestResult 'health index weighting, normalization, and coverage' $indexModelOk

        $liveIndex = Get-T4WSystemHealthIndex -Force
        $liveWeight = 0
        $nullableScores = 0
        foreach ($check in @($liveIndex.Checks)) {
            $liveWeight += [int]$check.Weight
            if ($null -eq $check.Score) { $nullableScores++ }
        }
        $liveIndexOk = ($liveWeight -eq 1000) -and (@($liveIndex.Checks).Count -eq 11) -and
            ($null -ne $liveIndex.Score) -and ($liveIndex.Score -ge 0) -and ($liveIndex.Score -le 1000) -and
            ($null -ne $liveIndex.Coverage) -and (-not [string]::IsNullOrWhiteSpace([string]$liveIndex.Grade))
        Add-T4WSelfTestResult ('live system index (' + $liveIndex.Score + '/1000, ' + $liveIndex.Coverage + '% coverage)') $liveIndexOk

        $securitySnapshot = Get-T4WSecuritySnapshot -Force
        $securityOk = (@($securitySnapshot.Posture).Count -ge 4) -and ($null -ne $securitySnapshot.Antivirus) -and
            ($null -ne $securitySnapshot.Firewall) -and ($null -ne $securitySnapshot.SecureBoot)
        Add-T4WSelfTestResult 'security posture checks are available' $securityOk

        $specs = Get-T4WSystemSpecs -Force
        $specsOk = ([string]::IsNullOrWhiteSpace([string]$specs.Os.Name) -eq $false) -and
            (@($specs.Processors).Count -gt 0) -and ([long]$specs.Memory.TotalBytes -gt 0) -and
            ([string]::IsNullOrWhiteSpace([string]$specs.Firmware.BiosVersion) -eq $false)
        Add-T4WSelfTestResult ('hardware inventory (' + @($specs.Storage.Disks).Count + ' disk(s), ' + @($specs.Network).Count + ' adapter(s))') $specsOk

        $specsReport = Get-T4WSpecsReport -Specs $specs
        $macLeak = $false
        foreach ($adapter in @($specs.Network)) {
            if (-not [string]::IsNullOrWhiteSpace([string]$adapter.Mac) -and $specsReport.Contains([string]$adapter.Mac)) { $macLeak = $true }
        }
        $reportOk = ($specsReport.Length -gt 500) -and (-not $macLeak) -and ($specsReport.Contains([string]$specs.Os.Name))
        Add-T4WSelfTestResult 'specifications report omits identifiers by default' $reportOk
    } catch {
        Add-T4WSelfTestResult 'engine tests' $false $_.Exception.Message
    } finally {
        try { Remove-T4WRegKeyTree -Hive HKCU -Path $testRoot } catch { }
        try { Remove-Item -LiteralPath $selfTestData -Recurse -Force -ErrorAction SilentlyContinue } catch { }
        try { Remove-Item -LiteralPath $toolsTestRoot -Recurse -Force -ErrorAction SilentlyContinue } catch { }
        $script:T4WQuarantineTestRoots = @()
        $script:T4WStartupTestRoots = @()
    }

    $failed = @($script:T4WSelfTestResults | Where-Object { -not $_.Ok })
    Write-Host ''
    if ($failed.Count -eq 0) {
        Write-Host ('All ' + @($script:T4WSelfTestResults).Count + ' checks passed.') -ForegroundColor Green
    } else {
        Write-Host ($failed.Count.ToString() + ' check(s) failed.') -ForegroundColor Red
    }
    Write-Host ''
    return $failed.Count
}

# ---------------------------------------------------------------------------
#  Run
# ---------------------------------------------------------------------------

if ($SelfTest) {
    $failures = Invoke-T4WSelfTest
    if ($failures -gt 0) { exit 1 }
    exit 0
}

try {
    Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase -ErrorAction Stop
} catch {
    Write-Host ('WPF is not available in this PowerShell session: ' + $_.Exception.Message) -ForegroundColor Red
    exit 1
}

if ([Threading.Thread]::CurrentThread.ApartmentState -ne [Threading.ApartmentState]::STA) {
    if (-not [string]::IsNullOrWhiteSpace($RenderShot)) {
        Write-Host 'RenderShot requires an STA PowerShell session. Run with powershell.exe -STA.' -ForegroundColor Red
        exit 1
    }
    $exePath = (Get-Process -Id $PID).Path
    $arguments = @('-NoLogo', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-STA', '-File', ('"' + $PSCommandPath + '"'))
    try {
        Start-Process -FilePath $exePath -ArgumentList $arguments -WindowStyle Hidden | Out-Null
        exit 0
    } catch {
        Write-Host ('Could not relaunch in a single-threaded apartment: ' + $_.Exception.Message) -ForegroundColor Red
        exit 1
    }
}

try {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class T4WNative {
    [DllImport("user32.dll")]
    public static extern bool SetProcessDPIAware();
    [DllImport("dwmapi.dll")]
    public static extern int DwmSetWindowAttribute(IntPtr hwnd, int attribute, ref int value, int size);
    [DllImport("shell32.dll", CharSet = CharSet.Unicode)]
    public static extern int SetCurrentProcessExplicitAppUserModelID(string appID);
}
'@ -ErrorAction Stop
    [void][T4WNative]::SetProcessDPIAware()
    [void][T4WNative]::SetCurrentProcessExplicitAppUserModelID('BenedictusRH.Tweak4Windows')
} catch { }

. (Join-Path $script:T4WRoot 'lib\Interface.ps1')
. (Join-Path $script:T4WRoot 'lib\Pages.Overview.ps1')
. (Join-Path $script:T4WRoot 'lib\Pages.Specs.ps1')
. (Join-Path $script:T4WRoot 'lib\Pages.Cleanup.ps1')
. (Join-Path $script:T4WRoot 'lib\Pages.Uninstall.ps1')
. (Join-Path $script:T4WRoot 'lib\Pages.Startup.ps1')
. (Join-Path $script:T4WRoot 'lib\Pages.About.ps1')

$script:T4WNoAnimations = [bool]($UiSelfTest -or $SmokeTest -or (-not [string]::IsNullOrWhiteSpace($RenderShot)))

try {
    $iconRoot = Join-Path $script:T4WRoot 'assets'
    $brandImagePath = Join-Path $iconRoot 'Tweak4Windows-256.png'
    $trayIconPath = Join-Path $iconRoot 'Tweak4Windows.ico'
    if (-not (Test-Path -LiteralPath $brandImagePath)) { $brandImagePath = $trayIconPath }
    $window = New-T4WMainWindow -Catalog $script:T4WCatalog -SystemInfo $script:T4WSystemInfo -XamlPath (Join-Path $script:T4WRoot 'Tweak4Windows.xaml') -IconPath $brandImagePath -BrandImagePath $brandImagePath

    if ($UiSelfTest) {
        $uiFailures = Invoke-T4WUiSelfTest
        if ($uiFailures -gt 0) { exit 1 }
        exit 0
    }

    if (-not [string]::IsNullOrWhiteSpace($RenderShot)) {
        Write-T4WWindowRender -Window $window -Path $RenderShot -Theme $RenderTheme -View $RenderView -Width $RenderWidth -Height $RenderHeight
        exit 0
    }

    if ($SmokeTest) {
        $window.WindowStartupLocation = [System.Windows.WindowStartupLocation]::Manual
        $window.Left = -20000
        $window.Top = -20000
        $window.ShowInTaskbar = $false
        $script:T4WSmokeTimer = New-Object System.Windows.Threading.DispatcherTimer
        $script:T4WSmokeTimer.Interval = [TimeSpan]::FromMilliseconds(1500)
        $script:T4WSmokeTimer.Add_Tick({
            param($sender, $eventArgs)
            $sender.Stop()
            if ($null -ne $script:T4WWindow) { $script:T4WWindow.Close() }
        })
        $script:T4WSmokeTimer.Start()
    }

    $mutex = New-Object System.Threading.Mutex($false, 'Local\Tweak4Windows.SingleInstance')
    $hasHandle = $false
    try {
        $hasHandle = $mutex.WaitOne(0, $false)
        if (-not $hasHandle) {
            [void][System.Windows.MessageBox]::Show('Tweak4Windows is already running.', 'Tweak4Windows', 'OK', 'Information')
            exit 0
        }
        $script:T4WMutex = $mutex
        $script:T4WMutexHeld = $true

        if (-not $SmokeTest) {
            [void](Initialize-T4WTrayIcon -IconPath $trayIconPath -Window $window)
        }

        [void]$window.ShowDialog()
    } finally {
        if ($hasHandle) {
            try { $mutex.ReleaseMutex() } catch { }
        }
        try { $mutex.Dispose() } catch { }
    }
    exit 0
} catch {
    $message = $_.Exception.Message
    try { Write-T4WLog ('FATAL UI: ' + $_.Exception.ToString()) } catch { }
    $headless = $SelfTest -or $UiSelfTest -or $SmokeTest -or (-not [string]::IsNullOrWhiteSpace($RenderShot))
    if ($headless) {
        Write-Host ('ERROR: ' + $message) -ForegroundColor Red
        Write-Host ('Details: ' + $script:T4WLogFile) -ForegroundColor Red
    } else {
        try {
            [void][System.Windows.MessageBox]::Show(('Tweak4Windows encountered an error:' + [Environment]::NewLine + [Environment]::NewLine + $message + [Environment]::NewLine + [Environment]::NewLine + 'Details are in:' + [Environment]::NewLine + $script:T4WLogFile), 'Tweak4Windows', 'OK', 'Error')
        } catch {
            Write-Host ('ERROR: ' + $message) -ForegroundColor Red
        }
    }
    exit 1
}
