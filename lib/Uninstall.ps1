# Uninstall.ps1 - part of Tweak4Windows
# Installed program discovery, official uninstaller launch, Windows app
# management, and confidence-scored leftover scanning for safe quarantine.

$script:T4WAppxFriendlyNames = @{
    'Microsoft.BingWeather'                    = 'Weather'
    'Microsoft.BingNews'                       = 'News'
    'Microsoft.MicrosoftSolitaireCollection'   = 'Solitaire Collection'
    'Clipchamp.Clipchamp'                      = 'Clipchamp'
    'MicrosoftTeams'                           = 'Teams (consumer)'
    'Microsoft.GetHelp'                        = 'Get Help'
    'Microsoft.Getstarted'                     = 'Tips'
    'Microsoft.People'                         = 'People'
    'Microsoft.MicrosoftOfficeHub'             = 'Microsoft Office hub'
    'Microsoft.YourPhone'                      = 'Phone Link'
    'Microsoft.WindowsMaps'                    = 'Maps'
    'Microsoft.ZuneMusic'                      = 'Media Player (legacy)'
    'Microsoft.ZuneVideo'                      = 'Movies & TV'
    'Microsoft.WindowsFeedbackHub'             = 'Feedback Hub'
    'Microsoft.MixedReality.Portal'            = 'Mixed Reality Portal'
    'Microsoft.SkypeApp'                       = 'Skype'
    'Microsoft.XboxGamingOverlay'              = 'Xbox Game Bar'
    'Microsoft.XboxGameOverlay'                = 'Xbox Game Overlay'
    'Microsoft.GamingApp'                      = 'Xbox'
    'Microsoft.Xbox.TCUI'                      = 'Xbox TCUI'
    'Microsoft.XboxIdentityProvider'           = 'Xbox Identity Provider'
    'Microsoft.WindowsCalculator'              = 'Calculator'
    'Microsoft.Windows.Photos'                 = 'Photos'
    'Microsoft.WindowsCamera'                  = 'Camera'
    'Microsoft.Paint'                          = 'Paint'
    'Microsoft.WindowsNotepad'                 = 'Notepad'
    'Microsoft.WindowsTerminal'                = 'Terminal'
    'Microsoft.WindowsStore'                   = 'Microsoft Store'
    'Microsoft.DesktopAppInstaller'            = 'App Installer'
    'Microsoft.ScreenSketch'                   = 'Snipping Tool'
    'Microsoft.WindowsSoundRecorder'           = 'Sound Recorder'
    'Microsoft.WindowsAlarms'                  = 'Clock'
    'Microsoft.WindowsCommunicationsApps'      = 'Mail and Calendar'
}

$script:T4WAppxCriticalNames = @(
    'Microsoft.WindowsStore', 'Microsoft.DesktopAppInstaller',
    'Microsoft.Windows.ShellExperienceHost', 'Microsoft.Windows.StartMenuExperienceHost',
    'Microsoft.Windows.Search', 'Microsoft.AAD.BrokerPlugin',
    'Microsoft.AccountsControl', 'Microsoft.LockApp',
    'Microsoft.Windows.SecureAssessmentBrowser', 'Microsoft.UI.Xaml',
    'Microsoft.VCLibs', 'Microsoft.NET.Native', 'Microsoft.Services.Store.Engagement',
    'Microsoft.WindowsAppRuntime', 'Microsoft.WinJS',
    'Microsoft.MicrosoftEdge', 'Microsoft.MicrosoftEdge.Stable',
    'Microsoft.AV1VideoExtension', 'Microsoft.AVCEncoderVideoExtension',
    'Microsoft.HEVCVideoExtension', 'Microsoft.HEVCVideoExtensions',
    'Microsoft.VP9VideoExtensions', 'Microsoft.WebMediaExtensions',
    'Microsoft.WebpImageExtension', 'Microsoft.RawImageExtension',
    'Microsoft.HEIFImageExtension', 'Microsoft.MPEG2VideoExtension',
    'Microsoft.ApplicationCompatibilityEnhancements'
)

$script:T4WAppxSuggestedNames = @(
    'Microsoft.BingWeather', 'Microsoft.BingNews', 'Microsoft.MicrosoftSolitaireCollection',
    'Clipchamp.Clipchamp', 'MicrosoftTeams', 'Microsoft.GetHelp', 'Microsoft.Getstarted',
    'Microsoft.People', 'Microsoft.MicrosoftOfficeHub', 'Microsoft.YourPhone',
    'Microsoft.WindowsMaps', 'Microsoft.ZuneMusic', 'Microsoft.ZuneVideo',
    'Microsoft.WindowsFeedbackHub', 'Microsoft.MixedReality.Portal', 'Microsoft.SkypeApp',
    'Microsoft.XboxGamingOverlay', 'Microsoft.XboxGameOverlay', 'Microsoft.Xbox.TCUI',
    'Microsoft.XboxIdentityProvider', 'Microsoft.GamingApp'
)

function Get-T4WProgramRegistryString {
    param($Key, [string]$Name)
    try {
        $value = $Key.GetValue($Name, $null)
        if ($null -eq $value) { return '' }
        return [string]$value
    } catch { return '' }
}

function Get-T4WProgramRegistryInt {
    param($Key, [string]$Name)
    try {
        $value = $Key.GetValue($Name, $null)
        if ($null -eq $value) { return 0 }
        return [int]$value
    } catch { return 0 }
}

function Get-T4WInstalledPrograms {
    param([switch]$IncludeSystem)

    $locations = @(
        [pscustomobject]@{ Hive = 'HKLM'; View = 'Registry64'; Path = 'SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'; Source = 'All users' },
        [pscustomobject]@{ Hive = 'HKLM'; View = 'Registry32'; Path = 'SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'; Source = 'All users, 32-bit' },
        [pscustomobject]@{ Hive = 'HKCU'; View = 'Registry64'; Path = 'SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'; Source = 'Current user' },
        [pscustomobject]@{ Hive = 'HKCU'; View = 'Registry32'; Path = 'SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'; Source = 'Current user' }
    )

    $programs = @()
    $seen = @{}
    foreach ($location in $locations) {
        $base = $null
        $uninstallKey = $null
        try {
            $base = Open-T4WStartupBaseKey -Hive $location.Hive -View $location.View
            $uninstallKey = $base.OpenSubKey($location.Path, $false)
            if ($null -eq $uninstallKey) { continue }
            foreach ($subName in @($uninstallKey.GetSubKeyNames())) {
                $sub = $null
                try {
                    $sub = $uninstallKey.OpenSubKey($subName, $false)
                    if ($null -eq $sub) { continue }
                    $displayName = (Get-T4WProgramRegistryString -Key $sub -Name 'DisplayName').Trim()
                    if ([string]::IsNullOrWhiteSpace($displayName)) { continue }

                    $publisher = (Get-T4WProgramRegistryString -Key $sub -Name 'Publisher').Trim()
                    $version = (Get-T4WProgramRegistryString -Key $sub -Name 'DisplayVersion').Trim()
                    $installLocation = (Get-T4WProgramRegistryString -Key $sub -Name 'InstallLocation').Trim().Trim('"')
                    $uninstallString = (Get-T4WProgramRegistryString -Key $sub -Name 'UninstallString').Trim()
                    $quietString = (Get-T4WProgramRegistryString -Key $sub -Name 'QuietUninstallString').Trim()
                    $releaseType = (Get-T4WProgramRegistryString -Key $sub -Name 'ReleaseType').Trim()
                    $parentKey = (Get-T4WProgramRegistryString -Key $sub -Name 'ParentKeyName').Trim()
                    $systemComponent = Get-T4WProgramRegistryInt -Key $sub -Name 'SystemComponent'
                    $sizeKb = Get-T4WProgramRegistryInt -Key $sub -Name 'EstimatedSize'
                    $displayIcon = (Get-T4WProgramRegistryString -Key $sub -Name 'DisplayIcon').Trim()
                    $installDate = (Get-T4WProgramRegistryString -Key $sub -Name 'InstallDate').Trim()

                    $isUpdate = ($releaseType -in @('Update', 'Hotfix', 'Security Update')) -or
                        ($displayName -like 'Update for *') -or ($displayName -like 'Security Update for *')
                    $isSystem = ($systemComponent -eq 1) -or (-not [string]::IsNullOrWhiteSpace($parentKey)) -or $isUpdate
                    if ($isSystem -and -not $IncludeSystem) { continue }

                    $dedupe = (ConvertTo-T4WNormalizedName $displayName) + '|' +
                        (ConvertTo-T4WNormalizedName $version) + '|' + (ConvertTo-T4WNormalizedName $publisher)
                    if ($seen.ContainsKey($dedupe)) { continue }
                    $seen[$dedupe] = $true

                    $id = Get-T4WStableId ('Program|' + $location.Hive + '|' + $location.View + '|' + $location.Path + '|' + $subName)
                    $programs += [pscustomobject]@{
                        Id                 = $id
                        DisplayName        = $displayName
                        Publisher          = $publisher
                        Version            = $version
                        InstallLocation    = $installLocation
                        UninstallString    = $uninstallString
                        QuietUninstallString = $quietString
                        DisplayIcon        = $displayIcon
                        InstallDate        = $installDate
                        SizeBytes          = [long]$sizeKb * 1024L
                        Hive               = $location.Hive
                        View               = $location.View
                        Source             = $location.Source
                        RegistryPath       = $location.Path + '\' + $subName
                        RequiresAdmin      = ($location.Hive -eq 'HKLM')
                        IsSystemComponent  = [bool]$isSystem
                        IsUpdate           = [bool]$isUpdate
                    }
                } finally {
                    if ($null -ne $sub) { $sub.Close() }
                }
            }
        } catch {
            Write-T4WLog ('WARN program enumeration failed for ' + $location.Source + ': ' + $_.Exception.Message)
        } finally {
            if ($null -ne $uninstallKey) { $uninstallKey.Close() }
            if ($null -ne $base) { $base.Close() }
        }
    }

    return @($programs | Sort-Object DisplayName, Publisher)
}

function Start-T4WProgramUninstall {
    param([Parameter(Mandatory)]$Program)

    $command = [string]$Program.UninstallString
    if ([string]::IsNullOrWhiteSpace($command)) {
        $command = [string]$Program.QuietUninstallString
    }
    if ([string]::IsNullOrWhiteSpace($command)) {
        throw 'This program does not provide an uninstall command.'
    }

    $sameDir = $false
    if (-not [string]::IsNullOrWhiteSpace([string]$Program.InstallLocation) -and
        (Test-Path -LiteralPath ([string]$Program.InstallLocation))) {
        $sameDir = $true
    }

    $cmdExe = Join-Path $env:SystemRoot 'System32\cmd.exe'
    $arguments = '/c ' + $command
    $process = $null
    $elevated = $false
    try {
        if ([bool]$Program.RequiresAdmin -and -not $script:T4WIsAdmin) {
            $elevated = $true
            $startArgs = @{
                FilePath     = $cmdExe
                ArgumentList = $arguments
                Verb         = 'RunAs'
                Wait         = $true
                PassThru     = $true
            }
            if ($sameDir) { $startArgs['WorkingDirectory'] = [string]$Program.InstallLocation }
            $process = Start-Process @startArgs
        } else {
            $startArgs = @{
                FilePath     = $cmdExe
                ArgumentList = $arguments
                Wait         = $true
                PassThru     = $true
            }
            if ($sameDir) { $startArgs['WorkingDirectory'] = [string]$Program.InstallLocation }
            $process = Start-Process @startArgs
        }
    } catch {
        Write-T4WLog ('Uninstall launch failed for ' + $Program.DisplayName + ': ' + $_.Exception.Message)
        throw ('The uninstaller could not be started: ' + $_.Exception.Message)
    }

    $exitCode = $null
    if ($null -ne $process) {
        try { $exitCode = [int]$process.ExitCode } catch { }
    }
    Start-Sleep -Milliseconds 900

    $stillInstalled = $false
    try {
        $after = @(Get-T4WInstalledPrograms -IncludeSystem)
        foreach ($entry in $after) {
            if ([string]$entry.Id -eq [string]$Program.Id) { $stillInstalled = $true; break }
            if ($entry.DisplayName -eq $Program.DisplayName -and $entry.Publisher -eq $Program.Publisher) {
                $stillInstalled = $true
                break
            }
        }
    } catch { }

    Write-T4WLog ('Ran uninstaller for ' + $Program.DisplayName + ' (exit=' + $exitCode + ', stillInstalled=' + $stillInstalled + ', elevated=' + $elevated + ').')
    return [pscustomobject]@{
        ExitCode      = $exitCode
        StillInstalled = $stillInstalled
        Elevated      = $elevated
        Command       = $command
    }
}

function Add-T4WRecentUninstall {
    param([Parameter(Mandatory)]$Program)
    $record = [pscustomobject]@{
        Id              = [string]$Program.Id
        Name            = [string]$Program.DisplayName
        Publisher       = [string]$Program.Publisher
        Version         = [string]$Program.Version
        InstallLocation = [string]$Program.InstallLocation
        When            = (Get-Date).ToString('o')
    }
    $list = @(Get-T4WPref -Name 'RecentUninstalls' -Default @())
    $list = @($list | Where-Object { -not ([string]$_.Name -eq $record.Name -and [string]$_.Publisher -eq $record.Publisher) })
    $list = @($record) + @($list)
    if ($list.Count -gt 10) { $list = @($list[0..9]) }
    Set-T4WPref -Name 'RecentUninstalls' -Value @($list)
    [void](Save-T4WState)
}

function Get-T4WRecentUninstalls {
    return @(Get-T4WPref -Name 'RecentUninstalls' -Default @())
}

function Get-T4WAppxFriendlyName {
    param([string]$Name)
    if ($script:T4WAppxFriendlyNames.ContainsKey($Name)) { return $script:T4WAppxFriendlyNames[$Name] }
    $text = $Name
    foreach ($prefix in @('MicrosoftCorporation.', 'Microsoft.', 'Clipchamp.')) {
        if ($text.StartsWith($prefix)) { $text = $text.Substring($prefix.Length); break }
    }
    $text = $text.Replace('.', ' ')
    $text = [regex]::Replace($text, '(?<=[a-z0-9])(?=[A-Z])', ' ')
    return $text.Trim()
}

function Get-T4WAppxManifestName {
    param([string]$InstallLocation)
    if ([string]::IsNullOrWhiteSpace($InstallLocation)) { return $null }
    try {
        $manifestPath = Join-Path $InstallLocation 'AppxManifest.xml'
        if (-not (Test-Path -LiteralPath $manifestPath)) { return $null }
        $settings = New-Object System.Xml.XmlReaderSettings
        $settings.DtdProcessing = [System.Xml.DtdProcessing]::Prohibit
        $settings.XmlResolver = $null
        $reader = [System.Xml.XmlReader]::Create($manifestPath, $settings)
        try {
            $document = New-Object System.Xml.XmlDocument
            $document.XmlResolver = $null
            $document.Load($reader)
            $node = $document.SelectSingleNode('/*[local-name()="Package"]/*[local-name()="Properties"]/*[local-name()="DisplayName"]')
            if ($null -ne $node -and -not [string]::IsNullOrWhiteSpace($node.InnerText)) {
                $value = $node.InnerText.Trim()
                if (-not $value.StartsWith('ms-resource:')) { return $value }
            }
        } finally {
            $reader.Dispose()
        }
    } catch { }
    return $null
}

function Test-T4WAppxProtected {
    param([string]$Name, [bool]$NonRemovable)
    if ($NonRemovable) { return $true }
    foreach ($critical in $script:T4WAppxCriticalNames) {
        if ($Name -eq $critical -or $Name.StartsWith($critical + '.')) { return $true }
    }
    return $false
}

function Test-T4WAppxSuggested {
    param([string]$Name)
    foreach ($suggested in $script:T4WAppxSuggestedNames) {
        if ($Name -eq $suggested -or $Name.StartsWith($suggested + '.')) { return $true }
    }
    return $false
}

function Get-T4WStoreApps {
    param([switch]$IncludeProtected)

    $apps = @()
    try {
        $packages = @(Get-AppxPackage -ErrorAction Stop)
    } catch {
        Write-T4WLog ('WARN Appx enumeration failed: ' + $_.Exception.Message)
        return @()
    }

    $startNames = @{}
    try {
        foreach ($startApp in @(Get-StartApps -ErrorAction Stop)) {
            $appId = [string]$startApp.AppID
            $separator = $appId.IndexOf('!')
            if ($separator -gt 0) {
                $family = $appId.Substring(0, $separator)
                if (-not $startNames.ContainsKey($family) -and -not [string]::IsNullOrWhiteSpace([string]$startApp.Name)) {
                    $startNames[$family] = [string]$startApp.Name
                }
            }
        }
    } catch { }

    foreach ($package in $packages) {
        if ([bool]$package.IsFramework) { continue }
        $nonRemovable = $false
        if ($package.PSObject.Properties.Name -contains 'NonRemovable') { $nonRemovable = [bool]$package.NonRemovable }
        $protected = Test-T4WAppxProtected -Name ([string]$package.Name) -NonRemovable $nonRemovable
        if ($protected -and -not $IncludeProtected) { continue }
        $friendly = Get-T4WAppxFriendlyName -Name ([string]$package.Name)
        if ($startNames.ContainsKey([string]$package.PackageFamilyName)) {
            $friendly = [string]$startNames[[string]$package.PackageFamilyName]
        } else {
            $manifestName = Get-T4WAppxManifestName -InstallLocation ([string]$package.InstallLocation)
            if (-not [string]::IsNullOrWhiteSpace($manifestName)) {
                $friendly = $manifestName
            }
        }
        $apps += [pscustomobject]@{
            Name             = [string]$package.Name
            FriendlyName     = $friendly
            PackageFullName  = [string]$package.PackageFullName
            PackageFamilyName = [string]$package.PackageFamilyName
            Publisher        = [string]$package.Publisher
            Version          = [string]$package.Version
            InstallLocation  = [string]$package.InstallLocation
            SignatureKind    = [string]$package.SignatureKind
            NonRemovable     = $nonRemovable
            Protected        = $protected
            Suggested        = (Test-T4WAppxSuggested -Name ([string]$package.Name))
        }
    }

    return @($apps | Sort-Object FriendlyName, Name)
}

function Remove-T4WStoreApps {
    param(
        [object[]]$Apps,
        [switch]$RemoveProvisioned
    )

    if ([bool]$RemoveProvisioned -and -not $script:T4WIsAdmin) {
        throw 'Removing provisioned copies for new accounts requires administrator rights.'
    }
    if (@($Apps).Count -eq 0) { throw 'No Windows apps were selected.' }

    $provisioned = @()
    if ($RemoveProvisioned) {
        try { $provisioned = @(Get-AppxProvisionedPackage -Online -ErrorAction Stop) }
        catch { Write-T4WLog ('WARN provisioned package list failed: ' + $_.Exception.Message) }
    }

    $removed = @()
    $failed = @()
    $provisionedRemoved = 0
    $provisionedFailed = @()

    foreach ($app in @($Apps)) {
        if ([bool]$app.Protected -or [bool]$app.NonRemovable) {
            $failed += [pscustomobject]@{ Name = $app.FriendlyName; Error = 'This package is protected.' }
            continue
        }
        try {
            Remove-AppxPackage -Package ([string]$app.PackageFullName) -ErrorAction Stop
            $removed += [pscustomobject]@{ Name = $app.FriendlyName; PackageName = $app.Name; PackageFamilyName = $app.PackageFamilyName }
        } catch {
            $failed += [pscustomobject]@{ Name = $app.FriendlyName; Error = $_.Exception.Message }
            continue
        }
        if ($RemoveProvisioned) {
            $match = @($provisioned | Where-Object { (([string]$_.PackageName).Split('_')[0]) -eq [string]$app.Name }) | Select-Object -First 1
            if ($null -ne $match) {
                try {
                    Remove-AppxProvisionedPackage -Online -PackageName ([string]$match.PackageName) -ErrorAction Stop | Out-Null
                    $provisionedRemoved++
                } catch {
                    $provisionedFailed += [pscustomobject]@{ Name = $app.FriendlyName; Error = $_.Exception.Message }
                }
            }
        }
    }

    Write-T4WLog ('Removed ' + $removed.Count + ' Windows app(s); ' + $failed.Count + ' failed; provisioned=' + $provisionedRemoved + '.')
    return [pscustomobject]@{
        Removed            = @($removed)
        Failed             = @($failed)
        ProvisionedRemoved = $provisionedRemoved
        ProvisionedFailed  = @($provisionedFailed)
    }
}

function Get-T4WStoreAppDataCandidates {
    param([object[]]$Apps)
    $candidates = @()
    if ([string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) { return @() }
    foreach ($app in @($Apps)) {
        if ([string]::IsNullOrWhiteSpace([string]$app.PackageFamilyName)) { continue }
        $path = Join-Path $env:LOCALAPPDATA ('Packages\' + [string]$app.PackageFamilyName)
        if (-not (Test-Path -LiteralPath $path)) { continue }
        $size = Get-T4WPathSize -Path $path
        $candidates += [pscustomobject]@{
            Path       = $path
            Kind       = 'Directory'
            SizeBytes  = [long]$size.Bytes
            Reason     = ('Package data for ' + $app.FriendlyName)
            Confidence = 'High'
            AdminOnly  = $false
            Source     = 'Windows app data'
        }
    }
    return @($candidates)
}

function Get-T4WLeftoverRoots {
    $roots = @()
    if (-not [string]::IsNullOrWhiteSpace($env:ProgramFiles)) {
        $roots += [pscustomobject]@{ Path = $env:ProgramFiles; Depth = 1; Admin = $true; Label = 'Program Files' }
    }
    if (-not [string]::IsNullOrWhiteSpace(${env:ProgramFiles(x86)})) {
        $roots += [pscustomobject]@{ Path = ${env:ProgramFiles(x86)}; Depth = 1; Admin = $true; Label = 'Program Files (x86)' }
    }
    if (-not [string]::IsNullOrWhiteSpace($env:ProgramData)) {
        $roots += [pscustomobject]@{ Path = $env:ProgramData; Depth = 2; Admin = $true; Label = 'ProgramData' }
    }
    if (-not [string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) {
        $roots += [pscustomobject]@{ Path = $env:LOCALAPPDATA; Depth = 2; Admin = $false; Label = 'Local AppData' }
    }
    if (-not [string]::IsNullOrWhiteSpace($env:APPDATA)) {
        $roots += [pscustomobject]@{ Path = $env:APPDATA; Depth = 2; Admin = $false; Label = 'Roaming AppData' }
    }
    $localLow = Join-Path $env:USERPROFILE 'AppData\LocalLow'
    if (Test-Path -LiteralPath $localLow) {
        $roots += [pscustomobject]@{ Path = $localLow; Depth = 2; Admin = $false; Label = 'LocalLow AppData' }
    }
    return @($roots | Where-Object { $_.Path -and (Test-Path -LiteralPath $_.Path) })
}

function Get-T4WLeftoverRootCandidates {
    param(
        [string]$RootPath,
        [int]$MaxDepth,
        [bool]$Admin,
        [string]$Label,
        $Identity,
        [string[]]$ExcludePaths
    )

    $candidates = @()
    if ([string]::IsNullOrWhiteSpace($RootPath) -or -not (Test-Path -LiteralPath $RootPath)) { return @() }
    $stack = New-Object System.Collections.Stack
    $stack.Push([pscustomobject]@{ Path = $RootPath; Depth = 0 })
    while ($stack.Count -gt 0) {
        $current = $stack.Pop()
        if ($current.Depth -ge $MaxDepth) { continue }
        try {
            $entries = [System.IO.Directory]::EnumerateDirectories([string]$current.Path)
        } catch { continue }
        foreach ($directory in $entries) {
            try {
                $attributes = [System.IO.File]::GetAttributes($directory)
                if (($attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { continue }
            } catch { continue }

            $excluded = $false
            foreach ($exclude in @($ExcludePaths)) {
                if ([string]::IsNullOrWhiteSpace($exclude)) { continue }
                if (Test-T4WPathInsideRoot -Path $directory -Root $exclude) { $excluded = $true; break }
            }
            if ($excluded) { continue }

            $leaf = [System.IO.Path]::GetFileName($directory.TrimEnd('\'))
            $normalizedLeaf = (ConvertTo-T4WNormalizedName $leaf).ToLowerInvariant()
            if (Test-T4WPathInsideRoot -Path $directory -Root $script:T4WDataDir) { continue }

            $match = Get-T4WNameMatch -LeafName $leaf -Identity $Identity
            $protectedLeaf = ($script:T4WProtectedLeafNames -contains $normalizedLeaf)
            if ([bool]$match.Match -and -not $protectedLeaf) {
                $size = Get-T4WPathSize -Path $directory
                $lastWrite = (Get-Item -LiteralPath $directory -Force).LastWriteTime
                $candidates += [pscustomobject]@{
                    Path       = $directory
                    Kind       = 'Directory'
                    SizeBytes  = [long]$size.Bytes
                    Reason     = ('Folder name: ' + $match.Reason + '; scan: ' + $Label)
                    Confidence = [string]$match.Confidence
                    AdminOnly  = [bool]$Admin
                    Source     = $Label
                    LastWrite  = $lastWrite
                }
            }

            if ([bool]$match.Match -and [string]$match.Confidence -eq 'High') { continue }
            if ($protectedLeaf -and $normalizedLeaf -ne 'microsoft') { continue }
            if ($current.Depth + 1 -lt $MaxDepth) {
                $stack.Push([pscustomobject]@{ Path = $directory; Depth = ($current.Depth + 1) })
            }
        }
    }
    return @($candidates)
}

function Find-T4WLeftoverCandidates {
    param(
        [string]$DisplayName,
        [string]$Publisher = '',
        [string]$InstallLocation = '',
        [string]$ExtraText = '',
        [object[]]$Roots,
        [switch]$SkipStartMenu
    )

    if ([string]::IsNullOrWhiteSpace($DisplayName)) {
        throw 'A product name is required to scan for leftovers.'
    }
    $identity = Get-T4WProductIdentity -DisplayName $DisplayName -Publisher $Publisher -InstallLocation $InstallLocation -ExtraText $ExtraText
    if ($identity.Tokens.Count -eq 0 -and [string]::IsNullOrWhiteSpace($identity.FullName)) {
        return [pscustomobject]@{ Identity = $identity; Candidates = @(); Errors = @('The product name is too generic to scan safely.') }
    }

    $scanRoots = if (@($Roots).Count -gt 0) { @($Roots) } else { @(Get-T4WLeftoverRoots) }
    $exclude = @()
    if (-not [string]::IsNullOrWhiteSpace($InstallLocation)) {
        try { $exclude += [System.IO.Path]::GetFullPath($InstallLocation).TrimEnd('\') } catch { }
    }
    if (-not [string]::IsNullOrWhiteSpace($script:T4WDataDir)) { $exclude += $script:T4WDataDir }

    $all = @()
    $errors = @()
    foreach ($root in @($scanRoots)) {
        if ($null -eq $root) { continue }
        try {
            $found = Get-T4WLeftoverRootCandidates -RootPath ([string]$root.Path) -MaxDepth ([int]$root.Depth) `
                -Admin ([bool]$root.Admin) -Label ([string]$root.Label) -Identity $identity -ExcludePaths $exclude
            $all += @($found)
        } catch {
            $errors += ($root.Label + ': ' + $_.Exception.Message)
        }
    }

    if (-not $SkipStartMenu) {
        $menus = @()
        if (-not [string]::IsNullOrWhiteSpace($env:APPDATA)) {
            $menus += [pscustomobject]@{ Path = (Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs'); Admin = $false; Label = 'Start menu (current user)' }
        }
        if (-not [string]::IsNullOrWhiteSpace($env:ProgramData)) {
            $menus += [pscustomobject]@{ Path = (Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs'); Admin = $true; Label = 'Start menu (all users)' }
        }
        foreach ($menu in $menus) {
            if (-not (Test-Path -LiteralPath $menu.Path)) { continue }
            try {
                $files = @(Get-ChildItem -LiteralPath $menu.Path -Recurse -File -Force -ErrorAction Stop |
                    Where-Object { $_.Extension -in @('.lnk', '.url') })
                foreach ($file in $files) {
                    if (Test-T4WPathInsideRoot -Path $file.FullName -Root $script:T4WDataDir) { continue }
                    $match = Get-T4WNameMatch -LeafName $file.BaseName -Identity $identity
                    if ([bool]$match.Match) {
                        $all += [pscustomobject]@{
                            Path       = $file.FullName
                            Kind       = 'File'
                            SizeBytes  = [long]$file.Length
                            Reason     = ('Shortcut name: ' + $match.Reason + '; scan: ' + $menu.Label)
                            Confidence = [string]$match.Confidence
                            AdminOnly  = [bool]$menu.Admin
                            Source     = $menu.Label
                            LastWrite  = $file.LastWriteTime
                        }
                    }
                }
            } catch {
                $errors += ($menu.Label + ': ' + $_.Exception.Message)
            }
        }
    }

    $unique = @{}
    $candidates = @()
    foreach ($candidate in @($all | Sort-Object @{ Expression = 'Confidence'; Descending = $false }, @{ Expression = 'SizeBytes'; Descending = $true }, Path)) {
        $key = ([string]$candidate.Path).ToLowerInvariant()
        if ($unique.ContainsKey($key)) { continue }
        $unique[$key] = $true
        $candidates += $candidate
    }

    $confidenceOrder = @{ 'High' = 0; 'Medium' = 1; '' = 2 }
    $candidates = @($candidates | Sort-Object @{ Expression = { $confidenceOrder[[string]$_.Confidence] } }, @{ Expression = 'SizeBytes'; Descending = $true })

    Write-T4WLog ('Leftover scan for ' + $DisplayName + ' found ' + $candidates.Count + ' candidate(s).')
    return [pscustomobject]@{
        Identity  = $identity
        Candidates = @($candidates)
        Errors    = @($errors)
    }
}

function Get-T4WLeftoverSelection {
    param(
        [object[]]$Candidates,
        [string[]]$SelectedIds
    )
    $selected = @{}
    foreach ($id in @($SelectedIds)) { $selected[[string]$id] = $true }
    return @($Candidates | Where-Object { $selected.ContainsKey((Get-T4WStableId ([string]$_.Path))) })
}

function Get-T4WLeftoverCandidateId {
    param($Candidate)
    return Get-T4WStableId ([string]$Candidate.Path)
}
