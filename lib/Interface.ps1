# Interface.ps1 - part of Tweak4Windows
# WPF interface, event wiring, and design-time rendering.
# Dot-sourced by Tweak4Windows.ps1 after Engine.ps1 and TweakCatalog.ps1.

$script:T4WWindow = $null
$script:T4WTheme = 'dark'
$script:T4WView = 'all'
$script:T4WSearch = ''
$script:T4WSearchResultCount = 0
$script:T4WSuppressToggle = $false
$script:T4WSuppressNav = $false
$script:T4WSuppressSearch = $false
$script:T4WIsRender = $false
$script:T4WNoAnimations = $false
$script:T4WBrandImage = $null
$script:T4WTrayIcon = $null
$script:T4WTrayMenu = $null
$script:T4WTrayIconResource = $null
$script:T4WDialogWindow = $null
$script:T4WDialogAccepted = $false
$script:T4WRowMap = @{}
$script:T4WTweakById = @{}
$script:T4WCategoryById = @{}
$script:T4WGroupMap = @{}
$script:T4WNavButtons = @{}
$script:T4WNavCounts = @{}
$script:T4WToolTips = @()
$script:T4WToolsRefs = @{}
$script:T4WInitialView = 'overview'
$script:T4WOverviewTimer = $null
$script:T4WPageTabs = @{}

$script:T4WThemeKeys = @(
    'CanvasBrush', 'SidebarBrush', 'SurfaceBrush', 'RaisedBrush', 'HoverBrush',
    'LineBrush', 'LineStrongBrush', 'TextBrush', 'MutedBrush', 'DimBrush',
    'AccentBrush', 'AccentDeepBrush', 'AccentInkBrush', 'GoodBrush', 'DangerBrush', 'DangerDeepBrush',
    'NavActiveBrush', 'SwitchTrackBrush', 'SwitchBorderBrush', 'SwitchThumbBrush',
    'SwitchThumbOnBrush', 'ScrollThumbBrush', 'SearchBrush'
)
$script:T4WFontKeys = @('DisplayFont', 'BodyFont', 'DataFont', 'GlyphFont')

$script:T4WThemePalettes = @{
    dark = @{
        CanvasBrush        = '#0F1114'
        SidebarBrush       = '#12161A'
        SurfaceBrush       = '#15191D'
        RaisedBrush        = '#1A1F24'
        HoverBrush         = '#171C21'
        LineBrush          = '#262C33'
        LineStrongBrush    = '#38404A'
        TextBrush          = '#EAE4D9'
        MutedBrush         = '#A3A9B1'
        DimBrush           = '#7A818A'
        AccentBrush        = '#D9A145'
        AccentDeepBrush    = '#B48230'
        AccentInkBrush     = '#17130C'
        GoodBrush          = '#79B58F'
        DangerBrush        = '#C9705F'
        DangerDeepBrush    = '#A94F41'
        NavActiveBrush     = '#1B2026'
        SwitchTrackBrush   = '#2B3138'
        SwitchBorderBrush  = '#3C444D'
        SwitchThumbBrush   = '#A8AEB5'
        SwitchThumbOnBrush = '#17130C'
        ScrollThumbBrush   = '#3A414A'
        SearchBrush        = '#14181C'
    }
    light = @{
        CanvasBrush        = '#F4F5F5'
        SidebarBrush       = '#ECEEEF'
        SurfaceBrush       = '#FFFFFF'
        RaisedBrush        = '#E9EBEC'
        HoverBrush         = '#EDEFEF'
        LineBrush          = '#DADDDD'
        LineStrongBrush    = '#C3C7C9'
        TextBrush          = '#1A1C1E'
        MutedBrush         = '#5A6067'
        DimBrush           = '#6F757B'
        AccentBrush        = '#A96618'
        AccentDeepBrush    = '#8B5310'
        AccentInkBrush     = '#FFFFFF'
        GoodBrush          = '#2F7D52'
        DangerBrush        = '#A84434'
        DangerDeepBrush    = '#8C3629'
        NavActiveBrush     = '#E5E8E9'
        SwitchTrackBrush   = '#D2D6D8'
        SwitchBorderBrush  = '#B8BDC0'
        SwitchThumbBrush   = '#747A80'
        SwitchThumbOnBrush = '#FFFFFF'
        ScrollThumbBrush   = '#C2C7C9'
        SearchBrush        = '#E9EBEC'
    }
}

# ---------------------------------------------------------------------------
#  Theme
# ---------------------------------------------------------------------------

function Get-T4WSystemTheme {
    try {
        $info = Get-T4WRegValueInfo -Hive HKCU -Path 'Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -Name 'AppsUseLightTheme'
        if ([bool]$info.Exists) {
            if ([int]$info.Data -eq 0) { return 'dark' }
            return 'light'
        }
    } catch { }
    return 'dark'
}

function ConvertTo-T4WColorRef {
    param([string]$Hex)
    $color = [System.Windows.Media.Color][System.Windows.Media.ColorConverter]::ConvertFromString($Hex)
    return [int]($color.R -bor ($color.G -shl 8) -bor ($color.B -shl 16))
}

function Set-T4WWindowChromeTheme {
    param($TargetWindow, [string]$Theme)
    try {
        if ($null -eq $TargetWindow) { return }
        $helper = New-Object System.Windows.Interop.WindowInteropHelper($TargetWindow)
        $hwnd = $helper.Handle
        if ($hwnd -eq [IntPtr]::Zero) { return }

        $palette = $script:T4WThemePalettes[$Theme]
        $useDark = if ($Theme -eq 'dark') { 1 } else { 0 }
        [void][T4WNative]::DwmSetWindowAttribute($hwnd, 20, [ref]$useDark, 4)

        if ($script:T4WBuild -ge 22000) {
            $caption = ConvertTo-T4WColorRef $palette['CanvasBrush']
            $text = ConvertTo-T4WColorRef $palette['TextBrush']
            $border = ConvertTo-T4WColorRef $palette['LineBrush']
            [void][T4WNative]::DwmSetWindowAttribute($hwnd, 35, [ref]$caption, 4)
            [void][T4WNative]::DwmSetWindowAttribute($hwnd, 36, [ref]$text, 4)
            [void][T4WNative]::DwmSetWindowAttribute($hwnd, 34, [ref]$border, 4)
        }
    } catch { }
}

function Apply-T4WTheme {
    param([ValidateSet('dark', 'light')][string]$Theme, [switch]$NoSave)

    $script:T4WTheme = $Theme
    $palette = $script:T4WThemePalettes[$Theme]
    foreach ($key in $palette.Keys) {
        $color = [System.Windows.Media.Color][System.Windows.Media.ColorConverter]::ConvertFromString($palette[$key])
        $brush = [System.Windows.Media.SolidColorBrush]::new($color)
        $brush.Freeze()
        $script:T4WWindow.Resources[$key] = [System.Windows.Media.Brush]$brush
    }

    $themeButton = $script:T4WWindow.FindName('ThemeButton')
    if ($null -ne $themeButton) {
        if ($Theme -eq 'dark') {
            $themeButton.Content = [string][char]0xE706
            Set-T4WElementTooltip -Element $themeButton -Text 'Switch to light theme'
        } else {
            $themeButton.Content = [string][char]0xE708
            Set-T4WElementTooltip -Element $themeButton -Text 'Switch to dark theme'
        }
        [System.Windows.Automation.AutomationProperties]::SetName($themeButton, 'Toggle color theme')
    }

    foreach ($tip in @($script:T4WToolTips)) {
        if ($null -eq $tip) { continue }
        foreach ($key in @('SurfaceBrush', 'TextBrush', 'LineStrongBrush', 'MutedBrush')) {
            if ($script:T4WWindow.Resources.Contains($key)) {
                $tip.Resources[$key] = [System.Windows.Media.Brush]$script:T4WWindow.Resources[$key]
            }
        }
    }

    Set-T4WWindowChromeTheme -TargetWindow $script:T4WWindow -Theme $Theme
    if ($script:T4WView -eq 'overview' -and (Get-Command Update-T4WOverviewTheme -ErrorAction SilentlyContinue)) {
        Update-T4WOverviewTheme
    }

    if (-not $NoSave) {
        Set-T4WPref -Name 'Theme' -Value $Theme
        [void](Save-T4WState)
    }
}

function Toggle-T4WTheme {
    $next = if ($script:T4WTheme -eq 'dark') { 'light' } else { 'dark' }
    Apply-T4WTheme -Theme $next
    Set-T4WStatusMessage ('Switched to the ' + $next + ' theme.')
}

# ---------------------------------------------------------------------------
#  Tooltips and dialogs
# ---------------------------------------------------------------------------

function New-T4WTooltip {
    param([string]$Text)
    $block = New-Object System.Windows.Controls.TextBlock
    $block.Text = $Text
    $block.TextWrapping = [System.Windows.TextWrapping]::Wrap
    $block.MaxWidth = 410

    $tip = New-Object System.Windows.Controls.ToolTip
    $tip.Content = $block
    foreach ($key in $script:T4WThemeKeys) {
        if ($script:T4WWindow.Resources.Contains($key)) {
            $tip.Resources[$key] = [System.Windows.Media.Brush]$script:T4WWindow.Resources[$key]
        }
    }
    try { $tip.Style = $script:T4WWindow.FindResource('T4WToolTip') } catch { }
    $script:T4WToolTips += $tip
    return $tip
}

function Set-T4WElementTooltip {
    param($Element, [string]$Text)
    if ($null -eq $Element) { return }
    $existing = $Element.ToolTip
    if ($existing -is [System.Windows.Controls.ToolTip]) {
        $content = $existing.Content
        if ($content -is [System.Windows.Controls.TextBlock]) {
            $content.Text = $Text
            return
        }
    }
    $Element.ToolTip = New-T4WTooltip -Text $Text
}

function Copy-T4WResourcesTo {
    param($TargetWindow)
    foreach ($key in $script:T4WThemeKeys) {
        if ($script:T4WWindow.Resources.Contains($key)) {
            $TargetWindow.Resources[$key] = [System.Windows.Media.Brush]$script:T4WWindow.Resources[$key]
        }
    }
    foreach ($key in $script:T4WFontKeys) {
        if ($script:T4WWindow.Resources.Contains($key)) {
            $TargetWindow.Resources[$key] = [System.Windows.Media.FontFamily]$script:T4WWindow.Resources[$key]
        }
    }
}

function Show-T4WDialog {
    param(
        [Parameter(Mandatory)][string]$Title,
        [Parameter(Mandatory)][string]$Message,
        [string]$Detail = '',
        [string]$PrimaryText = 'OK',
        [string]$SecondaryText = '',
        [switch]$Danger,
        [switch]$RequireAcknowledge,
        [string]$AcknowledgeText = 'I understand this action cannot be undone.'
    )

    $dialog = New-Object System.Windows.Window
    $dialog.Title = 'Tweak4Windows'
    $dialog.Width = 478
    $dialog.SizeToContent = [System.Windows.SizeToContent]::Height
    $dialog.ResizeMode = [System.Windows.ResizeMode]::NoResize
    $dialog.WindowStartupLocation = [System.Windows.WindowStartupLocation]::CenterOwner
    $dialog.ShowInTaskbar = $false
    $dialog.Owner = $script:T4WWindow
    $dialog.Background = $script:T4WWindow.FindResource('SurfaceBrush')
    $dialog.Foreground = $script:T4WWindow.FindResource('TextBrush')
    $dialog.FontFamily = $script:T4WWindow.FindResource('BodyFont')
    $dialog.UseLayoutRounding = $true
    $dialog.SnapsToDevicePixels = $true
    Copy-T4WResourcesTo -TargetWindow $dialog

    $script:T4WDialogWindow = $dialog
    $script:T4WDialogAccepted = $false
    $script:T4WDialogPrimaryButton = $null
    $script:T4WDialogAckToggle = $null

    $dialog.Add_SourceInitialized({
        try { Set-T4WWindowChromeTheme -TargetWindow $script:T4WDialogWindow -Theme $script:T4WTheme } catch { }
    })

    if (Test-T4WAnimationsEnabled) {
        $dialog.Opacity = 0
        $dialog.Add_Loaded({
            $target = $script:T4WDialogWindow
            if ($null -eq $target) { return }
            $fade = New-Object System.Windows.Media.Animation.DoubleAnimation
            $fade.From = 0.0
            $fade.To = 1.0
            $fade.Duration = New-Object System.Windows.Duration([TimeSpan]::FromMilliseconds(150))
            $ease = New-Object System.Windows.Media.Animation.CubicEase
            $ease.EasingMode = [System.Windows.Media.Animation.EasingMode]::EaseOut
            $fade.EasingFunction = $ease
            $target.BeginAnimation([System.Windows.Window]::OpacityProperty, $fade)
        })
    }

    $outer = New-Object System.Windows.Controls.StackPanel
    $outer.SetResourceReference([System.Windows.Controls.Panel]::BackgroundProperty, 'SurfaceBrush')
    $accentLine = New-Object System.Windows.Controls.Border
    $accentLine.Height = 2
    if ($Danger) {
        $accentLine.Background = $script:T4WWindow.FindResource('DangerBrush')
    } else {
        $accentLine.Background = $script:T4WWindow.FindResource('AccentBrush')
    }
    $outer.Children.Add($accentLine) | Out-Null

    $stack = New-Object System.Windows.Controls.StackPanel
    $stack.Margin = New-Object System.Windows.Thickness(24, 20, 24, 20)

    $titleRow = New-Object System.Windows.Controls.Grid
    $titleColIcon = New-Object System.Windows.Controls.ColumnDefinition
    $titleColIcon.Width = [System.Windows.GridLength]::Auto
    $titleColText = New-Object System.Windows.Controls.ColumnDefinition
    $titleColText.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
    $titleRow.ColumnDefinitions.Add($titleColIcon)
    $titleRow.ColumnDefinitions.Add($titleColText)

    if ($Danger) {
        $warningIcon = New-Object System.Windows.Controls.TextBlock
        $warningIcon.Text = [string][char]0xE7BA
        $warningIcon.FontFamily = $script:T4WWindow.FindResource('GlyphFont')
        $warningIcon.FontSize = 17
        $warningIcon.Foreground = $script:T4WWindow.FindResource('DangerBrush')
        $warningIcon.VerticalAlignment = [System.Windows.VerticalAlignment]::Top
        $warningIcon.Margin = New-Object System.Windows.Thickness(0, 2, 10, 0)
        $titleRow.Children.Add($warningIcon) | Out-Null
    }

    $titleBlock = New-Object System.Windows.Controls.TextBlock
    $titleBlock.Text = $Title
    $titleBlock.FontFamily = $script:T4WWindow.FindResource('DisplayFont')
    $titleBlock.FontSize = 19
    $titleBlock.FontWeight = [System.Windows.FontWeights]::SemiBold
    $titleBlock.TextWrapping = [System.Windows.TextWrapping]::Wrap
    $titleBlock.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, 'TextBrush')
    [System.Windows.Controls.Grid]::SetColumn($titleBlock, 1)
    $titleRow.Children.Add($titleBlock) | Out-Null
    $stack.Children.Add($titleRow) | Out-Null

    $messageBlock = New-Object System.Windows.Controls.TextBlock
    $messageBlock.Text = $Message
    $messageBlock.FontSize = 12.5
    $messageBlock.LineHeight = 19
    $messageBlock.TextWrapping = [System.Windows.TextWrapping]::Wrap
    $messageBlock.Margin = New-Object System.Windows.Thickness(0, 10, 0, 0)
    $messageBlock.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, 'TextBrush')
    $stack.Children.Add($messageBlock) | Out-Null

    if (-not [string]::IsNullOrWhiteSpace($Detail)) {
        $detailBlock = New-Object System.Windows.Controls.TextBlock
        $detailBlock.Text = $Detail
        $detailBlock.FontSize = 11.5
        $detailBlock.LineHeight = 17
        $detailBlock.TextWrapping = [System.Windows.TextWrapping]::Wrap
        $detailBlock.Margin = New-Object System.Windows.Thickness(0, 10, 0, 0)
        $detailBlock.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, 'MutedBrush')
        $stack.Children.Add($detailBlock) | Out-Null
    }

    $ackToggle = $null
    if ($RequireAcknowledge) {
        $ackRow = New-Object System.Windows.Controls.Grid
        $ackRow.Margin = New-Object System.Windows.Thickness(0, 14, 0, 0)
        $ackColCheck = New-Object System.Windows.Controls.ColumnDefinition
        $ackColCheck.Width = [System.Windows.GridLength]::Auto
        $ackColText = New-Object System.Windows.Controls.ColumnDefinition
        $ackColText.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
        $ackRow.ColumnDefinitions.Add($ackColCheck)
        $ackRow.ColumnDefinitions.Add($ackColText)

        $ackToggle = New-Object System.Windows.Controls.Primitives.ToggleButton
        $ackToggle.Style = $script:T4WWindow.FindResource('SquareCheck')
        $ackToggle.VerticalAlignment = [System.Windows.VerticalAlignment]::Top
        $ackToggle.Margin = New-Object System.Windows.Thickness(0, 2, 9, 0)
        [System.Windows.Automation.AutomationProperties]::SetName($ackToggle, $AcknowledgeText)
        $ackRow.Children.Add($ackToggle) | Out-Null

        $ackText = New-Object System.Windows.Controls.TextBlock
        $ackText.Text = $AcknowledgeText
        $ackText.FontSize = 11.5
        $ackText.LineHeight = 16
        $ackText.TextWrapping = [System.Windows.TextWrapping]::Wrap
        $ackText.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, 'TextBrush')
        [System.Windows.Controls.Grid]::SetColumn($ackText, 1)
        $ackRow.Children.Add($ackText) | Out-Null
        $stack.Children.Add($ackRow) | Out-Null
    }

    $buttonRow = New-Object System.Windows.Controls.StackPanel
    $buttonRow.Orientation = [System.Windows.Controls.Orientation]::Horizontal
    $buttonRow.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Right
    $buttonRow.Margin = New-Object System.Windows.Thickness(0, 20, 0, 0)

    if (-not [string]::IsNullOrWhiteSpace($SecondaryText)) {
        $secondary = New-Object System.Windows.Controls.Button
        $secondary.Content = $SecondaryText
        $secondary.Style = $script:T4WWindow.FindResource('SecondaryButton')
        $secondary.MinWidth = 88
        $secondary.IsCancel = $true
        $secondary.Margin = New-Object System.Windows.Thickness(0, 0, 8, 0)
        $secondary.Add_Click({
            $script:T4WDialogAccepted = $false
            if ($null -ne $script:T4WDialogWindow) { $script:T4WDialogWindow.Close() }
        })
        $buttonRow.Children.Add($secondary) | Out-Null
    }

    $primary = New-Object System.Windows.Controls.Button
    $primary.Content = $PrimaryText
    $primary.Style = $script:T4WWindow.FindResource('PrimaryButton')
    $primary.MinWidth = 88
    $primary.IsDefault = $true
    if ($Danger) {
        $primary.Background = $script:T4WWindow.FindResource('DangerBrush')
        $primary.Foreground = $script:T4WWindow.FindResource('AccentInkBrush')
    }
    $primary.Add_Click({
        $script:T4WDialogAccepted = $true
        if ($null -ne $script:T4WDialogWindow) { $script:T4WDialogWindow.Close() }
    })
    if ($RequireAcknowledge) {
        $primary.IsEnabled = $false
    }
    $script:T4WDialogPrimaryButton = $primary
    if ($null -ne $ackToggle) {
        $ackToggle.Add_Checked({
            if ($null -ne $script:T4WDialogPrimaryButton) { $script:T4WDialogPrimaryButton.IsEnabled = $true }
        })
        $ackToggle.Add_Unchecked({
            if ($null -ne $script:T4WDialogPrimaryButton) { $script:T4WDialogPrimaryButton.IsEnabled = $false }
        })
        $script:T4WDialogAckToggle = $ackToggle
    }
    $buttonRow.Children.Add($primary) | Out-Null

    $stack.Children.Add($buttonRow) | Out-Null
    $outer.Children.Add($stack) | Out-Null
    $dialog.Content = $outer

    [void]$dialog.ShowDialog()
    $script:T4WDialogWindow = $null
    $script:T4WDialogPrimaryButton = $null
    $script:T4WDialogAckToggle = $null
    $result = $script:T4WDialogAccepted
    $dialog = $null
    return $result
}

function Show-T4WInfo {
    param([string]$Title, [string]$Message, [string]$Detail = '')
    [void](Show-T4WDialog -Title $Title -Message $Message -Detail $Detail -PrimaryText 'Close')
}

function Show-T4WConfirm {
    param(
        [string]$Title,
        [string]$Message,
        [string]$Detail = '',
        [string]$PrimaryText = 'Continue',
        [string]$SecondaryText = 'Cancel'
    )
    return Show-T4WDialog -Title $Title -Message $Message -Detail $Detail -PrimaryText $PrimaryText -SecondaryText $SecondaryText
}

function Show-T4WElevationPrompt {
    param([string]$Message = 'This tweak changes system-wide settings and needs administrator rights.')
    $accepted = Show-T4WDialog -Title 'Administrator rights required' -Message $Message `
        -Detail 'Tweak4Windows will restart as administrator. Per-user settings remain in your Windows account.' `
        -PrimaryText 'Restart as administrator' -SecondaryText 'Not now'
    if ($accepted) {
        Invoke-T4WElevate
    }
    return $accepted
}

function Invoke-T4WElevate {
    $launcherPath = Join-Path $script:T4WRoot 'Tweak4Windows.exe'
    $psExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    if (-not (Test-Path -LiteralPath $psExe)) {
        $psExe = (Get-Process -Id $PID).Path
    }
    $scriptPath = Join-Path $script:T4WRoot 'Tweak4Windows.ps1'
    $argumentLine = '-NoLogo -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "' + $scriptPath + '"'

    $released = $false
    try {
        if ($script:T4WMutexHeld) {
            try {
                $script:T4WMutex.ReleaseMutex()
                $script:T4WMutexHeld = $false
                $released = $true
            } catch { }
        }
        if (Test-Path -LiteralPath $launcherPath) {
            Start-Process -FilePath $launcherPath -Verb RunAs -ErrorAction Stop | Out-Null
        } else {
            Start-Process -FilePath $psExe -Verb RunAs -ArgumentList $argumentLine -WindowStyle Hidden -ErrorAction Stop | Out-Null
        }
        $script:T4WWindow.Close()
    } catch {
        if ($released) {
            try {
                if ($script:T4WMutex.WaitOne(0, $false)) { $script:T4WMutexHeld = $true }
            } catch { }
        }
        Show-T4WInfo -Title 'Elevation was canceled' -Message 'Windows did not start Tweak4Windows as administrator.' -Detail 'Per-user tweaks remain available in this window.'
    }
}

# ---------------------------------------------------------------------------
#  Small UI constructors
# ---------------------------------------------------------------------------

function New-T4WBadge {
    param([string]$Text, [ValidateSet('muted', 'accent', 'danger')][string]$Tone = 'muted')
    $border = New-Object System.Windows.Controls.Border
    $border.Style = $script:T4WWindow.FindResource('BadgeBorder')
    $block = New-Object System.Windows.Controls.TextBlock
    $block.Style = $script:T4WWindow.FindResource('BadgeText')
    $block.Text = $Text
    switch ($Tone) {
        'accent' { $block.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, 'AccentBrush') }
        'danger' { $block.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, 'DangerBrush') }
        default { $block.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, 'MutedBrush') }
    }
    $border.Child = $block
    return $border
}

function Get-T4WShortReason {
    param([string]$Reason)
    if ([string]::IsNullOrWhiteSpace($Reason)) { return 'Unavailable' }
    if ($Reason -eq 'Windows 11 only') { return 'Win 11 only' }
    if ($Reason -eq 'Windows 10 only') { return 'Win 10 only' }
    if ($Reason -like 'Requires build * or newer') {
        $value = $Reason -replace '^Requires build ', '' -replace ' or newer$', ''
        return ('Build ' + $value + '+')
    }
    if ($Reason -like 'Works up to build *') {
        $value = $Reason -replace '^Works up to build ', ''
        return ('Build <= ' + $value)
    }
    if ($Reason -like 'Service not found:*') { return 'Service missing' }
    if ($Reason -like 'Requires Windows 10 2004*') { return 'Windows 10 2004+' }
    return 'Unavailable'
}

function Get-T4WRowSearchText {
    param($Tweak)
    $category = $script:T4WCategoryById[$Tweak.Category]
    $categoryName = if ($null -ne $category) { $category.Name } else { $Tweak.Category }
    $parts = @($Tweak.Name, $Tweak.Description, $categoryName, ($Tweak.Tags -join ' '), $Tweak.Id, $Tweak.Scope)
    return ($parts -join ' ').ToLowerInvariant()
}

function Test-T4WSearchMatch {
    param([string]$Haystack, [string]$Query)
    $terms = @($Query -split '\s+' | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    foreach ($term in $terms) {
        if ($Haystack.IndexOf($term, [System.StringComparison]::OrdinalIgnoreCase) -lt 0) { return $false }
    }
    return $true
}

function Get-T4WTooltipDetail {
    param($Tweak)
    $technical = Get-T4WTweakTechnicalDetail -Tweak $Tweak
    if ([string]::IsNullOrWhiteSpace($technical)) { return $Tweak.Description }
    $lines = @($technical -split "`r?`n" | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    if ($lines.Count -gt 4) {
        $lines = @($lines[0..3]) + @('...')
    }
    return ($Tweak.Description + [Environment]::NewLine + [Environment]::NewLine + ($lines -join [Environment]::NewLine))
}

function Set-T4WStatusMessage {
    param([string]$Text)
    if ($null -eq $script:T4WWindow) { return }
    $block = $script:T4WWindow.FindName('StatusMessage')
    if ($null -ne $block) { $block.Text = $Text }
}

function Set-T4WPageStat {
    param([string]$Text)
    if ($null -eq $script:T4WWindow) { return }
    $stat = $script:T4WWindow.FindName('ContentStat')
    if ($null -ne $stat) { $stat.Text = $Text }
}

function Test-T4WAnimationsEnabled {
    if ($script:T4WIsRender -or $script:T4WNoAnimations) { return $false }
    try { return [bool][System.Windows.SystemParameters]::ClientAreaAnimation } catch { return $true }
}

function Start-T4WPageReveal {
    param($Element, [int]$Milliseconds = 210, [double]$Offset = 6)

    if ($null -eq $Element) { return }
    if (-not (Test-T4WAnimationsEnabled)) {
        $Element.Opacity = 1.0
        return
    }

    $Element.Opacity = 0.0
    $translate = New-Object System.Windows.Media.TranslateTransform(0.0, $Offset)
    $Element.RenderTransform = $translate

    $ease = New-Object System.Windows.Media.Animation.CubicEase
    $ease.EasingMode = [System.Windows.Media.Animation.EasingMode]::EaseOut

    $fade = New-Object System.Windows.Media.Animation.DoubleAnimation
    $fade.From = 0.0
    $fade.To = 1.0
    $fade.Duration = New-Object System.Windows.Duration([TimeSpan]::FromMilliseconds($Milliseconds))
    $fade.EasingFunction = $ease

    $slide = New-Object System.Windows.Media.Animation.DoubleAnimation
    $slide.From = $Offset
    $slide.To = 0.0
    $slide.Duration = New-Object System.Windows.Duration([TimeSpan]::FromMilliseconds($Milliseconds + 30))
    $slide.EasingFunction = $ease

    $Element.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $fade)
    $translate.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $slide)
}

function Show-T4WViewReveal {
    param([string]$ViewId)
    $name = switch ($ViewId) {
        'overview' { 'OverviewPanel' }
        'specs' { 'SpecsPanel' }
        'cleanup' { 'CleanupPanel' }
        'uninstall' { 'UninstallPanel' }
        'startup' { 'StartupPanel' }
        'tools' { 'ToolsPanel' }
        'about' { 'AboutPanel' }
        default { 'GroupsPanel' }
    }
    $panel = $script:T4WWindow.FindName($name)
    Start-T4WPageReveal -Element $panel
}

function Show-T4WWindowFromTray {
    $target = $script:T4WWindow
    if ($null -eq $target) { return }
    try {
        if ($target.WindowState -eq [System.Windows.WindowState]::Minimized) {
            $target.WindowState = [System.Windows.WindowState]::Normal
        }
        [void]$target.Show()
        [void]$target.Activate()
        $target.Topmost = $true
        $target.Topmost = $false
        [void]$target.Focus()
    } catch { }
}

function Dispose-T4WTrayIcon {
    if ($null -ne $script:T4WTrayIcon) {
        try {
            $script:T4WTrayIcon.Visible = $false
            $script:T4WTrayIcon.Dispose()
        } catch { }
        $script:T4WTrayIcon = $null
    }
    if ($null -ne $script:T4WTrayMenu) {
        try { $script:T4WTrayMenu.Dispose() } catch { }
        $script:T4WTrayMenu = $null
    }
    if ($null -ne $script:T4WTrayIconResource) {
        try { $script:T4WTrayIconResource.Dispose() } catch { }
        $script:T4WTrayIconResource = $null
    }
}

function Initialize-T4WTrayIcon {
    param([string]$IconPath, $Window)

    if ($null -ne $script:T4WTrayIcon) { return $script:T4WTrayIcon }
    if ([string]::IsNullOrWhiteSpace($IconPath) -or -not (Test-Path -LiteralPath $IconPath)) { return $null }

    try {
        Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
        Add-Type -AssemblyName System.Drawing -ErrorAction Stop

        $icon = New-Object System.Drawing.Icon($IconPath, 32, 32)
        $menu = New-Object System.Windows.Forms.ContextMenuStrip
        $openItem = New-Object System.Windows.Forms.ToolStripMenuItem
        $openItem.Text = 'Open Tweak4Windows'
        $aboutItem = New-Object System.Windows.Forms.ToolStripMenuItem
        $aboutItem.Text = 'About Tweak4Windows'
        $exitItem = New-Object System.Windows.Forms.ToolStripMenuItem
        $exitItem.Text = 'Exit'

        $openItem.Add_Click({ Show-T4WWindowFromTray })
        $aboutItem.Add_Click({
            Show-T4WWindowFromTray
            if ($script:T4WNavButtons.ContainsKey('about')) {
                Set-T4WView -ViewId 'about'
            }
        })
        $exitItem.Add_Click({
            if ($null -ne $script:T4WWindow) { $script:T4WWindow.Close() }
        })

        [void]$menu.Items.Add($openItem)
        [void]$menu.Items.Add($aboutItem)
        [void]$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
        [void]$menu.Items.Add($exitItem)

        $notify = New-Object System.Windows.Forms.NotifyIcon
        $notify.Icon = $icon
        $notify.Text = 'Tweak4Windows ' + $script:T4WVersion
        $notify.ContextMenuStrip = $menu
        $notify.Add_DoubleClick({ Show-T4WWindowFromTray })
        $notify.Visible = $true

        $script:T4WTrayIcon = $notify
        $script:T4WTrayMenu = $menu
        $script:T4WTrayIconResource = $icon

        if ($null -ne $Window) {
            $Window.Add_Closed({ Dispose-T4WTrayIcon })
        }
        return $notify
    } catch {
        try { Write-T4WLog ('Tray icon unavailable: ' + $_.Exception.Message) } catch { }
        Dispose-T4WTrayIcon
        return $null
    }
}

function New-T4WNavSection {
    param([string]$Text)
    $label = New-Object System.Windows.Controls.TextBlock
    $label.Style = $script:T4WWindow.FindResource('SectionLabel')
    $label.Text = $Text
    return $label
}

function New-T4WPageSearchBox {
    param(
        [string]$Placeholder = 'Search',
        [double]$Width = 280
    )
    $border = New-Object System.Windows.Controls.Border
    $border.Width = $Width
    $border.Height = 32
    $border.CornerRadius = New-Object System.Windows.CornerRadius(2)
    $border.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, 'SearchBrush')
    $border.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, 'LineBrush')
    $border.BorderThickness = New-Object System.Windows.Thickness(1)
    $border.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    $border.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Left

    $grid = New-Object System.Windows.Controls.Grid
    $grid.Margin = New-Object System.Windows.Thickness(9, 0, 8, 0)
    $colIcon = New-Object System.Windows.Controls.ColumnDefinition
    $colIcon.Width = [System.Windows.GridLength]::Auto
    $colText = New-Object System.Windows.Controls.ColumnDefinition
    $colText.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
    $grid.ColumnDefinitions.Add($colIcon)
    $grid.ColumnDefinitions.Add($colText)

    $icon = New-Object System.Windows.Controls.TextBlock
    $icon.Text = [string][char]0xE721
    $icon.FontFamily = $script:T4WWindow.FindResource('GlyphFont')
    $icon.FontSize = 11
    $icon.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, 'DimBrush')
    $icon.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    $icon.Margin = New-Object System.Windows.Thickness(0, 0, 7, 0)
    $grid.Children.Add($icon) | Out-Null

    $box = New-Object System.Windows.Controls.TextBox
    $box.Style = $script:T4WWindow.FindResource('SearchTextBox')
    $box.FontSize = 12
    [System.Windows.Automation.AutomationProperties]::SetName($box, $Placeholder)
    [System.Windows.Controls.Grid]::SetColumn($box, 1)
    $grid.Children.Add($box) | Out-Null

    $placeholderBlock = New-Object System.Windows.Controls.TextBlock
    $placeholderBlock.Text = $Placeholder
    $placeholderBlock.FontSize = 12
    $placeholderBlock.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, 'DimBrush')
    $placeholderBlock.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    $placeholderBlock.IsHitTestVisible = $false
    $placeholderBlock.Margin = New-Object System.Windows.Thickness(2, 0, 0, 1)
    [System.Windows.Controls.Grid]::SetColumn($placeholderBlock, 1)
    $grid.Children.Add($placeholderBlock) | Out-Null

    $border.Child = $grid
    $box.Tag = @{ Placeholder = $placeholderBlock; Border = $border }
    $box.Add_TextChanged({
        param($sender, $eventArgs)
        $tag = $sender.Tag
        if ($null -ne $tag) {
            $tag.Placeholder.Visibility = if ($sender.Text.Length -eq 0) { [System.Windows.Visibility]::Visible } else { [System.Windows.Visibility]::Collapsed }
        }
    })
    $box.Add_GotKeyboardFocus({
        param($sender, $eventArgs)
        $tag = $sender.Tag
        if ($null -ne $tag) { $tag.Border.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, 'AccentBrush') }
    })
    $box.Add_LostKeyboardFocus({
        param($sender, $eventArgs)
        $tag = $sender.Tag
        if ($null -ne $tag) { $tag.Border.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, 'LineBrush') }
    })

    return [pscustomobject]@{ Container = $border; Box = $box; Placeholder = $placeholderBlock }
}

function New-T4WAdminNotice {
    param([string]$Text = 'Some actions on this page need administrator rights. Restart Tweak4Windows elevated to use them.')
    $border = New-Object System.Windows.Controls.Border
    $border.CornerRadius = New-Object System.Windows.CornerRadius(2)
    $border.BorderThickness = New-Object System.Windows.Thickness(1)
    $border.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, 'LineBrush')
    $border.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, 'SurfaceBrush')
    $border.Padding = New-Object System.Windows.Thickness(12, 9, 12, 9)
    $border.Margin = New-Object System.Windows.Thickness(0, 0, 0, 14)

    $grid = New-Object System.Windows.Controls.Grid
    $colIcon = New-Object System.Windows.Controls.ColumnDefinition
    $colIcon.Width = [System.Windows.GridLength]::Auto
    $colText = New-Object System.Windows.Controls.ColumnDefinition
    $colText.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
    $colButton = New-Object System.Windows.Controls.ColumnDefinition
    $colButton.Width = [System.Windows.GridLength]::Auto
    $grid.ColumnDefinitions.Add($colIcon)
    $grid.ColumnDefinitions.Add($colText)
    $grid.ColumnDefinitions.Add($colButton)

    $icon = New-Object System.Windows.Controls.TextBlock
    $icon.Text = [string][char]0xE72E
    $icon.FontFamily = $script:T4WWindow.FindResource('GlyphFont')
    $icon.FontSize = 11
    $icon.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, 'AccentBrush')
    $icon.VerticalAlignment = [System.Windows.VerticalAlignment]::Top
    $icon.Margin = New-Object System.Windows.Thickness(0, 2, 9, 0)
    $grid.Children.Add($icon) | Out-Null

    $label = New-Object System.Windows.Controls.TextBlock
    $label.Text = $Text
    $label.FontSize = 11.5
    $label.TextWrapping = [System.Windows.TextWrapping]::Wrap
    $label.LineHeight = 16
    $label.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, 'MutedBrush')
    $label.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    [System.Windows.Controls.Grid]::SetColumn($label, 1)
    $grid.Children.Add($label) | Out-Null

    $button = New-Object System.Windows.Controls.Button
    $button.Style = $script:T4WWindow.FindResource('TextButton')
    $button.Content = 'Restart elevated'
    $button.Margin = New-Object System.Windows.Thickness(12, 0, 0, 0)
    $button.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    $button.Add_Click({ [void](Show-T4WElevationPrompt -Message 'Restart Tweak4Windows as administrator to use the system-wide actions.') })
    [System.Windows.Controls.Grid]::SetColumn($button, 2)
    $grid.Children.Add($button) | Out-Null

    $border.Child = $grid
    return $border
}

function Set-T4WBusy {
    param([bool]$Busy)
    if ($null -ne $script:T4WWindow) {
        $script:T4WWindow.Cursor = if ($Busy) { [System.Windows.Input.Cursors]::Wait } else { [System.Windows.Input.Cursors]::Arrow }
    }
}

# ---------------------------------------------------------------------------
#  Row construction
# ---------------------------------------------------------------------------

function New-T4WTweakRow {
    param($Tweak)

    $row = New-Object System.Windows.Controls.Border
    $row.Tag = $Tweak.Id
    $row.BorderThickness = New-Object System.Windows.Thickness(0, 0, 0, 1)
    $row.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, 'LineBrush')
    $row.Background = [System.Windows.Media.Brushes]::Transparent
    $row.SnapsToDevicePixels = $true

    $grid = New-Object System.Windows.Controls.Grid
    $colRail = New-Object System.Windows.Controls.ColumnDefinition
    $colRail.Width = [System.Windows.GridLength]::Auto
    $colBody = New-Object System.Windows.Controls.ColumnDefinition
    $colBody.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
    $colRight = New-Object System.Windows.Controls.ColumnDefinition
    $colRight.Width = [System.Windows.GridLength]::Auto
    $grid.ColumnDefinitions.Add($colRail)
    $grid.ColumnDefinitions.Add($colBody)
    $grid.ColumnDefinitions.Add($colRight)

    $rail = New-Object System.Windows.Controls.Border
    $rail.Width = 2
    $rail.CornerRadius = New-Object System.Windows.CornerRadius(1)
    $rail.Margin = New-Object System.Windows.Thickness(0, 6, 0, 6)
    $rail.Background = [System.Windows.Media.Brushes]::Transparent
    [System.Windows.Controls.Grid]::SetColumn($rail, 0)
    $grid.Children.Add($rail) | Out-Null

    $content = New-Object System.Windows.Controls.StackPanel
    $content.Margin = New-Object System.Windows.Thickness(20, 13, 16, 13)
    [System.Windows.Controls.Grid]::SetColumn($content, 1)

    $titleRow = New-Object System.Windows.Controls.WrapPanel
    $titleRow.Orientation = [System.Windows.Controls.Orientation]::Horizontal
    $titleBlock = New-Object System.Windows.Controls.TextBlock
    $titleBlock.Style = $script:T4WWindow.FindResource('RowTitle')
    $titleBlock.Text = $Tweak.Name
    $titleRow.Children.Add($titleBlock) | Out-Null

    if ([bool]$Tweak.RequiresAdmin) {
        $titleRow.Children.Add((New-T4WBadge -Text 'Admin' -Tone 'accent')) | Out-Null
    }
    if ([string]$Tweak.Scope -eq 'Win11') {
        $titleRow.Children.Add((New-T4WBadge -Text 'Win 11')) | Out-Null
    } elseif ([string]$Tweak.Scope -eq 'Win10') {
        $titleRow.Children.Add((New-T4WBadge -Text 'Win 10')) | Out-Null
    }
    if ([string]$Tweak.Risk -eq 'Medium') {
        $titleRow.Children.Add((New-T4WBadge -Text 'Advanced' -Tone 'danger')) | Out-Null
    }
    if ([bool]$Tweak.RestartExplorer) {
        $titleRow.Children.Add((New-T4WBadge -Text 'Restart')) | Out-Null
    }

    $content.Children.Add($titleRow) | Out-Null

    $description = New-Object System.Windows.Controls.TextBlock
    $description.Style = $script:T4WWindow.FindResource('RowDescription')
    $description.Text = $Tweak.Description
    $content.Children.Add($description) | Out-Null
    $grid.Children.Add($content) | Out-Null

    $right = New-Object System.Windows.Controls.StackPanel
    $right.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Right
    $right.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    $right.MinWidth = 76
    $right.Margin = New-Object System.Windows.Thickness(0, 11, 0, 11)
    [System.Windows.Controls.Grid]::SetColumn($right, 2)

    $toggle = New-Object System.Windows.Controls.Primitives.ToggleButton
    $toggle.Style = $script:T4WWindow.FindResource('SwitchToggle')
    $toggle.Tag = $Tweak.Id
    $toggle.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Right
    [System.Windows.Automation.AutomationProperties]::SetName($toggle, $Tweak.Name)
    [System.Windows.Automation.AutomationProperties]::SetHelpText($toggle, $Tweak.Description)
    $toggle.Add_Checked({
        param($sender, $eventArgs)
        Handle-T4WToggle -Sender $sender -Desired $true
    })
    $toggle.Add_Unchecked({
        param($sender, $eventArgs)
        Handle-T4WToggle -Sender $sender -Desired $false
    })
    $right.Children.Add($toggle) | Out-Null

    $status = New-Object System.Windows.Controls.TextBlock
    $status.Style = $script:T4WWindow.FindResource('RowStatus')
    $status.Text = 'Off'
    $right.Children.Add($status) | Out-Null
    $grid.Children.Add($right) | Out-Null

    $row.Child = $grid

    $record = [pscustomobject]@{
        Id         = [string]$Tweak.Id
        Tweak      = $Tweak
        Element    = $row
        Rail       = $rail
        Toggle     = $toggle
        Status     = $status
        Condition  = $null
        SearchText = (Get-T4WRowSearchText -Tweak $Tweak)
        IsLast     = $false
    }
    $script:T4WRowMap[$record.Id] = $record

    $row.Add_MouseEnter({
        param($sender, $eventArgs)
        $rec = $script:T4WRowMap[[string]$sender.Tag]
        if ($null -ne $rec -and $null -ne $rec.Condition -and [bool]$rec.Condition.Available) {
            $sender.Background = $script:T4WWindow.FindResource('HoverBrush')
        }
    })
    $row.Add_MouseLeave({
        param($sender, $eventArgs)
        $sender.Background = [System.Windows.Media.Brushes]::Transparent
    })

    Set-T4WElementTooltip -Element $row -Text (Get-T4WTooltipDetail -Tweak $Tweak)
    return $record
}

function Build-T4WTweakGroups {
    $panel = $script:T4WWindow.FindName('GroupsPanel')
    $panel.Children.Clear()
    $script:T4WGroupMap = @{}
    $script:T4WRowMap = @{}

    foreach ($category in @($script:T4WCatalog.Categories)) {
        $tweaks = @($script:T4WCatalog.Tweaks | Where-Object { $_.Category -eq $category.Id })
        if ($tweaks.Count -eq 0) { continue }

        $group = New-Object System.Windows.Controls.StackPanel
        $group.Margin = New-Object System.Windows.Thickness(0, 0, 0, 26)

        $header = New-Object System.Windows.Controls.StackPanel
        $header.Margin = New-Object System.Windows.Thickness(0, 0, 0, 8)

        $titleLine = New-Object System.Windows.Controls.StackPanel
        $titleLine.Orientation = [System.Windows.Controls.Orientation]::Horizontal
        $title = New-Object System.Windows.Controls.TextBlock
        $title.Style = $script:T4WWindow.FindResource('GroupTitle')
        $title.Text = $category.Name
        $meta = New-Object System.Windows.Controls.TextBlock
        $meta.Style = $script:T4WWindow.FindResource('GroupMeta')
        $meta.Text = ''
        $titleLine.Children.Add($title) | Out-Null
        $titleLine.Children.Add($meta) | Out-Null
        $header.Children.Add($titleLine) | Out-Null

        $blurb = New-Object System.Windows.Controls.TextBlock
        $blurb.FontSize = 11.5
        $blurb.Text = $category.Blurb
        $blurb.Margin = New-Object System.Windows.Thickness(0, 3, 0, 6)
        $blurb.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, 'MutedBrush')
        $header.Children.Add($blurb) | Out-Null
        $group.Children.Add($header) | Out-Null

        $rowIds = @()
        foreach ($tweak in $tweaks) {
            $record = New-T4WTweakRow -Tweak $tweak
            $rowIds += $record.Id
            $group.Children.Add($record.Element) | Out-Null
        }

        if ($rowIds.Count -gt 0) {
            $lastRecord = $script:T4WRowMap[$rowIds[$rowIds.Count - 1]]
            $lastRecord.Element.BorderThickness = New-Object System.Windows.Thickness(0)
            $lastRecord.IsLast = $true
        }

        $panel.Children.Add($group) | Out-Null
        $script:T4WGroupMap[$category.Id] = [pscustomobject]@{
            Id      = $category.Id
            Category = $category
            Panel   = $group
            Header  = $header
            Meta    = $meta
            RowIds  = @($rowIds)
        }
    }
}

# ---------------------------------------------------------------------------
#  Navigation, tools, view state
# ---------------------------------------------------------------------------

function New-T4WNavItem {
    param([string]$Id, [string]$Label, [string]$Glyph, [int]$Count = -1, [switch]$NoCount)

    $button = New-Object System.Windows.Controls.RadioButton
    $button.Style = $script:T4WWindow.FindResource('NavItem')
    $button.GroupName = 'T4WNav'
    $button.Tag = $Id
    [System.Windows.Automation.AutomationProperties]::SetName($button, $Label)

    $content = New-Object System.Windows.Controls.Grid
    $c0 = New-Object System.Windows.Controls.ColumnDefinition
    $c0.Width = [System.Windows.GridLength]::Auto
    $c1 = New-Object System.Windows.Controls.ColumnDefinition
    $c1.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
    $c2 = New-Object System.Windows.Controls.ColumnDefinition
    $c2.Width = [System.Windows.GridLength]::Auto
    $content.ColumnDefinitions.Add($c0)
    $content.ColumnDefinitions.Add($c1)
    $content.ColumnDefinitions.Add($c2)

    $icon = New-Object System.Windows.Controls.TextBlock
    $icon.Text = $Glyph
    $icon.FontFamily = $script:T4WWindow.FindResource('GlyphFont')
    $icon.FontSize = 13
    $icon.Opacity = 0.8
    $icon.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    $icon.Width = 20
    $content.Children.Add($icon) | Out-Null

    $text = New-Object System.Windows.Controls.TextBlock
    $text.Text = $Label
    $text.FontSize = 12.8
    $text.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    $text.TextTrimming = [System.Windows.TextTrimming]::CharacterEllipsis
    $text.Margin = New-Object System.Windows.Thickness(4, 0, 0, 0)
    [System.Windows.Controls.Grid]::SetColumn($text, 1)
    $content.Children.Add($text) | Out-Null

    $countBlock = New-Object System.Windows.Controls.TextBlock
    $countBlock.FontFamily = $script:T4WWindow.FindResource('DataFont')
    $countBlock.FontSize = 10
    $countBlock.Opacity = 0.55
    $countBlock.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    $countBlock.Margin = New-Object System.Windows.Thickness(8, 0, 0, 0)
    if ($NoCount) {
        $countBlock.Text = ''
    } else {
        $countBlock.Text = [string]$Count
    }
    [System.Windows.Controls.Grid]::SetColumn($countBlock, 2)
    $content.Children.Add($countBlock) | Out-Null

    $button.Content = $content
    $button.Add_Checked({
        param($sender, $eventArgs)
        Handle-T4WNavChecked -Sender $sender
    })

    $script:T4WNavButtons[$Id] = $button
    if (-not $NoCount) {
        $script:T4WNavCounts[$Id] = $countBlock
    }
    return $button
}

function Build-T4WNavigation {
    $panel = $script:T4WWindow.FindName('NavPanel')
    $panel.Children.Clear()
    $script:T4WNavButtons = @{}
    $script:T4WNavCounts = @{}

    $panel.Children.Add((New-T4WNavSection -Text 'System')) | Out-Null
    $panel.Children.Add((New-T4WNavItem -Id 'overview' -Label 'Dashboard' -Glyph ([string][char]0xE80F) -NoCount)) | Out-Null
    $panel.Children.Add((New-T4WNavItem -Id 'specs' -Label 'Specs' -Glyph ([string][char]0xE7F4) -NoCount)) | Out-Null
    $panel.Children.Add((New-T4WNavItem -Id 'cleanup' -Label 'Cleanup' -Glyph ([string][char]0xE75C) -NoCount)) | Out-Null
    $panel.Children.Add((New-T4WNavItem -Id 'uninstall' -Label 'Uninstall' -Glyph ([string][char]0xE7B8) -NoCount)) | Out-Null
    $panel.Children.Add((New-T4WNavItem -Id 'startup' -Label 'Startup' -Glyph ([string][char]0xE768) -NoCount)) | Out-Null

    $panel.Children.Add((New-T4WNavSection -Text 'Tweaks')) | Out-Null
    $total = @($script:T4WCatalog.Tweaks).Count
    $panel.Children.Add((New-T4WNavItem -Id 'all' -Label 'All tweaks' -Glyph ([string][char]0xE8FD) -Count $total)) | Out-Null

    foreach ($category in @($script:T4WCatalog.Categories)) {
        $count = @($script:T4WCatalog.Tweaks | Where-Object { $_.Category -eq $category.Id }).Count
        $panel.Children.Add((New-T4WNavItem -Id $category.Id -Label $category.Name -Glyph ([string]$category.Glyph) -Count $count)) | Out-Null
    }

    $panel.Children.Add((New-T4WNavSection -Text 'Utilities')) | Out-Null
    $panel.Children.Add((New-T4WNavItem -Id 'tools' -Label 'Tools' -Glyph ([string][char]0xE90F) -NoCount)) | Out-Null
    $panel.Children.Add((New-T4WNavItem -Id 'about' -Label 'About' -Glyph ([string][char]0xE946) -NoCount)) | Out-Null
}

function New-T4WActionRow {
    param(
        [string]$Title,
        [string]$Description,
        [string]$ButtonText,
        [scriptblock]$OnClick,
        [string[]]$Badges = @()
    )

    $row = New-Object System.Windows.Controls.Border
    $row.BorderThickness = New-Object System.Windows.Thickness(0, 0, 0, 1)
    $row.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, 'LineBrush')
    $row.Background = [System.Windows.Media.Brushes]::Transparent

    $grid = New-Object System.Windows.Controls.Grid
    $c0 = New-Object System.Windows.Controls.ColumnDefinition
    $c0.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
    $c1 = New-Object System.Windows.Controls.ColumnDefinition
    $c1.Width = [System.Windows.GridLength]::Auto
    $grid.ColumnDefinitions.Add($c0)
    $grid.ColumnDefinitions.Add($c1)

    $content = New-Object System.Windows.Controls.StackPanel
    $content.Margin = New-Object System.Windows.Thickness(20, 14, 20, 14)

    $titleRow = New-Object System.Windows.Controls.WrapPanel
    $titleRow.Orientation = [System.Windows.Controls.Orientation]::Horizontal
    $titleBlock = New-Object System.Windows.Controls.TextBlock
    $titleBlock.Style = $script:T4WWindow.FindResource('RowTitle')
    $titleBlock.Text = $Title
    $titleRow.Children.Add($titleBlock) | Out-Null
    foreach ($badge in $Badges) {
        if ($badge -eq 'Admin') {
            $titleRow.Children.Add((New-T4WBadge -Text 'Admin' -Tone 'accent')) | Out-Null
        } elseif ($badge -eq 'Advanced') {
            $titleRow.Children.Add((New-T4WBadge -Text 'Advanced' -Tone 'danger')) | Out-Null
        }
    }
    $content.Children.Add($titleRow) | Out-Null

    $descriptionBlock = New-Object System.Windows.Controls.TextBlock
    $descriptionBlock.Style = $script:T4WWindow.FindResource('RowDescription')
    $descriptionBlock.Text = $Description
    $content.Children.Add($descriptionBlock) | Out-Null
    $grid.Children.Add($content) | Out-Null

    $button = New-Object System.Windows.Controls.Button
    $button.Content = $ButtonText
    $button.Style = $script:T4WWindow.FindResource('SecondaryButton')
    $button.MinWidth = 112
    $button.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    $button.Margin = New-Object System.Windows.Thickness(20, 0, 20, 0)
    [System.Windows.Controls.Grid]::SetColumn($button, 1)
    if ($null -ne $OnClick) {
        $button.Add_Click($OnClick)
    }
    $grid.Children.Add($button) | Out-Null

    $row.Child = $grid
    $row.Add_MouseEnter({
        param($sender, $eventArgs)
        $sender.Background = $script:T4WWindow.FindResource('HoverBrush')
    })
    $row.Add_MouseLeave({
        param($sender, $eventArgs)
        $sender.Background = [System.Windows.Media.Brushes]::Transparent
    })
    Set-T4WElementTooltip -Element $row -Text $Description

    return [pscustomobject]@{ Element = $row; Button = $button }
}

function Build-T4WToolsPanel {
    $panel = $script:T4WWindow.FindName('ToolsPanel')
    $panel.Children.Clear()
    $script:T4WToolsRefs = @{}

    $restart = New-T4WActionRow -Title 'Restart File Explorer' -Description 'Closes open folder windows and restarts the shell so saved taskbar, Explorer, and context menu changes appear.' -ButtonText 'Restart now' -OnClick { Invoke-T4WRestartTool }
    $panel.Children.Add($restart.Element) | Out-Null

    $restoreRow = New-T4WActionRow -Title 'Create a restore point' -Description 'Asks Windows System Protection for a checkpoint before larger changes. Requires administrator rights and System Protection to be enabled.' -ButtonText 'Create' -OnClick { Invoke-T4WRestorePointTool } -Badges @('Admin')
    $panel.Children.Add($restoreRow.Element) | Out-Null

    $revert = New-T4WActionRow -Title 'Revert all tracked changes' -Description 'Restores every setting Tweak4Windows has changed, using the exact values saved before each change.' -ButtonText 'Revert all' -OnClick { Invoke-T4WRevertAllUI }
    $script:T4WToolsRefs['RevertButton'] = $revert.Button
    $panel.Children.Add($revert.Element) | Out-Null

    $open = New-T4WActionRow -Title 'Open the data folder' -Description 'Contains state.json with the saved original values, and actions.log with a history of changes.' -ButtonText 'Open folder' -OnClick { Invoke-T4WOpenDataFolderTool }
    $panel.Children.Add($open.Element) | Out-Null

    $report = New-T4WActionRow -Title 'Copy a system report' -Description 'Copies the Windows build, every tweak state, and the last log lines to the clipboard for troubleshooting.' -ButtonText 'Copy report' -OnClick { Invoke-T4WCopyReportTool }
    $panel.Children.Add($report.Element) | Out-Null

    $refresh = New-T4WActionRow -Title 'Refresh every state' -Description 'Re-reads all settings from Windows. You can also press F5 anywhere in the app.' -ButtonText 'Refresh' -OnClick { Invoke-T4WRefreshTool }
    $panel.Children.Add($refresh.Element) | Out-Null

    $quarantineHeader = New-Object System.Windows.Controls.StackPanel
    $quarantineHeader.Margin = New-Object System.Windows.Thickness(0, 28, 0, 8)
    $quarantineTitle = New-Object System.Windows.Controls.TextBlock
    $quarantineTitle.Style = $script:T4WWindow.FindResource('GroupTitle')
    $quarantineTitle.FontSize = 15
    $quarantineTitle.Text = 'Quarantine'
    $quarantineHeader.Children.Add($quarantineTitle) | Out-Null
    $quarantineNote = New-Object System.Windows.Controls.TextBlock
    $quarantineNote.Style = $script:T4WWindow.FindResource('NoteText')
    $quarantineNote.Text = 'File and folder leftovers moved during uninstall cleanup are kept here. Restore them to their original location, or delete the batch permanently.'
    $quarantineNote.Margin = New-Object System.Windows.Thickness(0, 3, 0, 6)
    $quarantineHeader.Children.Add($quarantineNote) | Out-Null
    $panel.Children.Add($quarantineHeader) | Out-Null
    $quarantineList = New-Object System.Windows.Controls.StackPanel
    $panel.Children.Add($quarantineList) | Out-Null
    $script:T4WToolsRefs['QuarantineList'] = $quarantineList

    $about = New-Object System.Windows.Controls.Grid
    $about.Margin = New-Object System.Windows.Thickness(0, 24, 0, 0)
    $aboutColText = New-Object System.Windows.Controls.ColumnDefinition
    $aboutColText.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
    $aboutColButton = New-Object System.Windows.Controls.ColumnDefinition
    $aboutColButton.Width = [System.Windows.GridLength]::Auto
    $about.ColumnDefinitions.Add($aboutColText)
    $about.ColumnDefinitions.Add($aboutColButton)

    $aboutStack = New-Object System.Windows.Controls.StackPanel
    $aboutTitle = New-Object System.Windows.Controls.TextBlock
    $aboutTitle.Text = 'About Tweak4Windows'
    $aboutTitle.FontFamily = $script:T4WWindow.FindResource('DisplayFont')
    $aboutTitle.FontSize = 15
    $aboutTitle.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, 'TextBrush')
    $aboutStack.Children.Add($aboutTitle) | Out-Null

    $aboutText = New-Object System.Windows.Controls.TextBlock
    $aboutText.Text = ('Version ' + $script:T4WVersion + '. Features, safety model, developer credit, and the MIT license. Changes and logs stay in a local JSON file and are never uploaded.')
    $aboutText.FontSize = 11.5
    $aboutText.LineHeight = 17
    $aboutText.TextWrapping = [System.Windows.TextWrapping]::Wrap
    $aboutText.Margin = New-Object System.Windows.Thickness(0, 6, 16, 6)
    $aboutText.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, 'MutedBrush')
    $aboutStack.Children.Add($aboutText) | Out-Null

    $aboutPath = New-Object System.Windows.Controls.TextBlock
    $aboutPath.Text = $script:T4WDataDir
    $aboutPath.FontFamily = $script:T4WWindow.FindResource('DataFont')
    $aboutPath.FontSize = 9.5
    $aboutPath.TextWrapping = [System.Windows.TextWrapping]::Wrap
    $aboutPath.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, 'DimBrush')
    $aboutStack.Children.Add($aboutPath) | Out-Null
    $script:T4WToolsRefs['DataPath'] = $aboutPath
    $about.Children.Add($aboutStack) | Out-Null

    $aboutButton = New-Object System.Windows.Controls.Button
    $aboutButton.Content = 'Open About'
    $aboutButton.Style = $script:T4WWindow.FindResource('TextButton')
    $aboutButton.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    $aboutButton.Margin = New-Object System.Windows.Thickness(16, 0, 0, 0)
    $aboutButton.Add_Click({ Set-T4WView -ViewId 'about' })
    [System.Windows.Controls.Grid]::SetColumn($aboutButton, 1)
    $about.Children.Add($aboutButton) | Out-Null

    $panel.Children.Add($about) | Out-Null
}

$script:T4WQuarantineBatchMap = @{}

function Render-T4WQuarantineList {
    $list = $script:T4WToolsRefs['QuarantineList']
    if ($null -eq $list) { return }
    $list.Children.Clear()
    $script:T4WQuarantineBatchMap = @{}
    $batches = @(Get-T4WQuarantineBatches)
    if ($batches.Count -eq 0) {
        $note = New-Object System.Windows.Controls.TextBlock
        $note.Style = $script:T4WWindow.FindResource('NoteText')
        $note.Text = 'No quarantined items.'
        $note.Margin = New-Object System.Windows.Thickness(0, 2, 0, 8)
        $list.Children.Add($note) | Out-Null
        return
    }
    foreach ($batch in $batches) {
        $script:T4WQuarantineBatchMap[[string]$batch.BatchId] = $batch
        $row = New-Object System.Windows.Controls.Border
        $row.BorderThickness = New-Object System.Windows.Thickness(0, 0, 0, 1)
        $row.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, 'LineBrush')
        $row.Padding = New-Object System.Windows.Thickness(0, 9, 0, 9)

        $grid = New-Object System.Windows.Controls.Grid
        $colText = New-Object System.Windows.Controls.ColumnDefinition
        $colText.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
        $colButtons = New-Object System.Windows.Controls.ColumnDefinition
        $colButtons.Width = [System.Windows.GridLength]::Auto
        $grid.ColumnDefinitions.Add($colText)
        $grid.ColumnDefinitions.Add($colButtons)

        $stack = New-Object System.Windows.Controls.StackPanel
        $title = New-Object System.Windows.Controls.TextBlock
        $title.Style = $script:T4WWindow.FindResource('CellTitle')
        $source = if ([string]::IsNullOrWhiteSpace([string]$batch.Source)) { 'Quarantine batch' } else { [string]$batch.Source }
        $title.Text = $source
        $stack.Children.Add($title) | Out-Null
        $meta = New-Object System.Windows.Controls.TextBlock
        $meta.Style = $script:T4WWindow.FindResource('CellMeta')
        $meta.Margin = New-Object System.Windows.Thickness(0, 2, 0, 0)
        $when = ''
        if ($null -ne $batch.CreatedAt) { $when = ([datetime]$batch.CreatedAt).ToString('MMM d, HH:mm') }
        $meta.Text = ([string]$batch.StoredCount + ' item(s) - ' + (Format-T4WBytes -Bytes ([long]$batch.Bytes)) + $(if ($when) { ' - ' + $when } else { '' }))
        $stack.Children.Add($meta) | Out-Null
        $path = New-Object System.Windows.Controls.TextBlock
        $path.Style = $script:T4WWindow.FindResource('CellData')
        $path.Margin = New-Object System.Windows.Thickness(0, 2, 0, 0)
        $path.Text = [string]$batch.Path
        $stack.Children.Add($path) | Out-Null
        $grid.Children.Add($stack) | Out-Null

        $buttons = New-Object System.Windows.Controls.StackPanel
        $buttons.Orientation = [System.Windows.Controls.Orientation]::Horizontal
        $buttons.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
        $restore = New-Object System.Windows.Controls.Button
        $restore.Style = $script:T4WWindow.FindResource('SecondaryButton')
        $restore.Content = 'Restore'
        $restore.MinWidth = 82
        $restore.Padding = New-Object System.Windows.Thickness(10, 5, 10, 5)
        $restore.Tag = [string]$batch.BatchId
        $restore.Add_Click({ param($sender, $eventArgs) Restore-T4WQuarantineBatchUI -BatchId ([string]$sender.Tag) })
        $buttons.Children.Add($restore) | Out-Null
        $delete = New-Object System.Windows.Controls.Button
        $delete.Style = $script:T4WWindow.FindResource('TextButton')
        $delete.Content = 'Delete permanently'
        $delete.Foreground = $script:T4WWindow.FindResource('DangerBrush')
        $delete.Margin = New-Object System.Windows.Thickness(8, 0, 0, 0)
        $delete.Tag = [string]$batch.BatchId
        $delete.Add_Click({ param($sender, $eventArgs) Delete-T4WQuarantineBatchUI -BatchId ([string]$sender.Tag) })
        $buttons.Children.Add($delete) | Out-Null
        [System.Windows.Controls.Grid]::SetColumn($buttons, 1)
        $grid.Children.Add($buttons) | Out-Null

        $row.Child = $grid
        $list.Children.Add($row) | Out-Null
    }
}

function Restore-T4WQuarantineBatchUI {
    param([string]$BatchId)
    if (-not $script:T4WQuarantineBatchMap.ContainsKey($BatchId)) { return }
    $batch = $script:T4WQuarantineBatchMap[$BatchId]
    $accepted = Show-T4WConfirm -Title 'Restore quarantined items?' -Message ('Restore ' + $batch.StoredCount + ' item(s), ' + (Format-T4WBytes -Bytes ([long]$batch.Bytes)) + ', to their original locations?') -Detail 'Existing files are never overwritten. Items that fail to restore stay in quarantine.' -PrimaryText 'Restore items'
    if (-not $accepted) { return }
    Set-T4WBusy -Busy $true
    try {
        $result = Restore-T4WQuarantineBatch -Batch $batch
        Set-T4WStatusMessage ('Restored ' + $result.Restored + ' quarantined item(s).')
        if (@($result.Failed).Count -gt 0) {
            $lines = @()
            foreach ($failure in @($result.Failed | Select-Object -First 8)) { $lines += ([string]$failure.Path + ': ' + [string]$failure.Error) }
            Show-T4WInfo -Title 'Some items were not restored' -Message ('Restored ' + $result.Restored + ' item(s); ' + @($result.Failed).Count + ' could not be restored.') -Detail ($lines -join [Environment]::NewLine)
        }
    } catch {
        Show-T4WInfo -Title 'Restore failed' -Message $_.Exception.Message -Detail $script:T4WLogFile
    } finally {
        Set-T4WBusy -Busy $false
        Render-T4WQuarantineList
    }
}

function Delete-T4WQuarantineBatchUI {
    param([string]$BatchId)
    if (-not $script:T4WQuarantineBatchMap.ContainsKey($BatchId)) { return }
    $batch = $script:T4WQuarantineBatchMap[$BatchId]
    $accepted = Show-T4WDialog -Title 'Delete quarantined items permanently?' -Message ('Delete ' + $batch.StoredCount + ' item(s), ' + (Format-T4WBytes -Bytes ([long]$batch.Bytes)) + ', from quarantine?') -Detail ('Source: ' + [string]$batch.Source + [Environment]::NewLine + 'This deletes the quarantined copies permanently. It cannot be undone by Tweak4Windows.') -PrimaryText 'Delete permanently' -SecondaryText 'Cancel' -Danger -RequireAcknowledge -AcknowledgeText 'I understand the quarantined copies will be permanently deleted.'
    if (-not $accepted) { return }
    Set-T4WBusy -Busy $true
    try {
        Remove-T4WQuarantineBatch -Batch $batch
        Set-T4WStatusMessage 'Quarantine batch deleted permanently.'
    } catch {
        Show-T4WInfo -Title 'Quarantine delete failed' -Message $_.Exception.Message -Detail $script:T4WLogFile
    } finally {
        Set-T4WBusy -Busy $false
        Render-T4WQuarantineList
    }
}

function Show-T4WToolsPage {
    Render-T4WQuarantineList
    Update-T4WStatusBar
}

# ---------------------------------------------------------------------------
#  State refresh and view rendering
# ---------------------------------------------------------------------------

function Update-T4WRowVisual {
    param($Record)

    $condition = $Record.Condition
    if ($null -eq $condition) { return }

    $script:T4WSuppressToggle = $true
    try {
        if ([string]$condition.State -eq 'On') {
            $Record.Toggle.IsChecked = $true
        } else {
            $Record.Toggle.IsChecked = $false
        }
    } finally {
        $script:T4WSuppressToggle = $false
    }

    $available = [bool]$condition.Available
    $Record.Toggle.IsEnabled = $available -and ([string]$condition.State -ne 'Error')
    $Record.Element.Opacity = if ($available) { 1.0 } else { 0.55 }

    $railState = [string]$condition.State
    if ($available -and ($railState -eq 'On' -or $railState -eq 'Mixed')) {
        $Record.Rail.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, 'AccentBrush')
    } else {
        $Record.Rail.Background = [System.Windows.Media.Brushes]::Transparent
    }

    $statusText = 'Off'
    $statusBrush = 'DimBrush'
    switch ($railState) {
        'On' { $statusText = 'On'; $statusBrush = 'AccentBrush' }
        'Mixed' { $statusText = 'Mixed'; $statusBrush = 'AccentBrush' }
        'Off' { $statusText = 'Off'; $statusBrush = 'DimBrush' }
        'Unavailable' { $statusText = (Get-T4WShortReason ([string]$condition.Reason)); $statusBrush = 'DimBrush' }
        'Error' { $statusText = 'Check failed'; $statusBrush = 'DangerBrush' }
        default { $statusText = [string]$railState }
    }
    $Record.Status.Text = $statusText
    $Record.Status.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, $statusBrush)

    if (-not $available) {
        Set-T4WElementTooltip -Element $Record.Toggle -Text ([string]$condition.Reason)
    } elseif ([bool]$Record.Tweak.RequiresAdmin -and -not $script:T4WIsAdmin) {
        Set-T4WElementTooltip -Element $Record.Toggle -Text 'Requires administrator rights. Click to restart Tweak4Windows elevated.'
    } else {
        $action = if ($railState -eq 'On') { 'Turn off ' } else { 'Turn on ' }
        Set-T4WElementTooltip -Element $Record.Toggle -Text ($action + $Record.Tweak.Name)
    }
}

function Update-T4WGroupMetas {
    foreach ($categoryId in $script:T4WGroupMap.Keys) {
        $group = $script:T4WGroupMap[$categoryId]
        $available = 0
        $on = 0
        foreach ($rowId in $group.RowIds) {
            $rec = $script:T4WRowMap[$rowId]
            if ($null -eq $rec -or $null -eq $rec.Condition) { continue }
            if ([bool]$rec.Condition.Available) {
                $available++
                if ([string]$rec.Condition.State -eq 'On') { $on++ }
            }
        }
        $group.Meta.Text = ('{0} on / {1} available' -f $on, $available)
    }
}

function Update-T4WNavCounts {
    $availableTotal = 0
    foreach ($category in @($script:T4WCatalog.Categories)) {
        $count = 0
        foreach ($tweak in @($script:T4WCatalog.Tweaks | Where-Object { $_.Category -eq $category.Id })) {
            $rec = $script:T4WRowMap[[string]$tweak.Id]
            if ($null -ne $rec -and $null -ne $rec.Condition -and [bool]$rec.Condition.Available) { $count++ }
        }
        $availableTotal += $count
        if ($script:T4WNavCounts.ContainsKey($category.Id)) {
            $script:T4WNavCounts[$category.Id].Text = [string]$count
        }
    }
    if ($script:T4WNavCounts.ContainsKey('all')) {
        $script:T4WNavCounts['all'].Text = [string]$availableTotal
    }
}

function Get-T4WViewCounts {
    param([string]$ViewId)

    $isAll = ($ViewId -eq 'all')
    $categoryId = $ViewId
    $available = 0
    $on = 0
    foreach ($tweak in @($script:T4WCatalog.Tweaks)) {
        if (-not $isAll -and $tweak.Category -ne $categoryId) { continue }
        $rec = $script:T4WRowMap[[string]$tweak.Id]
        if ($null -eq $rec -or $null -eq $rec.Condition) { continue }
        if (-not [bool]$rec.Condition.Available) { continue }
        $available++
        if ([string]$rec.Condition.State -eq 'On') { $on++ }
    }
    return [pscustomobject]@{ On = $on; Available = $available }
}

function Update-T4WContentStat {
    $stat = $script:T4WWindow.FindName('ContentStat')
    if ($null -eq $stat) { return }

    if ($script:T4WSearch -ne '') {
        $stat.Text = ([string]$script:T4WSearchResultCount + ' result' + $(if ($script:T4WSearchResultCount -eq 1) { '' } else { 's' }))
        return
    }
    if ($script:T4WView -in @('overview', 'specs', 'cleanup', 'uninstall', 'startup', 'about')) {
        return
    }
    if ($script:T4WView -eq 'tools') {
        $stat.Text = ('v' + $script:T4WVersion)
        return
    }
    $counts = Get-T4WViewCounts -ViewId $script:T4WView
    $stat.Text = ('{0} on / {1} available' -f $counts.On, $counts.Available)
}

function Update-T4WStatusBar {
    $baselines = Get-T4WBaselineCount
    $summary = $script:T4WWindow.FindName('StatusSummary')
    $dot = $script:T4WWindow.FindName('StatusDot')
    $button = $script:T4WWindow.FindName('RevertAllButton')

    if ($baselines -gt 0) {
        $summary.Text = ([string]$baselines + $(if ($baselines -eq 1) { ' tracked change' } else { ' tracked changes' }))
        $dot.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, 'AccentBrush')
        $button.Content = ('Revert all changes (' + $baselines + ')')
        $button.IsEnabled = $true
    } else {
        $summary.Text = 'No tracked changes'
        $dot.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, 'DimBrush')
        $button.Content = 'Revert all changes'
        $button.IsEnabled = $false
    }

    if ($script:T4WToolsRefs.ContainsKey('RevertButton') -and $null -ne $script:T4WToolsRefs['RevertButton']) {
        $script:T4WToolsRefs['RevertButton'].IsEnabled = ($baselines -gt 0)
    }
}

function Update-T4WAllStates {
    $onCount = 0
    $availableCount = 0
    foreach ($tweak in @($script:T4WCatalog.Tweaks)) {
        $condition = Get-T4WCondition -Tweak $tweak
        $record = $script:T4WRowMap[[string]$tweak.Id]
        if ($null -eq $record) { continue }
        $record.Condition = $condition
        Update-T4WRowVisual -Record $record
        if ([bool]$condition.Available) {
            $availableCount++
            if ([string]$condition.State -eq 'On') { $onCount++ }
        }
    }

    Update-T4WGroupMetas
    Update-T4WNavCounts
    Update-T4WStatusBar
    Update-T4WContentStat
    if ($script:T4WSearch -ne '') {
        Update-T4WFilterView
    }
}

function Set-T4WSelectedNav {
    param([string]$ViewId)
    $script:T4WSuppressNav = $true
    try {
        if ($script:T4WNavButtons.ContainsKey($ViewId)) {
            $script:T4WNavButtons[$ViewId].IsChecked = $true
        }
    } finally {
        $script:T4WSuppressNav = $false
    }
}

function Hide-T4WContentPanels {
    foreach ($name in @('OverviewPanel', 'SpecsPanel', 'CleanupPanel', 'UninstallPanel', 'StartupPanel', 'GroupsPanel', 'ToolsPanel', 'AboutPanel')) {
        $panel = $script:T4WWindow.FindName($name)
        if ($null -ne $panel) { $panel.Visibility = [System.Windows.Visibility]::Collapsed }
    }
}

function Set-T4WView {
    param([string]$ViewId)

    if (-not $script:T4WNavButtons.ContainsKey($ViewId)) { $ViewId = 'all' }
    if ($ViewId -ne 'overview' -and (Get-Command Stop-T4WOverviewTimer -ErrorAction SilentlyContinue)) {
        Stop-T4WOverviewTimer
    }
    if ($ViewId -ne 'specs' -and (Get-Command Stop-T4WSpecsBoot -ErrorAction SilentlyContinue)) {
        Stop-T4WSpecsBoot
    }

    $script:T4WView = $ViewId
    Set-T4WSelectedNav -ViewId $ViewId

    $empty = $script:T4WWindow.FindName('EmptySearchPanel')
    $title = $script:T4WWindow.FindName('ContentTitle')
    $subtitle = $script:T4WWindow.FindName('ContentSubtitle')
    $scroll = $script:T4WWindow.FindName('ContentScroll')
    $empty.Visibility = [System.Windows.Visibility]::Collapsed
    Hide-T4WContentPanels
    Set-T4WStatusMessage ''

    switch ($ViewId) {
        'overview' {
            $script:T4WWindow.FindName('OverviewPanel').Visibility = [System.Windows.Visibility]::Visible
            $title.Text = 'Dashboard'
            $subtitle.Text = 'Performance, stability, security, and maintenance, measured locally.'
            Set-T4WPageStat ''
            if (Get-Command Show-T4WOverviewPage -ErrorAction SilentlyContinue) { Show-T4WOverviewPage }
        }
        'specs' {
            $script:T4WWindow.FindName('SpecsPanel').Visibility = [System.Windows.Visibility]::Visible
            $title.Text = 'Specifications'
            $subtitle.Text = 'A read-only inventory of this PC: Windows, hardware, storage, network, and security.'
            Set-T4WPageStat 'read-only'
            if (Get-Command Show-T4WSpecsPage -ErrorAction SilentlyContinue) { Show-T4WSpecsPage }
        }
        'cleanup' {
            $script:T4WWindow.FindName('CleanupPanel').Visibility = [System.Windows.Visibility]::Visible
            $title.Text = 'Cleanup'
            $subtitle.Text = 'Preview temporary files and caches before removing anything. No user documents are touched.'
            Set-T4WPageStat ''
            if (Get-Command Show-T4WCleanupPage -ErrorAction SilentlyContinue) { Show-T4WCleanupPage }
        }
        'uninstall' {
            $script:T4WWindow.FindName('UninstallPanel').Visibility = [System.Windows.Visibility]::Visible
            $title.Text = 'Uninstall'
            $subtitle.Text = 'Run official uninstallers, manage Windows apps, and quarantine leftover files.'
            Set-T4WPageStat ''
            if (Get-Command Show-T4WUninstallPage -ErrorAction SilentlyContinue) { Show-T4WUninstallPage }
        }
        'startup' {
            $script:T4WWindow.FindName('StartupPanel').Visibility = [System.Windows.Visibility]::Visible
            $title.Text = 'Startup'
            $subtitle.Text = 'Review what launches when you sign in. Disabled entries are backed up for safe restore.'
            Set-T4WPageStat ''
            if (Get-Command Show-T4WStartupPage -ErrorAction SilentlyContinue) { Show-T4WStartupPage }
        }
        'tools' {
            $script:T4WWindow.FindName('ToolsPanel').Visibility = [System.Windows.Visibility]::Visible
            $title.Text = 'Tools'
            $subtitle.Text = 'Maintenance, recovery, quarantine, and the local record of every change.'
            if (Get-Command Show-T4WToolsPage -ErrorAction SilentlyContinue) { Show-T4WToolsPage }
            Update-T4WContentStat
        }
        'about' {
            $script:T4WWindow.FindName('AboutPanel').Visibility = [System.Windows.Visibility]::Visible
            $title.Text = 'About'
            $subtitle.Text = 'The app, its safety model, the developer, and the MIT license.'
            Set-T4WPageStat ('v' + $script:T4WVersion)
            if (Get-Command Show-T4WAboutPage -ErrorAction SilentlyContinue) { Show-T4WAboutPage }
        }
        'all' {
            $script:T4WWindow.FindName('GroupsPanel').Visibility = [System.Windows.Visibility]::Visible
            $title.Text = 'All tweaks'
            $subtitle.Text = 'Every available tweak, grouped by what it changes. Original values are saved before anything is written.'
            foreach ($categoryId in $script:T4WGroupMap.Keys) {
                $group = $script:T4WGroupMap[$categoryId]
                $group.Panel.Visibility = [System.Windows.Visibility]::Visible
                $group.Header.Visibility = [System.Windows.Visibility]::Visible
                foreach ($rowId in $group.RowIds) {
                    $script:T4WRowMap[$rowId].Element.Visibility = [System.Windows.Visibility]::Visible
                }
            }
            Update-T4WContentStat
        }
        default {
            if (-not $script:T4WCategoryById.ContainsKey($ViewId)) {
                $ViewId = 'all'
                $script:T4WView = 'all'
                Set-T4WSelectedNav -ViewId 'all'
                if (Get-Command Set-T4WView -ErrorAction SilentlyContinue) {
                    Set-T4WView -ViewId 'all'
                    return
                }
            }
            $script:T4WWindow.FindName('GroupsPanel').Visibility = [System.Windows.Visibility]::Visible
            $category = $script:T4WCategoryById[$ViewId]
            $title.Text = [string]$category.Name
            $subtitle.Text = [string]$category.Blurb + ' Each change keeps a way back.'
            foreach ($categoryId in $script:T4WGroupMap.Keys) {
                $group = $script:T4WGroupMap[$categoryId]
                if ($categoryId -eq $ViewId) {
                    $group.Panel.Visibility = [System.Windows.Visibility]::Visible
                    $group.Header.Visibility = [System.Windows.Visibility]::Collapsed
                    foreach ($rowId in $group.RowIds) {
                        $script:T4WRowMap[$rowId].Element.Visibility = [System.Windows.Visibility]::Visible
                    }
                } else {
                    $group.Panel.Visibility = [System.Windows.Visibility]::Collapsed
                }
            }
            Update-T4WContentStat
        }
    }

    $scroll.ScrollToTop()
    Show-T4WViewReveal -ViewId $ViewId
}

function Update-T4WFilterView {
    $groups = $script:T4WWindow.FindName('GroupsPanel')
    $empty = $script:T4WWindow.FindName('EmptySearchPanel')
    $title = $script:T4WWindow.FindName('ContentTitle')
    $subtitle = $script:T4WWindow.FindName('ContentSubtitle')
    $scroll = $script:T4WWindow.FindName('ContentScroll')

    if ([string]::IsNullOrWhiteSpace($script:T4WSearch)) {
        $empty.Visibility = [System.Windows.Visibility]::Collapsed
        Set-T4WView -ViewId $script:T4WView
        return
    }

    if (Get-Command Stop-T4WOverviewTimer -ErrorAction SilentlyContinue) { Stop-T4WOverviewTimer }
    Hide-T4WContentPanels
    $groups.Visibility = [System.Windows.Visibility]::Visible
    $query = $script:T4WSearch
    $matches = 0

    foreach ($categoryId in $script:T4WGroupMap.Keys) {
        $group = $script:T4WGroupMap[$categoryId]
        $groupMatches = 0
        $group.Header.Visibility = [System.Windows.Visibility]::Visible
        foreach ($rowId in $group.RowIds) {
            $record = $script:T4WRowMap[$rowId]
            $hit = Test-T4WSearchMatch -Haystack $record.SearchText -Query $query
            $record.Element.Visibility = if ($hit) { [System.Windows.Visibility]::Visible } else { [System.Windows.Visibility]::Collapsed }
            if ($hit) { $groupMatches++ }
        }
        $group.Panel.Visibility = if ($groupMatches -gt 0) { [System.Windows.Visibility]::Visible } else { [System.Windows.Visibility]::Collapsed }
        $matches += $groupMatches
    }

    $script:T4WSearchResultCount = $matches
    $title.Text = 'Search'
    if ($matches -eq 0) {
        $subtitle.Text = 'No tweaks match. Try a shorter word, or search for a category such as taskbar, privacy, or mouse.'
        $groups.Visibility = [System.Windows.Visibility]::Collapsed
        $emptyTitle = $script:T4WWindow.FindName('EmptySearchTitle')
        $emptyTitle.Text = 'No tweaks match "' + $query + '"'
        $empty.Visibility = [System.Windows.Visibility]::Visible
    } else {
        $subtitle.Text = ('{0} matching tweak{1} for "{2}".' -f $matches, $(if ($matches -eq 1) { '' } else { 's' }), $query)
        $empty.Visibility = [System.Windows.Visibility]::Collapsed
    }

    $scroll.ScrollToTop()
    Update-T4WContentStat
}

# ---------------------------------------------------------------------------
#  Search and navigation handlers
# ---------------------------------------------------------------------------

function Handle-T4WSearchChanged {
    if ($script:T4WSuppressSearch) { return }
    $box = $script:T4WWindow.FindName('SearchBox')
    $placeholder = $script:T4WWindow.FindName('SearchPlaceholder')
    $script:T4WSearch = $box.Text.Trim()
    $placeholder.Visibility = if ($box.Text.Length -eq 0) { [System.Windows.Visibility]::Visible } else { [System.Windows.Visibility]::Collapsed }
    Update-T4WFilterView
}

function Clear-T4WSearch {
    $box = $script:T4WWindow.FindName('SearchBox')
    if ($box.Text.Length -gt 0) {
        $box.Text = ''
    } else {
        Update-T4WFilterView
    }
}

function Handle-T4WNavChecked {
    param($Sender)
    if ($script:T4WSuppressNav) { return }

    $newView = [string]$Sender.Tag
    $box = $script:T4WWindow.FindName('SearchBox')
    if ($box.Text.Length -gt 0) {
        $script:T4WSuppressSearch = $true
        try {
            $box.Text = ''
            $script:T4WSearch = ''
            $script:T4WWindow.FindName('SearchPlaceholder').Visibility = [System.Windows.Visibility]::Visible
        } finally {
            $script:T4WSuppressSearch = $false
        }
    }
    Set-T4WView -ViewId $newView
}

# ---------------------------------------------------------------------------
#  Toggle handler
# ---------------------------------------------------------------------------

function Handle-T4WToggle {
    param($Sender, [bool]$Desired)

    if ($script:T4WSuppressToggle) { return }
    $id = [string]$Sender.Tag
    if (-not $script:T4WTweakById.ContainsKey($id)) { return }
    $tweak = $script:T4WTweakById[$id]
    $record = $script:T4WRowMap[$id]
    if ($null -eq $record) { return }

    $condition = Get-T4WCondition -Tweak $tweak
    $record.Condition = $condition
    Update-T4WRowVisual -Record $record

    if (-not [bool]$condition.Available) {
        return
    }

    if ([bool]$tweak.RequiresAdmin -and -not $script:T4WIsAdmin) {
        $accepted = Show-T4WElevationPrompt -Message ('"' + $tweak.Name + '" changes system-wide settings and needs administrator rights.')
        if (-not $accepted) {
            Update-T4WRowVisual -Record $record
        }
        return
    }

    if ($Desired -and [string]$tweak.Risk -eq 'Medium') {
        $summary = Get-T4WChangeSummary -Tweak $tweak
        $accepted = Show-T4WConfirm -Title $tweak.Name -Message $tweak.Description -Detail $summary -PrimaryText 'Apply change'
        if (-not $accepted) {
            Update-T4WRowVisual -Record $record
            return
        }
    }

    Set-T4WBusy -Busy $true
    try {
        $result = Invoke-T4WTweak -Tweak $tweak -Desired $(if ($Desired) { 'On' } else { 'Off' })
        if ([string]$result.Result -eq 'NoChange') {
            Set-T4WStatusMessage ($tweak.Name + ': ' + $result.Message)
        } elseif ([string]$result.Result -eq 'Restored') {
            Set-T4WStatusMessage ($tweak.Name + ': restored to its earlier state.')
        } else {
            $verb = if ($Desired) { 'Turned on' } else { 'Turned off' }
            Set-T4WStatusMessage ($verb + ': ' + $tweak.Name)
        }
        if ([string]$result.Result -ne 'NoChange' -and [bool]$result.RestartExplorer) {
            Offer-T4WExplorerRestart
        }
    } catch {
        Set-T4WStatusMessage ('Change failed: ' + $tweak.Name)
        Show-T4WInfo -Title 'Change failed' -Message $_.Exception.Message -Detail ('The engine attempted to restore the saved state. Details are in:' + [Environment]::NewLine + $script:T4WLogFile)
    } finally {
        Set-T4WBusy -Busy $false
        Update-T4WAllStates
    }
}

function Offer-T4WExplorerRestart {
    $accepted = Show-T4WConfirm -Title 'Restart File Explorer?' -Message 'The change is saved. Restart File Explorer now so it appears immediately?' -Detail 'Open folder windows will close. Tweak4Windows stays open.' -PrimaryText 'Restart Explorer' -SecondaryText 'Later'
    if (-not $accepted) {
        Set-T4WStatusMessage 'Saved. Restart File Explorer later to see the change.'
        return
    }
    Set-T4WBusy -Busy $true
    try {
        $result = Restart-T4WExplorer
        if ([bool]$result.Success) {
            Set-T4WStatusMessage 'File Explorer restarted.'
        } else {
            Set-T4WStatusMessage ('Restart failed: ' + $result.Message)
            Show-T4WInfo -Title 'File Explorer was not restarted' -Message $result.Message -Detail 'Sign out and back in, or start Task Manager and restart Windows Explorer.'
        }
    } finally {
        Set-T4WBusy -Busy $false
        Update-T4WAllStates
    }
}

# ---------------------------------------------------------------------------
#  Tools handlers
# ---------------------------------------------------------------------------

function Invoke-T4WRestartTool {
    $accepted = Show-T4WConfirm -Title 'Restart File Explorer?' -Message 'Open folder windows will close and the shell will restart. Tweak4Windows stays open.' -PrimaryText 'Restart Explorer'
    if (-not $accepted) { return }
    Set-T4WBusy -Busy $true
    try {
        $result = Restart-T4WExplorer
        if ([bool]$result.Success) {
            Set-T4WStatusMessage 'File Explorer restarted.'
        } else {
            Set-T4WStatusMessage ('Restart failed: ' + $result.Message)
            Show-T4WInfo -Title 'File Explorer was not restarted' -Message $result.Message
        }
    } finally {
        Set-T4WBusy -Busy $false
    }
}

function Invoke-T4WRestorePointTool {
    if (-not $script:T4WIsAdmin) {
        [void](Show-T4WElevationPrompt -Message 'Creating a system restore point requires administrator rights.')
        return
    }
    $accepted = Show-T4WConfirm -Title 'Create a restore point?' -Message 'Windows will create a System Protection checkpoint named "Tweak4Windows checkpoint".' -Detail 'This can take a minute. Windows may skip it if a restore point was created recently.' -PrimaryText 'Create restore point'
    if (-not $accepted) { return }
    Set-T4WBusy -Busy $true
    try {
        $result = New-T4WRestorePoint
        if ([bool]$result.Success) {
            Set-T4WStatusMessage 'System restore point created.'
            Show-T4WInfo -Title 'Restore point created' -Message $result.Message
        } else {
            Set-T4WStatusMessage 'Restore point failed.'
            Show-T4WInfo -Title 'Restore point not created' -Message $result.Message -Detail 'System Protection may be turned off for the system drive.'
        }
    } finally {
        Set-T4WBusy -Busy $false
    }
}

function Invoke-T4WRevertAllUI {
    $count = Get-T4WBaselineCount
    if ($count -eq 0) {
        Set-T4WStatusMessage 'There are no tracked changes to revert.'
        return
    }

    $needsAdmin = $false
    foreach ($id in @($script:T4WBaselines.Keys)) {
        $tweak = $script:T4WTweakById[$id]
        if ($null -ne $tweak -and [bool]$tweak.RequiresAdmin) { $needsAdmin = $true; break }
    }
    if ($needsAdmin -and -not $script:T4WIsAdmin) {
        [void](Show-T4WElevationPrompt -Message 'Some tracked changes need administrator rights to restore.')
        return
    }

    $needsRestart = $false
    foreach ($id in @($script:T4WBaselines.Keys)) {
        $tweak = $script:T4WTweakById[$id]
        if ($null -ne $tweak -and [bool]$tweak.RestartExplorer) { $needsRestart = $true; break }
    }

    $accepted = Show-T4WConfirm -Title 'Restore original settings?' -Message ('Tweak4Windows will restore ' + $count + $(if ($count -eq 1) { ' tracked change' } else { ' tracked changes' }) + ' using the exact values saved before each change.') -Detail 'Some restored settings need File Explorer restarted or a sign-out before they look right.' -PrimaryText 'Restore all'
    if (-not $accepted) { return }

    Set-T4WBusy -Busy $true
    try {
        $result = Invoke-T4WRevertAll
        Set-T4WStatusMessage $result.Message
        if (@($result.Failed).Count -gt 0) {
            $lines = @()
            foreach ($failure in @($result.Failed)) {
                $lines += ([string]$failure.Id + ': ' + [string]$failure.Error)
            }
            Show-T4WInfo -Title 'Some changes were not restored' -Message $result.Message -Detail ($lines -join [Environment]::NewLine)
        } elseif ($needsRestart) {
            Offer-T4WExplorerRestart
        }
    } catch {
        Show-T4WInfo -Title 'Revert failed' -Message $_.Exception.Message -Detail $script:T4WLogFile
    } finally {
        Set-T4WBusy -Busy $false
        Update-T4WAllStates
    }
}

function Invoke-T4WOpenDataFolderTool {
    try {
        if (-not (Test-Path -LiteralPath $script:T4WDataDir)) {
            New-Item -ItemType Directory -Path $script:T4WDataDir -Force | Out-Null
        }
        Start-Process -FilePath $script:T4WDataDir -ErrorAction Stop | Out-Null
        Set-T4WStatusMessage 'Opened the Tweak4Windows data folder.'
    } catch {
        Show-T4WInfo -Title 'Could not open the data folder' -Message $_.Exception.Message -Detail $script:T4WDataDir
    }
}

function Invoke-T4WCopyReportTool {
    try {
        $report = Get-T4WReport -Catalog $script:T4WCatalog
        [System.Windows.Clipboard]::SetText($report)
        Set-T4WStatusMessage 'System report copied to the clipboard.'
    } catch {
        Show-T4WInfo -Title 'Could not copy the report' -Message $_.Exception.Message
    }
}

function Invoke-T4WRefreshTool {
    Update-T4WAllStates
    if ($script:T4WView -eq 'overview' -and (Get-Command Update-T4WOverviewMetrics -ErrorAction SilentlyContinue)) {
        Update-T4WOverviewMetrics
        Update-T4WOverviewCounts
        if (Get-Command Get-T4WDashboardCpuAverage -ErrorAction SilentlyContinue) {
            $script:T4WOverviewAnimateNextScore = $true
            Update-T4WDashboardIndex -Force -CpuPercent (Get-T4WDashboardCpuAverage)
        }
        Set-T4WStatusMessage 'Dashboard readings and states refreshed.'
    } elseif ($script:T4WView -eq 'specs' -and (Get-Command Refresh-T4WSpecsPage -ErrorAction SilentlyContinue)) {
        Refresh-T4WSpecsPage
    } else {
        Set-T4WStatusMessage 'States refreshed from Windows.'
    }
}

# ---------------------------------------------------------------------------
#  Main window
# ---------------------------------------------------------------------------

function New-T4WMainWindow {
    param(
        [Parameter(Mandatory)]$Catalog,
        [Parameter(Mandatory)]$SystemInfo,
        [Parameter(Mandatory)][string]$XamlPath,
        [string]$IconPath,
        [string]$BrandImagePath
    )

    $script:T4WCatalog = $Catalog
    $script:T4WSystemInfo = $SystemInfo
    $script:T4WRowMap = @{}
    $script:T4WGroupMap = @{}
    $script:T4WNavButtons = @{}
    $script:T4WToolTips = @()
    $script:T4WSearch = ''
    $script:T4WSearchResultCount = 0

    $script:T4WTweakById = @{}
    foreach ($tweak in @($Catalog.Tweaks)) {
        $script:T4WTweakById[[string]$tweak.Id] = $tweak
    }
    $script:T4WCategoryById = @{}
    foreach ($category in @($Catalog.Categories)) {
        $script:T4WCategoryById[[string]$category.Id] = $category
    }

    $xaml = [System.IO.File]::ReadAllText($XamlPath)
    $window = [System.Windows.Markup.XamlReader]::Parse($xaml)
    $script:T4WWindow = $window
    $window.Title = 'Tweak4Windows'

    $brandSource = $null
    if (-not [string]::IsNullOrWhiteSpace($BrandImagePath) -and (Test-Path -LiteralPath $BrandImagePath)) {
        $brandSource = $BrandImagePath
    } elseif (-not [string]::IsNullOrWhiteSpace($IconPath) -and (Test-Path -LiteralPath $IconPath)) {
        $brandSource = $IconPath
    }
    if (-not [string]::IsNullOrWhiteSpace($brandSource)) {
        try {
            $uri = New-Object System.Uri($brandSource, [System.UriKind]::Absolute)
            $image = New-Object System.Windows.Media.Imaging.BitmapImage
            $image.BeginInit()
            $image.UriSource = $uri
            $image.CacheOption = [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad
            $image.EndInit()
            $image.Freeze()
            $script:T4WBrandImage = $image
            $window.Icon = $image
            $brandIcon = $window.FindName('BrandIcon')
            if ($null -ne $brandIcon) {
                $brandIcon.Source = $image
                $brandIcon.ToolTip = 'Tweak4Windows ' + $script:T4WVersion
            }
            $aboutIcon = $window.FindName('AboutIcon')
            if ($null -ne $aboutIcon) { $aboutIcon.Source = $image }
        } catch { }
    }

    $width = [int](Get-T4WPref -Name 'WindowWidth' -Default 1200)
    $height = [int](Get-T4WPref -Name 'WindowHeight' -Default 800)
    if ($width -lt 960) { $width = 960 }
    if ($height -lt 600) { $height = 600 }
    try {
        $workArea = [System.Windows.SystemParameters]::WorkArea
        $maxWidth = [Math]::Max(960, [int][Math]::Floor($workArea.Width) - 32)
        $maxHeight = [Math]::Max(600, [int][Math]::Floor($workArea.Height) - 32)
        if ($width -gt $maxWidth) { $width = $maxWidth }
        if ($height -gt $maxHeight) { $height = $maxHeight }
    } catch { }
    $window.Width = $width
    $window.Height = $height

    $window.FindName('SysName').Text = [string]$SystemInfo.Name
    $buildLine = ''
    if (-not [string]::IsNullOrWhiteSpace([string]$SystemInfo.DisplayVersion)) {
        $buildLine = [string]$SystemInfo.DisplayVersion + ' - '
    }
    $buildLine += 'build ' + [string]$SystemInfo.BuildFull
    $window.FindName('SysBuild').Text = $buildLine
    $window.FindName('SidebarVersion').Text = ('v' + $script:T4WVersion + ' - local state')

    $theme = Get-T4WPref -Name 'Theme' -Default $null
    if ($theme -notin @('dark', 'light')) {
        $theme = Get-T4WSystemTheme
    }
    Apply-T4WTheme -Theme $theme -NoSave

    $chip = $window.FindName('AdminChip')
    $chipContent = New-Object System.Windows.Controls.StackPanel
    $chipContent.Orientation = [System.Windows.Controls.Orientation]::Horizontal
    $chipGlyph = New-Object System.Windows.Controls.TextBlock
    $chipGlyph.Text = [string][char]0xE72E
    $chipGlyph.FontFamily = $window.FindResource('GlyphFont')
    $chipGlyph.FontSize = 10
    $chipGlyph.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    $chipGlyph.Margin = New-Object System.Windows.Thickness(0, 0, 6, 0)
    $chipContent.Children.Add($chipGlyph) | Out-Null
    $chipLabel = New-Object System.Windows.Controls.TextBlock
    $chipLabel.Text = if ($script:T4WIsAdmin) { 'Administrator' } else { 'Standard user' }
    $chipLabel.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    $chipContent.Children.Add($chipLabel) | Out-Null
    $chip.Content = $chipContent
    if (-not $script:T4WIsAdmin) {
        $chip.SetResourceReference([System.Windows.Controls.Control]::ForegroundProperty, 'AccentBrush')
        Set-T4WElementTooltip -Element $chip -Text 'Windows is running this app as a standard user. Click to restart with administrator rights.'
    } else {
        Set-T4WElementTooltip -Element $chip -Text ('Running as administrator for ' + $SystemInfo.UserName + '.')
    }
    [System.Windows.Automation.AutomationProperties]::SetName($chip, 'Account privileges')
    $chip.Add_Click({
        if ($script:T4WIsAdmin) {
            Show-T4WInfo -Title 'Running as administrator' -Message 'Tweak4Windows can change both per-user and system-wide settings.' -Detail 'Windows account: ' + $script:T4WSystemInfo.UserName
        } else {
            [void](Show-T4WElevationPrompt -Message 'Administrator rights unlock system-wide tweaks such as diagnostics policy, long paths, and restore points.')
        }
    })

    $themeButton = $window.FindName('ThemeButton')
    $themeButton.Add_Click({ Toggle-T4WTheme })

    $searchBox = $window.FindName('SearchBox')
    $searchBox.Add_TextChanged({ param($sender, $eventArgs) Handle-T4WSearchChanged })
    $searchBorder = $window.FindName('SearchBorder')
    $searchBox.Add_GotKeyboardFocus({
        $script:T4WWindow.FindName('SearchBorder').SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, 'AccentBrush')
    })
    $searchBox.Add_LostKeyboardFocus({
        $script:T4WWindow.FindName('SearchBorder').SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, 'LineBrush')
    })
    $searchBox.Add_KeyDown({
        param($sender, $eventArgs)
        if ($eventArgs.Key -eq [System.Windows.Input.Key]::Escape) {
            Clear-T4WSearch
            $eventArgs.Handled = $true
        }
    })
    $window.FindName('ClearSearchButton').Add_Click({ Clear-T4WSearch })
    $window.FindName('RevertAllButton').Add_Click({ Invoke-T4WRevertAllUI })

    Build-T4WNavigation
    Build-T4WTweakGroups
    Build-T4WToolsPanel

    foreach ($initializer in @('Initialize-T4WOverviewPage', 'Initialize-T4WSpecsPage', 'Initialize-T4WCleanupPage', 'Initialize-T4WUninstallPage', 'Initialize-T4WStartupPage', 'Initialize-T4WAboutPage')) {
        if (Get-Command $initializer -ErrorAction SilentlyContinue) {
            & $initializer
        }
    }

    $preferredView = [string](Get-T4WPref -Name 'View' -Default 'overview')
    if (-not $script:T4WNavButtons.ContainsKey($preferredView)) { $preferredView = 'all' }
    $script:T4WInitialView = $preferredView

    Update-T4WAllStates
    Set-T4WView -ViewId $preferredView

    Set-T4WStatusMessage 'Changes are tracked locally. The original values are saved before anything is written.'

    $window.Add_KeyDown({
        param($sender, $eventArgs)
        if ($eventArgs.Key -eq [System.Windows.Input.Key]::F5) {
            Invoke-T4WRefreshTool
            $eventArgs.Handled = $true
        } elseif ($eventArgs.Key -eq [System.Windows.Input.Key]::F) {
            $modifiers = [System.Windows.Input.Keyboard]::Modifiers
            if (($modifiers -band [System.Windows.Input.ModifierKeys]::Control) -eq [System.Windows.Input.ModifierKeys]::Control) {
                $box = $script:T4WWindow.FindName('SearchBox')
                [void]$box.Focus()
                $box.SelectAll()
                $eventArgs.Handled = $true
            }
        } elseif ($eventArgs.Key -eq [System.Windows.Input.Key]::Escape) {
            if ($script:T4WSearch -ne '') {
                Clear-T4WSearch
                $eventArgs.Handled = $true
            }
        }
    })

    $window.Add_SourceInitialized({
        Set-T4WWindowChromeTheme -TargetWindow $script:T4WWindow -Theme $script:T4WTheme
    })

    $window.Add_Closing({
        param($sender, $eventArgs)
        if ($script:T4WIsRender) { return }
        try {
            Set-T4WPref -Name 'WindowWidth' -Value ([int]$script:T4WWindow.Width)
            Set-T4WPref -Name 'WindowHeight' -Value ([int]$script:T4WWindow.Height)
            Set-T4WPref -Name 'View' -Value $script:T4WView
            Set-T4WPref -Name 'Theme' -Value $script:T4WTheme
            [void](Save-T4WState)
        } catch { }
    })

    return $window
}

# ---------------------------------------------------------------------------
#  Design-time render
# ---------------------------------------------------------------------------

function Wait-T4WUiIdle {
    param([int]$Milliseconds = 250)
    $script:T4WUiFrame = New-Object System.Windows.Threading.DispatcherFrame
    $script:T4WUiTimer = New-Object System.Windows.Threading.DispatcherTimer
    $script:T4WUiTimer.Interval = [TimeSpan]::FromMilliseconds($Milliseconds)
    $script:T4WUiTimer.Add_Tick({
        param($sender, $eventArgs)
        $sender.Stop()
        $script:T4WUiFrame.Continue = $false
    })
    $script:T4WUiTimer.Start()
    [System.Windows.Threading.Dispatcher]::PushFrame($script:T4WUiFrame)
    $script:T4WUiTimer.Stop()
    $script:T4WUiFrame = $null
    $script:T4WUiTimer = $null
}

function Add-T4WUiTestResult {
    param([string]$Name, [bool]$Ok, [string]$Detail = '')
    $script:T4WUiResults += [pscustomobject]@{ Name = $Name; Ok = $Ok; Detail = $Detail }
    if ($Ok) {
        Write-Host ('  PASS  ' + $Name) -ForegroundColor Green
    } else {
        Write-Host ('  FAIL  ' + $Name + '  ' + $Detail) -ForegroundColor Red
    }
}

function Invoke-T4WUiSelfTest {
    $script:T4WUiResults = @()
    $script:T4WIsRender = $true
    $window = $script:T4WWindow

    Write-Host ''
    Write-Host 'Interface self-test' -ForegroundColor Cyan

    $window.WindowStartupLocation = [System.Windows.WindowStartupLocation]::Manual
    $window.Left = -20000
    $window.Top = -20000
    $window.ShowInTaskbar = $false
    $window.ShowActivated = $false
    $window.Width = 1200
    $window.Height = 800
    $window.Show()
    $window.UpdateLayout()
    Wait-T4WUiIdle -Milliseconds 250
    $window.UpdateLayout()

    Add-T4WUiTestResult 'window icon loaded' ($null -ne $window.Icon)

    $brandIcon = $window.FindName('BrandIcon')
    $aboutIcon = $window.FindName('AboutIcon')
    $brandOk = ($null -ne $brandIcon -and $null -ne $brandIcon.Source) -and
        ($null -ne $aboutIcon -and $null -ne $aboutIcon.Source)
    Add-T4WUiTestResult 'brand icon loaded in the header and About page' $brandOk

    $viewIds = @('overview', 'specs', 'cleanup', 'uninstall', 'startup', 'all')
    foreach ($category in @($script:T4WCatalog.Categories)) { $viewIds += [string]$category.Id }
    $viewIds += @('tools', 'about')
    $pagePanels = @{
        overview  = 'OverviewPanel'
        specs     = 'SpecsPanel'
        cleanup   = 'CleanupPanel'
        uninstall = 'UninstallPanel'
        startup   = 'StartupPanel'
        about     = 'AboutPanel'
    }
    $pageTitles = @{
        overview  = 'Dashboard'
        specs     = 'Specifications'
        cleanup   = 'Cleanup'
        uninstall = 'Uninstall'
        startup   = 'Startup'
        about     = 'About'
    }

    foreach ($viewId in $viewIds) {
        Set-T4WView -ViewId $viewId
        $window.UpdateLayout()
        $titleText = [string]$window.FindName('ContentTitle').Text
        if ($viewId -eq 'all') {
            $expectedTitle = 'All tweaks'
        } elseif ($viewId -eq 'tools') {
            $expectedTitle = 'Tools'
        } elseif ($pageTitles.ContainsKey($viewId)) {
            $expectedTitle = [string]$pageTitles[$viewId]
        } else {
            $expectedTitle = [string]$script:T4WCategoryById[$viewId].Name
        }
        $titleOk = ($titleText -eq $expectedTitle)

        if ($pagePanels.ContainsKey($viewId)) {
            $pagePanel = $window.FindName([string]$pagePanels[$viewId])
            $layoutOk = ($null -ne $pagePanel) -and
                ($pagePanel.Visibility -eq [System.Windows.Visibility]::Visible) -and
                ($window.FindName('GroupsPanel').Visibility -eq [System.Windows.Visibility]::Collapsed) -and
                ($window.FindName('ToolsPanel').Visibility -eq [System.Windows.Visibility]::Collapsed)
        } elseif ($viewId -eq 'tools') {
            $layoutOk = ($window.FindName('ToolsPanel').Visibility -eq [System.Windows.Visibility]::Visible) -and
                ($window.FindName('GroupsPanel').Visibility -eq [System.Windows.Visibility]::Collapsed)
        } else {
            $layoutOk = ($window.FindName('ToolsPanel').Visibility -eq [System.Windows.Visibility]::Collapsed) -and
                ($window.FindName('GroupsPanel').Visibility -eq [System.Windows.Visibility]::Visible)
            if ($viewId -ne 'all') {
                $layoutOk = $layoutOk -and ($script:T4WGroupMap[$viewId].Panel.Visibility -eq [System.Windows.Visibility]::Visible) -and
                    ($script:T4WGroupMap[$viewId].Header.Visibility -eq [System.Windows.Visibility]::Collapsed)
            }
        }

        Add-T4WUiTestResult ('view ' + $viewId) ($titleOk -and $layoutOk) ($titleText)
    }

    Set-T4WView -ViewId 'overview'
    $window.UpdateLayout()
    $dashboardScore = [string]$script:T4WOverviewRefs['ScoreValue'].Text
    $dashboardGrade = [string]$script:T4WOverviewRefs['Grade'].Text
    $dashboardChart = $script:T4WOverviewRefs['ChartCanvas']
    $dashboardCheckCount = if ($null -ne $script:T4WOverviewLastIndex) { @($script:T4WOverviewLastIndex.Checks).Count } else { 0 }
    $dashboardOk = ($dashboardScore -match '^\d+$') -and
        ($dashboardGrade -notin @('Measuring', 'Unavailable', '')) -and
        ($null -ne $dashboardChart -and $dashboardChart.Children.Count -gt 0) -and
        ($dashboardCheckCount -eq 11)
    Add-T4WUiTestResult 'dashboard renders the measured index and trace' $dashboardOk ($dashboardScore + ' / ' + $dashboardGrade)

    Set-T4WView -ViewId 'about'
    $window.UpdateLayout()
    $aboutVersion = [string]$window.FindName('AboutVersion').Text
    $aboutLicense = [string]$window.FindName('AboutLicenseText').Text
    $developerLink = $window.FindName('DeveloperLink')
    $aboutOk = ($aboutVersion -eq ('v' + $script:T4WVersion)) -and
        ($aboutLicense -match 'MIT License') -and
        ($null -ne $developerLink) -and
        ([string]$developerLink.NavigateUri.AbsoluteUri -eq 'https://github.com/benedictusrey')
    Add-T4WUiTestResult 'About page shows version, license, and developer link' $aboutOk $aboutVersion

    Set-T4WView -ViewId 'specs'
    $window.UpdateLayout()
    $specsTabsOk = $true
    $specsDetail = ''
    foreach ($tabId in @('summary', 'hardware', 'storage', 'network', 'security')) {
        Set-T4WSpecsTab -Tab $tabId
        $window.UpdateLayout()
        $panelKey = switch ($tabId) {
            'summary' { 'SpecSummaryPanel' }
            'hardware' { 'SpecHardwarePanel' }
            'storage' { 'SpecStoragePanel' }
            'network' { 'SpecNetworkPanel' }
            'security' { 'SpecSecurityPanel' }
        }
        $specPanel = $script:T4WSpecsRefs[$panelKey]
        if ($null -eq $specPanel -or $specPanel.Visibility -ne [System.Windows.Visibility]::Visible -or $script:T4WSpecsSnapshot -eq $null) {
            $specsTabsOk = $false
            $specsDetail = $tabId
            break
        }
    }
    Add-T4WUiTestResult 'specifications tabs render measured sections' $specsTabsOk $specsDetail

    Set-T4WStatusMessage 'stale status from the previous page'
    Set-T4WView -ViewId 'overview'
    $window.UpdateLayout()
    $statusOk = ([string]$window.FindName('StatusMessage').Text -eq '')
    Add-T4WUiTestResult 'navigation clears the previous status message' $statusOk

    Set-T4WView -ViewId 'all'
    $searchBox = $window.FindName('SearchBox')
    $searchBox.Text = 'extensions'
    $window.UpdateLayout()
    $matchOk = ([string]$window.FindName('ContentTitle').Text -eq 'Search') -and
        ($script:T4WSearchResultCount -ge 1) -and
        ($script:T4WRowMap['explorer-extensions'].Element.Visibility -eq [System.Windows.Visibility]::Visible)
    Add-T4WUiTestResult 'search finds matching tweaks' $matchOk ([string]$script:T4WSearchResultCount + ' result(s)')

    $searchBox.Text = 'zzzznotfound'
    $window.UpdateLayout()
    $emptyOk = ($script:T4WSearchResultCount -eq 0) -and
        ($window.FindName('EmptySearchPanel').Visibility -eq [System.Windows.Visibility]::Visible)
    Add-T4WUiTestResult 'search empty state' $emptyOk

    $searchBox.Text = ''
    $window.UpdateLayout()
    $clearOk = ([string]$window.FindName('ContentTitle').Text -eq 'All tweaks') -and
        ($window.FindName('EmptySearchPanel').Visibility -eq [System.Windows.Visibility]::Collapsed)
    Add-T4WUiTestResult 'clearing search restores the view' $clearOk

    $themeOk = $true
    $themeDetail = ''
    try {
        foreach ($themeName in @('light', 'dark')) {
            Apply-T4WTheme -Theme $themeName -NoSave
            $expectedColor = [System.Windows.Media.Color][System.Windows.Media.ColorConverter]::ConvertFromString($script:T4WThemePalettes[$themeName]['CanvasBrush'])
            $actual = $window.Resources['CanvasBrush']
            if ($null -eq $actual -or $actual.Color -ne $expectedColor) {
                $themeOk = $false
                $themeDetail = $themeName + ' CanvasBrush mismatch'
            }
            $window.UpdateLayout()
        }
    } catch {
        $themeOk = $false
        $themeDetail = $_.Exception.Message
    }
    Add-T4WUiTestResult 'theme switches update resources' $themeOk $themeDetail

    Update-T4WAllStates
    $stateOk = $true
    $stateDetail = ''
    $availableCount = 0
    foreach ($id in $script:T4WRowMap.Keys) {
        $rec = $script:T4WRowMap[$id]
        if ($null -eq $rec.Condition) { $stateOk = $false; $stateDetail = $id + ': missing condition'; break }
        if ([bool]$rec.Condition.Available) { $availableCount++ }
        $checked = [bool]$rec.Toggle.IsChecked
        if (([string]$rec.Condition.State -eq 'On') -ne $checked) {
            $stateOk = $false
            $stateDetail = $id + ': switch/state mismatch'
            break
        }
        if ([string]::IsNullOrWhiteSpace($rec.Status.Text)) {
            $stateOk = $false
            $stateDetail = $id + ': empty status'
            break
        }
    }
    Add-T4WUiTestResult 'rows reflect engine state' $stateOk $stateDetail

    $rowCountOk = ($script:T4WRowMap.Count -eq @($script:T4WCatalog.Tweaks).Count)
    Add-T4WUiTestResult 'every tweak has one row' $rowCountOk ([string]$script:T4WRowMap.Count)

    $navCount = [string]$script:T4WNavCounts['all'].Text
    Add-T4WUiTestResult 'navigation count matches availability' ($navCount -eq [string]$availableCount) ($navCount + ' vs ' + $availableCount)

    $window.Close()

    $failed = @($script:T4WUiResults | Where-Object { -not $_.Ok })
    Write-Host ''
    if ($failed.Count -eq 0) {
        Write-Host ('All ' + @($script:T4WUiResults).Count + ' interface checks passed.') -ForegroundColor Green
    } else {
        Write-Host ($failed.Count.ToString() + ' interface check(s) failed.') -ForegroundColor Red
    }
    Write-Host ''
    return $failed.Count
}

function Write-T4WWindowRender {
    param(
        $Window,
        [string]$Path,
        [ValidateSet('dark', 'light')][string]$Theme,
        [string]$View,
        [int]$Width = 1200,
        [int]$Height = 800
    )

    $script:T4WIsRender = $true
    Apply-T4WTheme -Theme $Theme -NoSave
    if (-not [string]::IsNullOrWhiteSpace($View) -and $script:T4WNavButtons.ContainsKey($View)) {
        Set-T4WView -ViewId $View
    } else {
        Set-T4WView -ViewId 'all'
    }
    Update-T4WAllStates

    $Window.WindowStartupLocation = [System.Windows.WindowStartupLocation]::Manual
    $Window.Left = -20000
    $Window.Top = -20000
    $Window.ShowInTaskbar = $false
    $Window.ShowActivated = $false
    $Window.Width = $Width
    $Window.Height = $Height
    $Window.Show()
    $Window.UpdateLayout()
    Wait-T4WUiIdle -Milliseconds 300
    $Window.UpdateLayout()

    $root = $Window.Content
    $root.UpdateLayout()
    $width = [int][Math]::Ceiling($root.ActualWidth)
    $height = [int][Math]::Ceiling($root.ActualHeight)
    if ($width -le 0) { $width = 1200 }
    if ($height -le 0) { $height = 800 }

    $bitmap = New-Object System.Windows.Media.Imaging.RenderTargetBitmap($width, $height, 96, 96, [System.Windows.Media.PixelFormats]::Pbgra32)
    $bitmap.Render($root)

    $directory = Split-Path -Parent $Path
    if (-not [string]::IsNullOrWhiteSpace($directory) -and -not (Test-Path -LiteralPath $directory)) {
        New-Item -ItemType Directory -Path $directory -Force | Out-Null
    }
    $encoder = New-Object System.Windows.Media.Imaging.PngBitmapEncoder
    $encoder.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($bitmap))
    $stream = [System.IO.File]::Open($Path, [System.IO.FileMode]::Create)
    try { $encoder.Save($stream) } finally { $stream.Close() }

    $Window.Close()
}
