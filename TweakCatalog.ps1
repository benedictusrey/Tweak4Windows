# TweakCatalog.ps1 - part of Tweak4Windows
# Declarative catalog of tweaks. Loaded after lib\Engine.ps1.
# Every entry is reversible: the engine snapshots the exact prior state
# before the first change to each tweak.

$script:T4W_ADV = 'Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
$script:T4W_EXP = 'Software\Microsoft\Windows\CurrentVersion\Explorer'
$script:T4W_CDM = 'Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
$script:T4W_PERSONALIZE = 'Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
$script:T4W_CLASSIC_MENU = 'Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32'

function New-T4WCategory {
    param(
        [string]$Id,
        [string]$Name,
        [int]$Glyph,
        [string]$Blurb
    )
    return [pscustomobject]@{
        Id    = $Id
        Name  = $Name
        Glyph = [string][char]$Glyph
        Blurb = $Blurb
    }
}

function New-T4WRegOp {
    param(
        [ValidateSet('HKCU', 'HKLM')][string]$Hive,
        [string]$Path,
        [string]$Name,
        [ValidateSet('DWord', 'QWord', 'String', 'ExpandString', 'MultiString', 'Binary')][string]$Kind,
        $On,
        $Off
    )
    return [pscustomobject]@{
        Hive   = $Hive
        Path   = $Path
        Name   = $Name
        Kind   = $Kind
        On     = $On
        HasOff = $PSBoundParameters.ContainsKey('Off')
        Off    = $Off
    }
}

function New-T4WServiceOp {
    param(
        [string]$Name,
        [string]$OnStartup,
        [string]$OffStartup,
        [bool]$StartWhenOff = $true
    )
    return [pscustomobject]@{
        Name         = $Name
        OnStartup    = $OnStartup
        OffStartup   = $OffStartup
        StartWhenOff = $StartWhenOff
    }
}

function New-T4WKeySnapshot {
    param(
        [ValidateSet('HKCU', 'HKLM')][string]$Hive,
        [string]$Path
    )
    return [pscustomobject]@{ Hive = $Hive; Path = $Path }
}

function New-T4WTweak {
    param(
        [Parameter(Mandatory)][string]$Id,
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$Description,
        [Parameter(Mandatory)][string]$Category,
        [ValidateSet('Both', 'Win11', 'Win10')][string]$Scope = 'Both',
        [int]$MinBuild = 0,
        [int]$MaxBuild = 0,
        [switch]$Admin,
        [ValidateSet('Low', 'Medium')][string]$Risk = 'Low',
        [switch]$Restart,
        $Values,
        $Services,
        $SnapshotKeys,
        $CustomState,
        $CustomApply,
        $Tags
    )

    return [pscustomobject]@{
        Id             = $Id
        Name           = $Name
        Description    = $Description
        Category       = $Category
        Scope          = $Scope
        MinBuild       = $MinBuild
        MaxBuild       = $MaxBuild
        RequiresAdmin  = [bool]$Admin
        Risk           = $Risk
        RestartExplorer = [bool]$Restart
        Values         = @($Values | Where-Object { $null -ne $_ })
        Services       = @($Services | Where-Object { $null -ne $_ })
        SnapshotKeys   = @($SnapshotKeys | Where-Object { $null -ne $_ })
        CustomState    = $CustomState
        CustomApply    = $CustomApply
        Tags           = @($Tags | Where-Object { $null -ne $_ })
    }
}

# ---------------------------------------------------------------------------
#  Classic context menu helpers (custom state)
# ---------------------------------------------------------------------------

function Get-T4WClassicMenuState {
    $info = Get-T4WRegValueInfo -Hive HKCU -Path $script:T4W_CLASSIC_MENU -Name ''
    if (-not [bool]$info.Exists) { return 'Off' }
    if ([string]$info.Kind -eq 'String' -and [string]$info.Data -eq '') { return 'On' }
    return 'Mixed'
}

function Set-T4WClassicMenuState {
    param([ValidateSet('On', 'Off')][string]$Direction)
    if ($Direction -eq 'On') {
        Set-T4WRegValue -Hive HKCU -Path $script:T4W_CLASSIC_MENU -Name '' -Kind 'String' -Data ''
    } else {
        Remove-T4WRegKeyTree -Hive HKCU -Path $script:T4W_CLASSIC_MENU -PruneEmptyParent
    }
}

# ---------------------------------------------------------------------------
#  Catalog
# ---------------------------------------------------------------------------

function Get-T4WCatalog {

    $categories = @(
        (New-T4WCategory 'taskbar' 'Taskbar' 0xE7C4 'How the taskbar looks and behaves.'),
        (New-T4WCategory 'start' 'Start & search' 0xE721 'What Windows suggests before you ask.'),
        (New-T4WCategory 'explorer' 'File Explorer' 0xE8B7 'File visibility, view behavior, and navigation.'),
        (New-T4WCategory 'appearance' 'Appearance' 0xE790 'Theme, motion, and transparency.'),
        (New-T4WCategory 'privacy' 'Privacy' 0xE72E 'Fewer suggestions and less background tracking.'),
        (New-T4WCategory 'performance' 'Performance' 0xE945 'Trim background work from the shell.'),
        (New-T4WCategory 'system' 'System' 0xE770 'Deeper switches that affect the whole PC.'),
        (New-T4WCategory 'context' 'Context menu' 0xE712 'Choose how the right-click menu appears.')
    )

    $tweaks = @(

        # -- Taskbar --------------------------------------------------------
        (New-T4WTweak -Id 'taskbar-left' -Category 'taskbar' -Scope 'Win11' -Restart `
            -Name 'Left-align the taskbar' `
            -Description 'Moves Start and app icons to the left edge, the arrangement Windows 10 used. Turn it off to center them again.' `
            -Values @((New-T4WRegOp 'HKCU' $script:T4W_ADV 'TaskbarAl' 'DWord' 1 0)) `
            -Tags @('start', 'center', 'alignment')),

        (New-T4WTweak -Id 'taskbar-widgets' -Category 'taskbar' -Scope 'Win11' -Restart `
            -Name 'Hide the Widgets button' `
            -Description 'Removes the Widgets button from the taskbar. The Widgets board can still be opened elsewhere.' `
            -Values @((New-T4WRegOp 'HKCU' $script:T4W_ADV 'TaskbarDa' 'DWord' 0 1)) `
            -Tags @('widgets', 'weather', 'news')),

        (New-T4WTweak -Id 'taskbar-taskview' -Category 'taskbar' -Restart `
            -Name 'Hide the Task view button' `
            -Description 'Removes the Task view button from the taskbar. Win+Tab still opens Task view.' `
            -Values @((New-T4WRegOp 'HKCU' $script:T4W_ADV 'ShowTaskViewButton' 'DWord' 0 1)) `
            -Tags @('task view', 'virtual desktops')),

        (New-T4WTweak -Id 'taskbar-endtask' -Category 'taskbar' -Scope 'Win11' -MinBuild 22631 -Restart `
            -Name 'Add End task to taskbar menus' `
            -Description 'Shows End task when you right-click an app on the taskbar. The same option appears in Settings under Developer settings.' `
            -Values @((New-T4WRegOp 'HKCU' $script:T4W_ADV 'TaskbarEndTask' 'DWord' 1 0)) `
            -Tags @('end task', 'developer', 'force quit')),

        (New-T4WTweak -Id 'taskbar-seconds' -Category 'taskbar' -Restart `
            -Name 'Show seconds in the clock' `
            -Description 'Adds seconds to the taskbar clock. File Explorer restarts so the change is picked up immediately.' `
            -Values @((New-T4WRegOp 'HKCU' $script:T4W_ADV 'ShowSecondsInSystemClock' 'DWord' 1 0)) `
            -Tags @('clock', 'time', 'seconds')),

        (New-T4WTweak -Id 'taskbar-news' -Category 'taskbar' -Scope 'Win10' -Restart `
            -Name 'Hide News and interests' `
            -Description 'Removes the weather and news button from the Windows 10 taskbar. The feed can still be opened elsewhere.' `
            -Values @((New-T4WRegOp 'HKCU' 'Software\Microsoft\Windows\CurrentVersion\Feeds' 'ShellFeedsTaskbarViewMode' 'DWord' 2 0)) `
            -Tags @('news', 'weather', 'feeds')),

        (New-T4WTweak -Id 'taskbar-cortana' -Category 'taskbar' -Scope 'Win10' -Restart `
            -Name 'Hide the Cortana button' `
            -Description 'Removes the Cortana button from the Windows 10 taskbar. Cortana itself is not uninstalled.' `
            -Values @((New-T4WRegOp 'HKCU' $script:T4W_ADV 'ShowCortanaButton' 'DWord' 0 1)) `
            -Tags @('cortana', 'assistant')),

        (New-T4WTweak -Id 'taskbar-searchbox' -Category 'taskbar' -Scope 'Win10' -Restart `
            -Name 'Hide the taskbar search box' `
            -Description 'Removes the search box from the Windows 10 taskbar. The Start menu still searches.' `
            -Values @((New-T4WRegOp 'HKCU' 'Software\Microsoft\Windows\CurrentVersion\Search' 'SearchboxTaskbarMode' 'DWord' 0 2)) `
            -Tags @('search', 'search box')),

        # -- Start & search -------------------------------------------------
        (New-T4WTweak -Id 'start-recommendations' -Category 'start' -Scope 'Win11' `
            -Name 'Turn off Start recommendations' `
            -Description 'Stops the Recommended section from suggesting tips, shortcuts, and apps. The section itself remains.' `
            -Values @((New-T4WRegOp 'HKCU' $script:T4W_ADV 'Start_IrisRecommendations' 'DWord' 0 1)) `
            -Tags @('recommended', 'suggestions', 'tips')),

        (New-T4WTweak -Id 'start-recently-added' -Category 'start' `
            -Name 'Hide recently added apps' `
            -Description 'Keeps newly installed apps out of the Start menu recommendations.' `
            -Values @((New-T4WRegOp 'HKCU' $script:T4W_ADV 'Start_NotifyNewApps' 'DWord' 0 1)) `
            -Tags @('recent apps', 'recommendations')),

        (New-T4WTweak -Id 'start-most-used' -Category 'start' `
            -Name 'Hide most used apps' `
            -Description 'Stops Windows tracking which apps you open most and showing them in Start.' `
            -Values @((New-T4WRegOp 'HKCU' $script:T4W_ADV 'Start_TrackProgs' 'DWord' 0 1)) `
            -Tags @('most used', 'tracking')),

        (New-T4WTweak -Id 'start-recent-files' -Category 'start' `
            -Name 'Stop tracking recent files' `
            -Description 'Keeps recently opened files out of Start, jump lists, and File Explorer Home.' `
            -Values @((New-T4WRegOp 'HKCU' $script:T4W_ADV 'Start_TrackDocs' 'DWord' 0 1)) `
            -Tags @('recent files', 'jump lists', 'history')),

        (New-T4WTweak -Id 'search-highlights' -Category 'start' `
            -Name 'Turn off Search highlights' `
            -Description 'Removes the seasonal illustrations and daily trivia from the search box.' `
            -Values @((New-T4WRegOp 'HKCU' 'Software\Microsoft\Windows\CurrentVersion\SearchSettings' 'IsDynamicSearchBoxEnabled' 'DWord' 0 1)) `
            -Tags @('search', 'highlights', 'trivia')),

        (New-T4WTweak -Id 'search-web' -Category 'start' `
            -Name 'Remove web results from Start search' `
            -Description 'Adds a policy that keeps Start search local. Takes effect after signing out or restarting Windows.' `
            -Values @((New-T4WRegOp 'HKCU' 'Software\Policies\Microsoft\Windows\Explorer' 'DisableSearchBoxSuggestions' 'DWord' 1 0)) `
            -Tags @('bing', 'web', 'search', 'policy')),

        # -- File Explorer --------------------------------------------------
        (New-T4WTweak -Id 'explorer-extensions' -Category 'explorer' -Restart `
            -Name 'Show file extensions' `
            -Description 'Displays the full name of every file, including its extension.' `
            -Values @((New-T4WRegOp 'HKCU' $script:T4W_ADV 'HideFileExt' 'DWord' 0 1)) `
            -Tags @('extensions', 'file names')),

        (New-T4WTweak -Id 'explorer-hidden' -Category 'explorer' -Restart `
            -Name 'Show hidden files' `
            -Description 'Makes files and folders marked hidden visible in File Explorer.' `
            -Values @((New-T4WRegOp 'HKCU' $script:T4W_ADV 'Hidden' 'DWord' 1 2)) `
            -Tags @('hidden', 'files')),

        (New-T4WTweak -Id 'explorer-protected' -Category 'explorer' -Restart -Risk Medium `
            -Name 'Show protected operating system files' `
            -Description 'Reveals Windows system files such as desktop.ini. Requires hidden files to be shown, and makes important files easy to delete.' `
            -Values @((New-T4WRegOp 'HKCU' $script:T4W_ADV 'ShowSuperHidden' 'DWord' 1 0)) `
            -Tags @('system files', 'super hidden', 'advanced')),

        (New-T4WTweak -Id 'explorer-compact' -Category 'explorer' -Restart `
            -Name 'Use compact spacing' `
            -Description 'Tightens the spacing of items in File Explorer so more fits on screen.' `
            -Values @((New-T4WRegOp 'HKCU' $script:T4W_ADV 'UseCompactMode' 'DWord' 1 0)) `
            -Tags @('compact', 'density', 'spacing')),

        (New-T4WTweak -Id 'explorer-separate' -Category 'explorer' `
            -Name 'Open folder windows in separate processes' `
            -Description 'Gives each Explorer window its own process so one crash does not close them all. Uses a little more memory.' `
            -Values @((New-T4WRegOp 'HKCU' $script:T4W_ADV 'SeparateProcess' 'DWord' 1 0)) `
            -Tags @('separate process', 'stability')),

        (New-T4WTweak -Id 'explorer-thispc' -Category 'explorer' `
            -Name 'Open File Explorer to This PC' `
            -Description 'Starts at This PC instead of Home or Quick Access.' `
            -Values @((New-T4WRegOp 'HKCU' $script:T4W_ADV 'LaunchTo' 'DWord' 1 2)) `
            -Tags @('this pc', 'quick access', 'home')),

        (New-T4WTweak -Id 'explorer-sync-notifications' -Category 'explorer' `
            -Name 'Turn off sync provider notifications' `
            -Description 'Stops OneDrive and other providers from showing tips and offers inside File Explorer.' `
            -Values @((New-T4WRegOp 'HKCU' $script:T4W_ADV 'ShowSyncProviderNotifications' 'DWord' 0 1)) `
            -Tags @('onedrive', 'notifications', 'ads')),

        (New-T4WTweak -Id 'explorer-recent-home' -Category 'explorer' -Scope 'Win11' -MinBuild 22621 `
            -Name 'Hide recent and frequent items in Home' `
            -Description 'Keeps the Recent and Favorites sections empty when File Explorer opens to Home.' `
            -Values @(
                (New-T4WRegOp 'HKCU' $script:T4W_EXP 'ShowRecent' 'DWord' 0 1),
                (New-T4WRegOp 'HKCU' $script:T4W_EXP 'ShowFrequent' 'DWord' 0 1)
            ) `
            -Tags @('home', 'recent', 'frequent')),

        # -- Appearance -----------------------------------------------------
        (New-T4WTweak -Id 'appearance-dark' -Category 'appearance' `
            -Name 'Dark mode' `
            -Description 'Switches apps and Windows surfaces to the dark theme. Some apps only change after reopening.' `
            -Values @(
                (New-T4WRegOp 'HKCU' $script:T4W_PERSONALIZE 'AppsUseLightTheme' 'DWord' 0 1),
                (New-T4WRegOp 'HKCU' $script:T4W_PERSONALIZE 'SystemUsesLightTheme' 'DWord' 0 1)
            ) `
            -Tags @('dark', 'theme', 'light')),

        (New-T4WTweak -Id 'appearance-transparency' -Category 'appearance' `
            -Name 'Transparency effects' `
            -Description 'Uses frosted transparency on Start, taskbar, and surfaces. Turn off for solid colors and slightly less GPU work.' `
            -Values @((New-T4WRegOp 'HKCU' $script:T4W_PERSONALIZE 'EnableTransparency' 'DWord' 1 0)) `
            -Tags @('transparency', 'acrylic', 'frosted')),

        (New-T4WTweak -Id 'appearance-animations' -Category 'appearance' `
            -Name 'Window animations' `
            -Description 'Animates minimizing, maximizing, and window transitions. Turn off for an immediate, snappier feel. Sign out to apply everywhere.' `
            -Values @((New-T4WRegOp 'HKCU' 'Control Panel\Desktop\WindowMetrics' 'MinAnimate' 'String' '1' '0')) `
            -Tags @('animations', 'motion', 'performance')),

        (New-T4WTweak -Id 'appearance-accent' -Category 'appearance' `
            -Name 'Accent color on title bars' `
            -Description 'Shows your Windows accent color on window title bars and borders. Choose the color in Settings > Personalization > Colors.' `
            -Values @((New-T4WRegOp 'HKCU' $script:T4W_PERSONALIZE 'ColorPrevalence' 'DWord' 1 0)) `
            -Tags @('accent', 'title bar', 'color')),

        # -- Privacy --------------------------------------------------------
        (New-T4WTweak -Id 'privacy-ads' -Category 'privacy' `
            -Name 'Turn off the advertising ID' `
            -Description 'Stops apps from using a per-user ID to personalize ads. Does not block ads themselves.' `
            -Values @((New-T4WRegOp 'HKCU' 'Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo' 'Enabled' 'DWord' 0 1)) `
            -Tags @('ads', 'advertising', 'tracking')),

        (New-T4WTweak -Id 'privacy-suggestions' -Category 'privacy' -Risk Medium `
            -Name 'Turn off suggestions and ads' `
            -Description 'Switches off Windows suggestion surfaces across Start, Settings, notifications, the lock screen, and automatic app installs. Some items may still appear from other policies.' `
            -Values @(
                (New-T4WRegOp 'HKCU' $script:T4W_CDM 'ContentDeliveryAllowed' 'DWord' 0 1),
                (New-T4WRegOp 'HKCU' $script:T4W_CDM 'SilentInstalledAppsEnabled' 'DWord' 0 1),
                (New-T4WRegOp 'HKCU' $script:T4W_CDM 'PreInstalledAppsEnabled' 'DWord' 0 1),
                (New-T4WRegOp 'HKCU' $script:T4W_CDM 'OemPreInstalledAppsEnabled' 'DWord' 0 1),
                (New-T4WRegOp 'HKCU' $script:T4W_CDM 'RotatingLockScreenOverlayEnabled' 'DWord' 0 1),
                (New-T4WRegOp 'HKCU' $script:T4W_CDM 'SubscribedContent-338387Enabled' 'DWord' 0 1),
                (New-T4WRegOp 'HKCU' $script:T4W_CDM 'SubscribedContent-338388Enabled' 'DWord' 0 1),
                (New-T4WRegOp 'HKCU' $script:T4W_CDM 'SubscribedContent-338389Enabled' 'DWord' 0 1),
                (New-T4WRegOp 'HKCU' $script:T4W_CDM 'SubscribedContent-338393Enabled' 'DWord' 0 1),
                (New-T4WRegOp 'HKCU' $script:T4W_CDM 'SubscribedContent-353694Enabled' 'DWord' 0 1),
                (New-T4WRegOp 'HKCU' $script:T4W_CDM 'SubscribedContent-353696Enabled' 'DWord' 0 1),
                (New-T4WRegOp 'HKCU' $script:T4W_CDM 'SubscribedContent-310093Enabled' 'DWord' 0 1)
            ) `
            -Tags @('suggestions', 'ads', 'lock screen', 'settings')),

        (New-T4WTweak -Id 'privacy-tailored' -Category 'privacy' `
            -Name 'Turn off tailored experiences' `
            -Description 'Stops Windows from using diagnostic data to personalize tips, ads, and recommendations.' `
            -Values @((New-T4WRegOp 'HKCU' 'Software\Microsoft\Windows\CurrentVersion\Privacy' 'TailoredExperiencesWithDiagnosticDataEnabled' 'DWord' 0 1)) `
            -Tags @('tailored', 'diagnostic', 'personalization')),

        (New-T4WTweak -Id 'privacy-feedback' -Category 'privacy' `
            -Name 'Stop feedback requests' `
            -Description 'Stops Windows asking for feedback about features you use.' `
            -Values @((New-T4WRegOp 'HKCU' 'Software\Microsoft\Siuf\Rules' 'NumberOfSIUFInPeriod' 'DWord' 0 1)) `
            -Tags @('feedback', 'siuf', 'prompts')),

        (New-T4WTweak -Id 'privacy-typing' -Category 'privacy' `
            -Name 'Turn off typing personalization' `
            -Description 'Stops Windows building a personal dictionary and suggestion model from your typing and handwriting. Sign out to apply everywhere.' `
            -Values @(
                (New-T4WRegOp 'HKCU' 'Software\Microsoft\InputPersonalization' 'RestrictImplicitTextCollection' 'DWord' 1 0),
                (New-T4WRegOp 'HKCU' 'Software\Microsoft\InputPersonalization' 'RestrictImplicitInkCollection' 'DWord' 1 0)
            ) `
            -Tags @('typing', 'handwriting', 'dictionary')),

        (New-T4WTweak -Id 'privacy-activity' -Category 'privacy' -Admin `
            -Name 'Turn off activity history' `
            -Description 'Stops Windows collecting, storing, and uploading your app and file activity. Requires administrator rights.' `
            -Values @(
                (New-T4WRegOp 'HKLM' 'SOFTWARE\Policies\Microsoft\Windows\System' 'EnableActivityFeed' 'DWord' 0 1),
                (New-T4WRegOp 'HKLM' 'SOFTWARE\Policies\Microsoft\Windows\System' 'PublishUserActivities' 'DWord' 0 1),
                (New-T4WRegOp 'HKLM' 'SOFTWARE\Policies\Microsoft\Windows\System' 'UploadUserActivities' 'DWord' 0 1)
            ) `
            -Tags @('activity', 'timeline', 'history')),

        (New-T4WTweak -Id 'privacy-telemetry' -Category 'privacy' -Admin -Risk Medium `
            -Name 'Minimize diagnostic data' `
            -Description 'Sets the diagnostic data policy to its lowest level. Windows Home still sends required data. Requires administrator rights.' `
            -Values @((New-T4WRegOp 'HKLM' 'SOFTWARE\Policies\Microsoft\Windows\DataCollection' 'AllowTelemetry' 'DWord' 0 1)) `
            -Tags @('telemetry', 'diagnostics', 'privacy')),

        (New-T4WTweak -Id 'privacy-diagtrack' -Category 'privacy' -Admin -Risk Medium `
            -Name 'Disable the telemetry service' `
            -Description 'Stops and disables the Connected User Experiences and Telemetry service. Some diagnostic and feedback features stop working. Requires administrator rights.' `
            -Services @((New-T4WServiceOp 'DiagTrack' 'Disabled' 'Automatic' $true)) `
            -Tags @('diagtrack', 'telemetry', 'service')),

        # -- Performance ----------------------------------------------------
        (New-T4WTweak -Id 'perf-background' -Category 'performance' `
            -Name 'Turn off background apps' `
            -Description 'Stops Store apps from running in the background. Notifications from some apps may be late or missing.' `
            -Values @((New-T4WRegOp 'HKCU' 'Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications' 'GlobalUserDisabled' 'DWord' 1 0)) `
            -Tags @('background', 'apps', 'battery')),

        (New-T4WTweak -Id 'perf-startup-delay' -Category 'performance' `
            -Name 'Skip the startup app delay' `
            -Description 'Removes the short delay Windows adds before starting sign-in apps. Applies from the next sign-in.' `
            -Values @((New-T4WRegOp 'HKCU' 'Software\Microsoft\Windows\CurrentVersion\Explorer\Serialize' 'StartupDelayInMSec' 'DWord' 0)) `
            -Tags @('startup', 'boot', 'delay')),

        (New-T4WTweak -Id 'perf-gamedvr' -Category 'performance' `
            -Name 'Turn off background recording' `
            -Description 'Stops Game DVR from recording gameplay in the background. Game Bar and manual captures still work.' `
            -Values @(
                (New-T4WRegOp 'HKCU' 'System\GameConfigStore' 'GameDVR_Enabled' 'DWord' 0 1),
                (New-T4WRegOp 'HKCU' 'Software\Microsoft\Windows\CurrentVersion\GameDVR' 'AppCaptureEnabled' 'DWord' 0 1)
            ) `
            -Tags @('game bar', 'gamedvr', 'capture', 'gaming')),

        # -- System ---------------------------------------------------------
        (New-T4WTweak -Id 'system-longpaths' -Category 'system' -Admin -Risk Medium `
            -Name 'Enable long file paths' `
            -Description 'Lets apps opt into file paths longer than 260 characters. Apps must also support it. Sign out and back in. Requires administrator rights.' `
            -Values @((New-T4WRegOp 'HKLM' 'SYSTEM\CurrentControlSet\Control\FileSystem' 'LongPathsEnabled' 'DWord' 1 0)) `
            -Tags @('long paths', '260', 'filesystem')),

        (New-T4WTweak -Id 'system-mouse' -Category 'system' `
            -Name 'Turn off mouse acceleration' `
            -Description 'Makes pointer movement track your hand one-to-one. Sign out for the change to apply to every app.' `
            -Values @(
                (New-T4WRegOp 'HKCU' 'Control Panel\Mouse' 'MouseSpeed' 'String' '0' '1'),
                (New-T4WRegOp 'HKCU' 'Control Panel\Mouse' 'MouseThreshold1' 'String' '0' '6'),
                (New-T4WRegOp 'HKCU' 'Control Panel\Mouse' 'MouseThreshold2' 'String' '0' '10')
            ) `
            -Tags @('mouse', 'acceleration', 'gaming', 'pointer')),

        (New-T4WTweak -Id 'system-clipboard' -Category 'system' `
            -Name 'Enable clipboard history' `
            -Description 'Turns on Win+V history for copied text and images. History is stored locally.' `
            -Values @((New-T4WRegOp 'HKCU' 'Software\Microsoft\Clipboard' 'EnableClipboardHistory' 'DWord' 1 0)) `
            -Tags @('clipboard', 'history', 'win+v')),

        # -- Context menu ---------------------------------------------------
        (New-T4WTweak -Id 'context-classic' -Category 'context' -Scope 'Win11' -Restart `
            -Name 'Use the classic context menu' `
            -Description 'Windows 11 hides the full Win32 menu behind Show more options (Shift+F10). Turning this on shows that menu directly; turning it off restores the modern menu.' `
            -SnapshotKeys @((New-T4WKeySnapshot 'HKCU' $script:T4W_CLASSIC_MENU)) `
            -CustomState { Get-T4WClassicMenuState } `
            -CustomApply { param($Direction) Set-T4WClassicMenuState -Direction $Direction } `
            -Tags @('right click', 'legacy', 'show more options', 'classic'))
    )

    return [pscustomobject]@{
        Categories = @($categories)
        Tweaks     = @($tweaks)
    }
}
