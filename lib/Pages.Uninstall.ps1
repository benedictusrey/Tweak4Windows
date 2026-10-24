# Pages.Uninstall.ps1 - part of Tweak4Windows
# Programs, Windows apps, and safe leftover quarantine.

$script:T4WUninstallPageBuilt = $false
$script:T4WUninstallTab = 'programs'
$script:T4WUninstallSuppressTab = $false
$script:T4WUninstallRefs = @{}
$script:T4WUninstallProgramsCache = $null
$script:T4WUninstallAppsCache = $null
$script:T4WUninstallProgramMap = @{}
$script:T4WUninstallAppMap = @{}
$script:T4WUninstallProgramRows = @()
$script:T4WUninstallAppRows = @()
$script:T4WUninstallAppCheckboxes = @{}
$script:T4WUninstallSelectedApps = @{}
$script:T4WUninstallProgramFilter = ''
$script:T4WUninstallAppFilter = ''
$script:T4WUninstallRecentMap = @{}
$script:T4WUninstallLeftoverTarget = $null
$script:T4WUninstallLeftoverScan = $null
$script:T4WUninstallLeftoverRows = @()
$script:T4WUninstallLeftoverSelected = @{}
$script:T4WUninstallLeftoverCandidates = @{}

function Update-T4WUninstallStat {
    if ($script:T4WUninstallTab -eq 'programs') {
        if ($null -eq $script:T4WUninstallProgramsCache) { Set-T4WPageStat '' }
        else { Set-T4WPageStat ([string]@($script:T4WUninstallProgramsCache).Count + ' programs') }
    } elseif ($script:T4WUninstallTab -eq 'apps') {
        if ($null -eq $script:T4WUninstallAppsCache) { Set-T4WPageStat '' }
        else {
            $visible = @($script:T4WUninstallAppsCache | Where-Object { -not [bool]$_.Protected -or [bool](Get-T4WPref -Name 'UninstallShowProtected' -Default $false) })
            Set-T4WPageStat ([string]$visible.Count + ' apps')
        }
    } else {
        if ($null -ne $script:T4WUninstallLeftoverScan) {
            Set-T4WPageStat ([string]@($script:T4WUninstallLeftoverScan.Candidates).Count + ' candidate(s)')
        } else {
            Set-T4WPageStat ''
        }
    }
}

function Set-T4WUninstallTab {
    param([ValidateSet('programs', 'apps', 'leftovers')][string]$Tab)
    $script:T4WUninstallTab = $Tab
    $script:T4WUninstallSuppressTab = $true
    try {
        if ($script:T4WUninstallRefs.ContainsKey('TabPrograms')) { $script:T4WUninstallRefs['TabPrograms'].IsChecked = ($Tab -eq 'programs') }
        if ($script:T4WUninstallRefs.ContainsKey('TabApps')) { $script:T4WUninstallRefs['TabApps'].IsChecked = ($Tab -eq 'apps') }
        if ($script:T4WUninstallRefs.ContainsKey('TabLeftovers')) { $script:T4WUninstallRefs['TabLeftovers'].IsChecked = ($Tab -eq 'leftovers') }
    } finally {
        $script:T4WUninstallSuppressTab = $false
    }

    foreach ($name in @('ProgramsPanel', 'AppsPanel', 'LeftoversPanel')) {
        $panel = $script:T4WUninstallRefs[$name]
        if ($null -ne $panel) { $panel.Visibility = [System.Windows.Visibility]::Collapsed }
    }
    switch ($Tab) {
        'programs' {
            $script:T4WUninstallRefs['ProgramsPanel'].Visibility = [System.Windows.Visibility]::Visible
            if ($null -eq $script:T4WUninstallProgramsCache) { Refresh-T4WUninstallPrograms }
            elseif ($null -ne $script:T4WUninstallProgramsCache) { Set-T4WStatusMessage ([string]@($script:T4WUninstallProgramsCache).Count + ' installed programs.') }
        }
        'apps' {
            $script:T4WUninstallRefs['AppsPanel'].Visibility = [System.Windows.Visibility]::Visible
            if ($null -eq $script:T4WUninstallAppsCache) { Refresh-T4WUninstallApps }
            else {
                Apply-T4WUninstallAppFilter
                Set-T4WStatusMessage ([string]@($script:T4WUninstallAppsCache).Count + ' Windows app packages loaded.')
            }
        }
        'leftovers' {
            $script:T4WUninstallRefs['LeftoversPanel'].Visibility = [System.Windows.Visibility]::Visible
            if ($null -ne $script:T4WUninstallLeftoverScan) {
                Render-T4WUninstallLeftoverScan
                Set-T4WStatusMessage ([string]@($script:T4WUninstallLeftoverScan.Candidates).Count + ' leftover candidate(s).')
            } else {
                Render-T4WUninstallRecent
                Set-T4WStatusMessage 'Choose a recent uninstall to scan for leftovers.'
            }
        }
    }
    Update-T4WUninstallStat
}

function New-T4WUninstallProgramRow {
    param($Program)
    $row = New-Object System.Windows.Controls.Border
    $row.BorderThickness = New-Object System.Windows.Thickness(0, 0, 0, 1)
    $row.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, 'LineBrush')
    $row.Padding = New-Object System.Windows.Thickness(0, 8, 0, 8)

    $grid = New-Object System.Windows.Controls.Grid
    foreach ($width in @('1*', '105', '90', '170')) {
        $column = New-Object System.Windows.Controls.ColumnDefinition
        if ($width.EndsWith('*')) {
            $column.Width = [System.Windows.GridLength]::new([double]$width.TrimEnd('*'), [System.Windows.GridUnitType]::Star)
        } else {
            $column.Width = [System.Windows.GridLength]::new([double]$width, [System.Windows.GridUnitType]::Pixel)
        }
        $grid.ColumnDefinitions.Add($column)
    }

    $body = New-Object System.Windows.Controls.StackPanel
    $body.Margin = New-Object System.Windows.Thickness(0, 0, 14, 0)
    $titleRow = New-Object System.Windows.Controls.WrapPanel
    $titleRow.Orientation = [System.Windows.Controls.Orientation]::Horizontal
    $title = New-Object System.Windows.Controls.TextBlock
    $title.Style = $script:T4WWindow.FindResource('CellTitle')
    $title.Text = [string]$Program.DisplayName
    $title.Margin = New-Object System.Windows.Thickness(0, 0, 8, 0)
    $titleRow.Children.Add($title) | Out-Null
    if ([bool]$Program.RequiresAdmin) { $titleRow.Children.Add((New-T4WBadge -Text 'Admin' -Tone 'accent')) | Out-Null }
    if ([bool]$Program.IsSystemComponent) { $titleRow.Children.Add((New-T4WBadge -Text 'System')) | Out-Null }
    $body.Children.Add($titleRow) | Out-Null
    $publisher = New-Object System.Windows.Controls.TextBlock
    $publisher.Style = $script:T4WWindow.FindResource('CellMeta')
    $publisher.Margin = New-Object System.Windows.Thickness(0, 2, 0, 0)
    $publisher.Text = if ([string]::IsNullOrWhiteSpace([string]$Program.Publisher)) { 'Unknown publisher' } else { [string]$Program.Publisher }
    $body.Children.Add($publisher) | Out-Null
    $grid.Children.Add($body) | Out-Null

    $version = New-Object System.Windows.Controls.TextBlock
    $version.Style = $script:T4WWindow.FindResource('CellData')
    $version.Text = if ([string]::IsNullOrWhiteSpace([string]$Program.Version)) { '--' } else { [string]$Program.Version }
    $version.Margin = New-Object System.Windows.Thickness(0, 0, 10, 0)
    [System.Windows.Controls.Grid]::SetColumn($version, 1)
    $grid.Children.Add($version) | Out-Null

    $size = New-Object System.Windows.Controls.TextBlock
    $size.Style = $script:T4WWindow.FindResource('CellData')
    $size.Text = if ([long]$Program.SizeBytes -gt 0) { Format-T4WBytes -Bytes ([long]$Program.SizeBytes) } else { '--' }
    $size.Margin = New-Object System.Windows.Thickness(0, 0, 10, 0)
    [System.Windows.Controls.Grid]::SetColumn($size, 2)
    $grid.Children.Add($size) | Out-Null

    $actions = New-Object System.Windows.Controls.StackPanel
    $actions.Orientation = [System.Windows.Controls.Orientation]::Horizontal
    $actions.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Right
    $details = New-Object System.Windows.Controls.Button
    $details.Style = $script:T4WWindow.FindResource('TextButton')
    $details.Content = 'Details'
    $details.Tag = [string]$Program.Id
    $details.Margin = New-Object System.Windows.Thickness(0, 0, 8, 0)
    $details.Add_Click({ param($sender, $eventArgs) Show-T4WUninstallProgramDetails -Id ([string]$sender.Tag) })
    $actions.Children.Add($details) | Out-Null
    $uninstall = New-Object System.Windows.Controls.Button
    $uninstall.Style = $script:T4WWindow.FindResource('SecondaryButton')
    $uninstall.Content = 'Uninstall'
    $uninstall.Tag = [string]$Program.Id
    $uninstall.MinWidth = 82
    $uninstall.Padding = New-Object System.Windows.Thickness(10, 5, 10, 5)
    $hasCommand = (-not [string]::IsNullOrWhiteSpace([string]$Program.UninstallString)) -or (-not [string]::IsNullOrWhiteSpace([string]$Program.QuietUninstallString))
    if (-not $hasCommand) {
        $uninstall.IsEnabled = $false
        Set-T4WElementTooltip -Element $uninstall -Text 'This program does not provide an uninstall command.'
    }
    $uninstall.Add_Click({ param($sender, $eventArgs) Invoke-T4WUninstallProgram -Id ([string]$sender.Tag) })
    $actions.Children.Add($uninstall) | Out-Null
    [System.Windows.Controls.Grid]::SetColumn($actions, 3)
    $grid.Children.Add($actions) | Out-Null

    $row.Child = $grid
    $row.Add_MouseEnter({ param($sender, $eventArgs) $sender.Background = $script:T4WWindow.FindResource('HoverBrush') })
    $row.Add_MouseLeave({ param($sender, $eventArgs) $sender.Background = [System.Windows.Media.Brushes]::Transparent })
    Set-T4WElementTooltip -Element $row -Text (([string]$Program.DisplayName + [Environment]::NewLine + [string]$Program.Publisher + [Environment]::NewLine + [string]$Program.UninstallString))

    return [pscustomobject]@{
        Element = $row
        Search  = (([string]$Program.DisplayName + ' ' + [string]$Program.Publisher + ' ' + [string]$Program.Version + ' ' + [string]$Program.InstallLocation).ToLowerInvariant())
    }
}

function Apply-T4WUninstallProgramFilter {
    $filter = [string]$script:T4WUninstallProgramFilter
    foreach ($row in @($script:T4WUninstallProgramRows)) {
        if ([string]::IsNullOrWhiteSpace($filter)) {
            $row.Element.Visibility = [System.Windows.Visibility]::Visible
        } else {
            $row.Element.Visibility = if ($row.Search.IndexOf($filter, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) { [System.Windows.Visibility]::Visible } else { [System.Windows.Visibility]::Collapsed }
        }
    }
}

function Render-T4WUninstallPrograms {
    $panel = $script:T4WUninstallRefs['ProgramList']
    $panel.Children.Clear()
    $script:T4WUninstallProgramRows = @()
    $script:T4WUninstallProgramMap = @{}
    $programs = @($script:T4WUninstallProgramsCache)
    foreach ($program in $programs) {
        $script:T4WUninstallProgramMap[[string]$program.Id] = $program
        $info = New-T4WUninstallProgramRow -Program $program
        $panel.Children.Add($info.Element) | Out-Null
        $script:T4WUninstallProgramRows += $info
    }
    if ($programs.Count -eq 0) {
        $empty = New-Object System.Windows.Controls.TextBlock
        $empty.Style = $script:T4WWindow.FindResource('NoteText')
        $empty.Text = 'No installed programs matched this view.'
        $empty.Margin = New-Object System.Windows.Thickness(0, 8, 0, 8)
        $panel.Children.Add($empty) | Out-Null
    }
    Apply-T4WUninstallProgramFilter
    Update-T4WUninstallStat
}

function Refresh-T4WUninstallPrograms {
    Set-T4WBusy -Busy $true
    Set-T4WStatusMessage 'Reading installed programs...'
    try {
        $includeSystem = [bool](Get-T4WPref -Name 'UninstallShowSystem' -Default $false)
        $script:T4WUninstallProgramsCache = @(Get-T4WInstalledPrograms -IncludeSystem:$includeSystem)
        Render-T4WUninstallPrograms
        Set-T4WStatusMessage ('Installed programs loaded: ' + @($script:T4WUninstallProgramsCache).Count + '.')
    } catch {
        Set-T4WStatusMessage 'Installed programs could not be read.'
        Show-T4WInfo -Title 'Program list failed' -Message $_.Exception.Message -Detail $script:T4WLogFile
    } finally {
        Set-T4WBusy -Busy $false
        Update-T4WUninstallStat
    }
}

function Show-T4WUninstallProgramDetails {
    param([string]$Id)
    if (-not $script:T4WUninstallProgramMap.ContainsKey($Id)) { return }
    $program = $script:T4WUninstallProgramMap[$Id]
    $lines = @(
        ('Publisher: ' + $(if ([string]::IsNullOrWhiteSpace([string]$program.Publisher)) { 'Unknown' } else { $program.Publisher })),
        ('Version: ' + $(if ([string]::IsNullOrWhiteSpace([string]$program.Version)) { 'Unknown' } else { $program.Version })),
        ('Installed size: ' + $(if ([long]$program.SizeBytes -gt 0) { Format-T4WBytes -Bytes ([long]$program.SizeBytes) } else { 'Not reported' })),
        ('Source: ' + $program.Source),
        ('Install location: ' + $(if ([string]::IsNullOrWhiteSpace([string]$program.InstallLocation)) { 'Not reported' } else { $program.InstallLocation })),
        ('Registry: ' + $program.Hive + '\' + $program.RegistryPath),
        '',
        ('Uninstall command: ' + $program.UninstallString)
    )
    Show-T4WInfo -Title $program.DisplayName -Message 'Program details from the Windows uninstall registry.' -Detail ($lines -join [Environment]::NewLine)
}

function Invoke-T4WUninstallProgram {
    param([string]$Id)
    if (-not $script:T4WUninstallProgramMap.ContainsKey($Id)) { return }
    $program = $script:T4WUninstallProgramMap[$Id]
    $command = if (-not [string]::IsNullOrWhiteSpace([string]$program.UninstallString)) { [string]$program.UninstallString } else { [string]$program.QuietUninstallString }
    if ([string]::IsNullOrWhiteSpace($command)) {
        Show-T4WInfo -Title 'No uninstall command' -Message 'This program did not register an uninstall command.'
        return
    }

    $detail = @(
        ('Publisher: ' + $(if ([string]::IsNullOrWhiteSpace([string]$program.Publisher)) { 'Unknown' } else { $program.Publisher })),
        ('Version: ' + $(if ([string]::IsNullOrWhiteSpace([string]$program.Version)) { 'Unknown' } else { $program.Version })),
        ('Command: ' + $command),
        '',
        'This runs the software vendor''s own uninstaller. Tweak4Windows does not delete the program itself. Windows may show a UAC prompt.'
    ) -join [Environment]::NewLine
    $accepted = Show-T4WDialog -Title ('Uninstall ' + $program.DisplayName + '?') `
        -Message 'Windows will start the program''s own uninstaller. Review the command below before continuing.' `
        -Detail $detail -PrimaryText 'Run uninstaller' -SecondaryText 'Cancel'
    if (-not $accepted) { return }

    Set-T4WBusy -Busy $true
    Set-T4WStatusMessage ('Running uninstaller for ' + $program.DisplayName + '...')
    $result = $null
    try {
        $result = Start-T4WProgramUninstall -Program $program
    } catch {
        Set-T4WBusy -Busy $false
        Show-T4WInfo -Title 'Uninstaller could not start' -Message $_.Exception.Message -Detail $script:T4WLogFile
        Set-T4WStatusMessage 'Uninstall failed to start.'
        return
    } finally {
        Set-T4WBusy -Busy $false
    }

    Refresh-T4WUninstallPrograms
    if ([bool]$result.StillInstalled) {
        Show-T4WInfo -Title 'The program still appears installed' -Message ('The uninstaller for ' + $program.DisplayName + ' finished with exit code ' + [string]$result.ExitCode + ', but the program is still listed.') -Detail 'The uninstaller may have been canceled, may need a restart, or may have left its registration behind. Refresh the list after restarting if needed.'
        Set-T4WStatusMessage 'Uninstaller finished, but the program remains listed.'
        return
    }

    Add-T4WRecentUninstall -Program $program
    $rebootNote = if ([int]$result.ExitCode -eq 3010) { [Environment]::NewLine + 'The uninstaller requested a restart to finish.' } else { '' }
    Set-T4WStatusMessage ('Uninstalled ' + $program.DisplayName + '.')
    $scanNow = Show-T4WDialog -Title 'Uninstaller finished' -Message ($program.DisplayName + ' no longer appears in the installed program list. Scan for files it may have left behind?') -Detail ('Only scan after a completed uninstall. Leftovers are quarantined, never deleted immediately, and can be restored from Tools > Quarantine.' + $rebootNote) -PrimaryText 'Scan leftovers' -SecondaryText 'Later'
    if ($scanNow) {
        Start-T4WUninstallLeftoverScan -Target ([pscustomobject]@{
            Name = [string]$program.DisplayName
            Publisher = [string]$program.Publisher
            InstallLocation = [string]$program.InstallLocation
        })
    }
}

function Apply-T4WUninstallAppFilter {
    $showProtected = [bool](Get-T4WPref -Name 'UninstallShowProtected' -Default $false)
    $filter = [string]$script:T4WUninstallAppFilter
    foreach ($rowInfo in @($script:T4WUninstallAppRows)) {
        $entry = $rowInfo.Entry
        $visible = $true
        if ([bool]$entry.Protected -and -not $showProtected) { $visible = $false }
        if ($visible -and -not [string]::IsNullOrWhiteSpace($filter)) {
            $visible = ($rowInfo.Search.IndexOf($filter, [System.StringComparison]::OrdinalIgnoreCase) -ge 0)
        }
        $rowInfo.Element.Visibility = if ($visible) { [System.Windows.Visibility]::Visible } else { [System.Windows.Visibility]::Collapsed }
    }
    Update-T4WUninstallStat
}

function Update-T4WUninstallAppSelection {
    $count = $script:T4WUninstallSelectedApps.Count
    $bytes = 0L
    if ($script:T4WUninstallRefs.ContainsKey('AppSelection')) {
        $script:T4WUninstallRefs['AppSelection'].Text = if ($count -eq 0) { 'No apps selected' } else { ([string]$count + ' app(s) selected') }
    }
    if ($script:T4WUninstallRefs.ContainsKey('RemoveAppsButton')) {
        $script:T4WUninstallRefs['RemoveAppsButton'].IsEnabled = ($count -gt 0)
    }
}

function New-T4WUninstallAppRow {
    param($App)
    $row = New-Object System.Windows.Controls.Border
    $row.BorderThickness = New-Object System.Windows.Thickness(0, 0, 0, 1)
    $row.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, 'LineBrush')
    $row.Padding = New-Object System.Windows.Thickness(0, 8, 0, 8)

    $grid = New-Object System.Windows.Controls.Grid
    $colCheck = New-Object System.Windows.Controls.ColumnDefinition
    $colCheck.Width = [System.Windows.GridLength]::Auto
    $colBody = New-Object System.Windows.Controls.ColumnDefinition
    $colBody.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
    $colMeta = New-Object System.Windows.Controls.ColumnDefinition
    $colMeta.Width = [System.Windows.GridLength]::Auto
    $grid.ColumnDefinitions.Add($colCheck)
    $grid.ColumnDefinitions.Add($colBody)
    $grid.ColumnDefinitions.Add($colMeta)

    $check = New-Object System.Windows.Controls.Primitives.ToggleButton
    $check.Style = $script:T4WWindow.FindResource('SquareCheck')
    $check.Tag = [string]$App.PackageFullName
    $check.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    $check.Margin = New-Object System.Windows.Thickness(0, 0, 12, 0)
    $check.IsChecked = $script:T4WUninstallSelectedApps.ContainsKey([string]$App.PackageFullName)
    $check.IsEnabled = -not ([bool]$App.Protected -or [bool]$App.NonRemovable)
    if (-not $check.IsEnabled) { Set-T4WElementTooltip -Element $check -Text 'This package is protected or marked non-removable by Windows.' }
    [System.Windows.Automation.AutomationProperties]::SetName($check, ('Select ' + [string]$App.FriendlyName))
    $check.Add_Checked({
        param($sender, $eventArgs)
        $key = [string]$sender.Tag
        if ($script:T4WUninstallAppMap.ContainsKey($key)) { $script:T4WUninstallSelectedApps[$key] = $script:T4WUninstallAppMap[$key] }
        Update-T4WUninstallAppSelection
    })
    $check.Add_Unchecked({
        param($sender, $eventArgs)
        $key = [string]$sender.Tag
        [void]$script:T4WUninstallSelectedApps.Remove($key)
        Update-T4WUninstallAppSelection
    })
    $script:T4WUninstallAppCheckboxes[[string]$App.PackageFullName] = $check
    $grid.Children.Add($check) | Out-Null

    $body = New-Object System.Windows.Controls.StackPanel
    $titleRow = New-Object System.Windows.Controls.WrapPanel
    $titleRow.Orientation = [System.Windows.Controls.Orientation]::Horizontal
    $title = New-Object System.Windows.Controls.TextBlock
    $title.Style = $script:T4WWindow.FindResource('CellTitle')
    $title.Text = [string]$App.FriendlyName
    $title.Margin = New-Object System.Windows.Thickness(0, 0, 8, 0)
    $titleRow.Children.Add($title) | Out-Null
    if ([bool]$App.Suggested) { $titleRow.Children.Add((New-T4WBadge -Text 'Suggested')) | Out-Null }
    if ([bool]$App.Protected) { $titleRow.Children.Add((New-T4WBadge -Text 'Protected' -Tone 'danger')) | Out-Null }
    $body.Children.Add($titleRow) | Out-Null
    $meta = New-Object System.Windows.Controls.TextBlock
    $meta.Style = $script:T4WWindow.FindResource('CellMeta')
    $meta.Margin = New-Object System.Windows.Thickness(0, 2, 0, 0)
    $meta.Text = ([string]$App.Name + ' - ' + [string]$App.Version)
    $body.Children.Add($meta) | Out-Null
    [System.Windows.Controls.Grid]::SetColumn($body, 1)
    $grid.Children.Add($body) | Out-Null

    $signature = New-Object System.Windows.Controls.TextBlock
    $signature.Style = $script:T4WWindow.FindResource('CellData')
    $signature.Text = [string]$App.SignatureKind
    $signature.Margin = New-Object System.Windows.Thickness(14, 0, 0, 0)
    [System.Windows.Controls.Grid]::SetColumn($signature, 2)
    $grid.Children.Add($signature) | Out-Null

    $row.Child = $grid
    return [pscustomobject]@{
        Element = $row
        Entry   = $App
        Search  = (([string]$App.FriendlyName + ' ' + [string]$App.Name + ' ' + [string]$App.Publisher + ' ' + [string]$App.Version).ToLowerInvariant())
    }
}

function Render-T4WUninstallApps {
    $panel = $script:T4WUninstallRefs['AppList']
    $panel.Children.Clear()
    $script:T4WUninstallAppRows = @()
    $script:T4WUninstallAppMap = @{}
    $script:T4WUninstallAppCheckboxes = @{}
    foreach ($app in @($script:T4WUninstallAppsCache)) {
        $script:T4WUninstallAppMap[[string]$app.PackageFullName] = $app
        $rowInfo = New-T4WUninstallAppRow -App $app
        $panel.Children.Add($rowInfo.Element) | Out-Null
        $script:T4WUninstallAppRows += $rowInfo
    }
    Apply-T4WUninstallAppFilter
    Update-T4WUninstallAppSelection
}

function Refresh-T4WUninstallApps {
    Set-T4WBusy -Busy $true
    Set-T4WStatusMessage 'Reading Windows app packages...'
    try {
        $script:T4WUninstallSelectedApps = @{}
        $script:T4WUninstallAppsCache = @(Get-T4WStoreApps -IncludeProtected)
        Render-T4WUninstallApps
        $visibleApps = @($script:T4WUninstallAppsCache | Where-Object { -not [bool]$_.Protected }).Count
        Set-T4WStatusMessage ('Windows app packages loaded: ' + @($script:T4WUninstallAppsCache).Count + ' (' + $visibleApps + ' visible with current filters).')
    } catch {
        Set-T4WStatusMessage 'Windows app packages could not be read.'
        Show-T4WInfo -Title 'Windows apps failed' -Message $_.Exception.Message -Detail $script:T4WLogFile
    } finally {
        Set-T4WBusy -Busy $false
        Update-T4WUninstallStat
    }
}

function Select-T4WUninstallSuggestedApps {
    foreach ($app in @($script:T4WUninstallAppsCache)) {
        if (-not [bool]$app.Suggested -or [bool]$app.Protected -or [bool]$app.NonRemovable) { continue }
        $key = [string]$app.PackageFullName
        if ($script:T4WUninstallAppCheckboxes.ContainsKey($key)) {
            $check = $script:T4WUninstallAppCheckboxes[$key]
            if (-not [bool]$check.IsChecked) { $check.IsChecked = $true }
        }
    }
    Update-T4WUninstallAppSelection
}

function Remove-T4WUninstallSelectedAppsUI {
    $selected = @($script:T4WUninstallSelectedApps.Values)
    if ($selected.Count -eq 0) {
        Show-T4WInfo -Title 'No apps selected' -Message 'Select at least one Windows app to remove.'
        return
    }
    $provisioned = $false
    if ($script:T4WUninstallRefs.ContainsKey('ProvisioningCheck') -and $null -ne $script:T4WUninstallRefs['ProvisioningCheck']) {
        $provisioned = [bool]$script:T4WUninstallRefs['ProvisioningCheck'].IsChecked
    }
    if ($provisioned -and -not $script:T4WIsAdmin) {
        Show-T4WInfo -Title 'Administrator rights required' -Message 'Removing provisioned copies for new accounts requires an elevated Tweak4Windows.'
        return
    }

    $names = @($selected | ForEach-Object { [string]$_.FriendlyName })
    $nameText = ($names -join ', ')
    if ($nameText.Length -gt 420) { $nameText = $nameText.Substring(0, 417) + '...' }
    $detail = @(
        ('Packages: ' + $nameText),
        '',
        'Removal applies to the current Windows account. Some Windows features, integrations, or game services may stop working.',
        'Most apps can be reinstalled from Microsoft Store, but their local data may not return.',
        $(if ($provisioned) { 'Provisioned copies will also be removed for new accounts. This is system-wide.' } else { 'Provisioned copies for new accounts are not changed.' })
    ) -join [Environment]::NewLine

    $accepted = Show-T4WDialog -Title ('Remove ' + $selected.Count + ' Windows app(s)?') `
        -Message 'This removes the selected Windows app packages for your account. It is not handled by Tweak4Windows rollback.' `
        -Detail $detail -PrimaryText 'Remove apps' -SecondaryText 'Cancel' -Danger -RequireAcknowledge `
        -AcknowledgeText 'I understand some Windows features may stop working, and these apps must be reinstalled from Microsoft Store.'
    if (-not $accepted) { return }

    Set-T4WBusy -Busy $true
    Set-T4WStatusMessage 'Removing selected Windows apps...'
    try {
        $result = Remove-T4WStoreApps -Apps $selected -RemoveProvisioned:$provisioned
        Refresh-T4WUninstallApps

        $resultLines = @()
        if (@($result.Removed).Count -gt 0) { $resultLines += ('Removed: ' + (@($result.Removed | ForEach-Object { $_.Name }) -join ', ')) }
        if ([int]$result.ProvisionedRemoved -gt 0) { $resultLines += ('Provisioned copies removed: ' + $result.ProvisionedRemoved) }
        if (@($result.Failed).Count -gt 0) {
            foreach ($failure in @($result.Failed)) { $resultLines += ('Failed: ' + $failure.Name + ' - ' + $failure.Error) }
        }
        if (@($result.ProvisionedFailed).Count -gt 0) {
            foreach ($failure in @($result.ProvisionedFailed)) { $resultLines += ('Provisioned failed: ' + $failure.Name + ' - ' + $failure.Error) }
        }
        Set-T4WStatusMessage ('Windows app removal finished: ' + @($result.Removed).Count + ' removed.')
        Show-T4WInfo -Title 'Windows app removal finished' -Message (@($result.Removed).Count.ToString() + ' package(s) removed; ' + @($result.Failed).Count + ' failed.') -Detail ($resultLines -join [Environment]::NewLine)

        $removedAppObjects = @($result.Removed | ForEach-Object {
            [pscustomobject]@{ FriendlyName = $_.Name; PackageFamilyName = $_.PackageFamilyName }
        })
        $dataCandidates = @(Get-T4WStoreAppDataCandidates -Apps $removedAppObjects)
        if ($dataCandidates.Count -gt 0) {
            $total = 0L
            foreach ($candidate in $dataCandidates) { $total += [long]$candidate.SizeBytes }
            $quarantine = Show-T4WDialog -Title 'Windows app data remains' -Message ('Removed packages left ' + $dataCandidates.Count + ' data folder(s), ' + (Format-T4WBytes -Bytes $total) + '.') -Detail 'Move this package data into quarantine? It can be restored from Tools > Quarantine.' -PrimaryText 'Quarantine data' -SecondaryText 'Keep'
            if ($quarantine) {
                $batch = New-T4WQuarantineBatch -Source 'Windows app data' -Entries $dataCandidates
                if ([int]$batch.Moved -gt 0) {
                    Set-T4WStatusMessage ('Quarantined Windows app data: ' + (Format-T4WBytes -Bytes ([long]$batch.Bytes)) + '.')
                    Show-T4WInfo -Title 'Package data quarantined' -Message ('Moved ' + $batch.Moved + ' folder(s), ' + (Format-T4WBytes -Bytes ([long]$batch.Bytes)) + '.') -Detail 'Restore it from Tools > Quarantine.'
                } else {
                    Show-T4WInfo -Title 'Package data not moved' -Message 'The package data could not be moved into quarantine.' -Detail $script:T4WLogFile
                }
            }
        }
    } catch {
        Show-T4WInfo -Title 'Windows app removal failed' -Message $_.Exception.Message -Detail $script:T4WLogFile
    } finally {
        Set-T4WBusy -Busy $false
        Update-T4WUninstallAppSelection
    }
}

function Render-T4WUninstallRecent {
    $panel = $script:T4WUninstallRefs['RecentList']
    if ($null -eq $panel) { return }
    if ($script:T4WUninstallRefs.ContainsKey('RecentPanel')) { $script:T4WUninstallRefs['RecentPanel'].Visibility = [System.Windows.Visibility]::Visible }
    if ($script:T4WUninstallRefs.ContainsKey('ScanPanel')) { $script:T4WUninstallRefs['ScanPanel'].Visibility = [System.Windows.Visibility]::Collapsed }
    $panel.Children.Clear()
    $script:T4WUninstallRecentMap = @{}
    $recent = @(Get-T4WRecentUninstalls)
    if ($recent.Count -eq 0) {
        $note = New-Object System.Windows.Controls.TextBlock
        $note.Style = $script:T4WWindow.FindResource('NoteText')
        $note.Text = 'No recent uninstalls yet. Uninstall a program from the Programs tab; Tweak4Windows will then offer a leftover scan and keep a short history here.'
        $panel.Children.Add($note) | Out-Null
        return
    }
    $index = 0
    foreach ($record in $recent) {
        $row = New-Object System.Windows.Controls.Border
        $row.BorderThickness = New-Object System.Windows.Thickness(0, 0, 0, 1)
        $row.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, 'LineBrush')
        $row.Padding = New-Object System.Windows.Thickness(0, 9, 0, 9)
        $grid = New-Object System.Windows.Controls.Grid
        $colText = New-Object System.Windows.Controls.ColumnDefinition
        $colText.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
        $colButton = New-Object System.Windows.Controls.ColumnDefinition
        $colButton.Width = [System.Windows.GridLength]::Auto
        $grid.ColumnDefinitions.Add($colText)
        $grid.ColumnDefinitions.Add($colButton)

        $stack = New-Object System.Windows.Controls.StackPanel
        $title = New-Object System.Windows.Controls.TextBlock
        $title.Style = $script:T4WWindow.FindResource('CellTitle')
        $title.Text = [string]$record.Name
        $stack.Children.Add($title) | Out-Null
        $meta = New-Object System.Windows.Controls.TextBlock
        $meta.Style = $script:T4WWindow.FindResource('CellMeta')
        $meta.Margin = New-Object System.Windows.Thickness(0, 2, 0, 0)
        $when = [string]$record.When
        try { $when = ([datetime]::Parse($when)).ToString('MMM d, HH:mm') } catch { }
        $meta.Text = (($(if ([string]::IsNullOrWhiteSpace([string]$record.Publisher)) { 'Unknown publisher' } else { $record.Publisher })) + ' - uninstalled ' + $when)
        $stack.Children.Add($meta) | Out-Null
        $grid.Children.Add($stack) | Out-Null

        $button = New-Object System.Windows.Controls.Button
        $button.Style = $script:T4WWindow.FindResource('TextButton')
        $button.Content = 'Scan leftovers'
        $button.Tag = $record
        $button.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
        $button.Add_Click({ param($sender, $eventArgs) Start-T4WUninstallLeftoverScan -Target $sender.Tag })
        [System.Windows.Controls.Grid]::SetColumn($button, 1)
        $grid.Children.Add($button) | Out-Null
        $row.Child = $grid
        $panel.Children.Add($row) | Out-Null
        $index++
    }
}

function Update-T4WUninstallLeftoverSelection {
    $count = $script:T4WUninstallLeftoverSelected.Count
    $bytes = 0L
    foreach ($id in $script:T4WUninstallLeftoverSelected.Keys) {
        if ($script:T4WUninstallLeftoverCandidates.ContainsKey($id)) {
            $bytes += [long]$script:T4WUninstallLeftoverCandidates[$id].SizeBytes
        }
    }
    if ($script:T4WUninstallRefs.ContainsKey('LeftoverSelection')) {
        $script:T4WUninstallRefs['LeftoverSelection'].Text = if ($count -eq 0) { 'No items selected' } else { ([string]$count + ' item(s), ' + (Format-T4WBytes -Bytes $bytes)) }
    }
    if ($script:T4WUninstallRefs.ContainsKey('QuarantineButton')) {
        $script:T4WUninstallRefs['QuarantineButton'].IsEnabled = ($count -gt 0)
    }
}

function Render-T4WUninstallLeftoverScan {
    $scanPanel = $script:T4WUninstallRefs['ScanPanel']
    $recentPanel = $script:T4WUninstallRefs['RecentPanel']
    if ($null -eq $scanPanel -or $null -eq $script:T4WUninstallLeftoverTarget) { return }
    $recentPanel.Visibility = [System.Windows.Visibility]::Collapsed
    $scanPanel.Visibility = [System.Windows.Visibility]::Visible

    $target = $script:T4WUninstallLeftoverTarget
    $script:T4WUninstallRefs['TargetTitle'].Text = ('Leftover scan: ' + [string]$target.Name)
    if ($null -eq $script:T4WUninstallLeftoverScan) {
        $script:T4WUninstallRefs['ScanSummary'].Text = 'Scanning...'
        $script:T4WUninstallRefs['CandidateList'].Children.Clear()
        return
    }
    $candidates = @($script:T4WUninstallLeftoverScan.Candidates)
    $script:T4WUninstallRefs['ScanSummary'].Text = if ($candidates.Count -eq 0) { 'No leftover folders or shortcuts matched this product.' } else { ([string]$candidates.Count + ' candidate(s). High-confidence matches are selected; review before quarantining.') }
    $candidatePanel = $script:T4WUninstallRefs['CandidateList']
    $candidatePanel.Children.Clear()
    $script:T4WUninstallLeftoverRows = @()
    $script:T4WUninstallLeftoverCandidates = @{}
    $script:T4WUninstallLeftoverSelected = @{}

    foreach ($candidate in $candidates) {
        $id = Get-T4WLeftoverCandidateId -Candidate $candidate
        $script:T4WUninstallLeftoverCandidates[$id] = $candidate
        $row = New-Object System.Windows.Controls.Border
        $row.BorderThickness = New-Object System.Windows.Thickness(0, 0, 0, 1)
        $row.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, 'LineBrush')
        $row.Padding = New-Object System.Windows.Thickness(0, 9, 0, 9)

        $grid = New-Object System.Windows.Controls.Grid
        $colCheck = New-Object System.Windows.Controls.ColumnDefinition
        $colCheck.Width = [System.Windows.GridLength]::Auto
        $colBody = New-Object System.Windows.Controls.ColumnDefinition
        $colBody.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
        $colSize = New-Object System.Windows.Controls.ColumnDefinition
        $colSize.Width = [System.Windows.GridLength]::Auto
        $grid.ColumnDefinitions.Add($colCheck)
        $grid.ColumnDefinitions.Add($colBody)
        $grid.ColumnDefinitions.Add($colSize)

        $check = New-Object System.Windows.Controls.Primitives.ToggleButton
        $check.Style = $script:T4WWindow.FindResource('SquareCheck')
        $check.Tag = $id
        $check.VerticalAlignment = [System.Windows.VerticalAlignment]::Top
        $check.Margin = New-Object System.Windows.Thickness(0, 2, 12, 0)
        $allowed = (-not [bool]$candidate.AdminOnly) -or $script:T4WIsAdmin
        $defaultSelected = ([string]$candidate.Confidence -eq 'High') -and $allowed
        $check.IsChecked = $defaultSelected
        $check.IsEnabled = $allowed
        if (-not $allowed) { Set-T4WElementTooltip -Element $check -Text 'This location needs administrator rights. Restart elevated to select it.' }
        [System.Windows.Automation.AutomationProperties]::SetName($check, ('Select leftover ' + [string]$candidate.Path))
        $check.Add_Checked({
            param($sender, $eventArgs)
            $key = [string]$sender.Tag
            if ($script:T4WUninstallLeftoverCandidates.ContainsKey($key)) { $script:T4WUninstallLeftoverSelected[$key] = $script:T4WUninstallLeftoverCandidates[$key] }
            Update-T4WUninstallLeftoverSelection
        })
        $check.Add_Unchecked({
            param($sender, $eventArgs)
            [void]$script:T4WUninstallLeftoverSelected.Remove([string]$sender.Tag)
            Update-T4WUninstallLeftoverSelection
        })
        $grid.Children.Add($check) | Out-Null
        if ($defaultSelected) { $script:T4WUninstallLeftoverSelected[$id] = $candidate }

        $body = New-Object System.Windows.Controls.StackPanel
        $pathLeaf = [System.IO.Path]::GetFileName(([string]$candidate.Path).TrimEnd('\'))
        $titleRow = New-Object System.Windows.Controls.WrapPanel
        $titleRow.Orientation = [System.Windows.Controls.Orientation]::Horizontal
        $title = New-Object System.Windows.Controls.TextBlock
        $title.Style = $script:T4WWindow.FindResource('CellTitle')
        $title.Text = $pathLeaf
        $title.Margin = New-Object System.Windows.Thickness(0, 0, 8, 0)
        $titleRow.Children.Add($title) | Out-Null
        $confidenceTone = if ([string]$candidate.Confidence -eq 'High') { 'accent' } else { 'muted' }
        $titleRow.Children.Add((New-T4WBadge -Text ([string]$candidate.Confidence + ' match') -Tone $confidenceTone)) | Out-Null
        if ([bool]$candidate.AdminOnly) { $titleRow.Children.Add((New-T4WBadge -Text 'Admin' -Tone 'accent')) | Out-Null }
        $body.Children.Add($titleRow) | Out-Null
        $path = New-Object System.Windows.Controls.TextBlock
        $path.Style = $script:T4WWindow.FindResource('CellData')
        $path.Margin = New-Object System.Windows.Thickness(0, 2, 0, 0)
        $path.Text = [string]$candidate.Path
        $body.Children.Add($path) | Out-Null
        $reason = New-Object System.Windows.Controls.TextBlock
        $reason.Style = $script:T4WWindow.FindResource('CellMeta')
        $reason.Margin = New-Object System.Windows.Thickness(0, 2, 0, 0)
        $reason.Text = [string]$candidate.Reason
        $body.Children.Add($reason) | Out-Null
        [System.Windows.Controls.Grid]::SetColumn($body, 1)
        $grid.Children.Add($body) | Out-Null

        $size = New-Object System.Windows.Controls.TextBlock
        $size.Style = $script:T4WWindow.FindResource('CellData')
        $size.Text = Format-T4WBytes -Bytes ([long]$candidate.SizeBytes)
        $size.Margin = New-Object System.Windows.Thickness(16, 0, 0, 0)
        [System.Windows.Controls.Grid]::SetColumn($size, 2)
        $grid.Children.Add($size) | Out-Null
        $row.Child = $grid
        $candidatePanel.Children.Add($row) | Out-Null
    }
    if ($candidates.Count -eq 0) {
        $empty = New-Object System.Windows.Controls.TextBlock
        $empty.Style = $script:T4WWindow.FindResource('NoteText')
        $empty.Text = 'No matching folders or Start menu shortcuts were found outside protected locations.'
        $candidatePanel.Children.Add($empty) | Out-Null
    }
    Update-T4WUninstallLeftoverSelection
    Update-T4WUninstallStat
}

function Start-T4WUninstallLeftoverScan {
    param($Target)
    if ($null -eq $Target) { return }
    $script:T4WUninstallLeftoverTarget = [pscustomobject]@{
        Name = [string]$Target.Name
        Publisher = [string]$Target.Publisher
        InstallLocation = [string]$Target.InstallLocation
    }
    $script:T4WUninstallLeftoverScan = $null
    Set-T4WUninstallTab -Tab 'leftovers'
    Render-T4WUninstallLeftoverScan
    Set-T4WBusy -Busy $true
    Set-T4WStatusMessage ('Scanning leftovers for ' + $Target.Name + '...')
    try {
        $script:T4WUninstallLeftoverScan = Find-T4WLeftoverCandidates -DisplayName ([string]$Target.Name) -Publisher ([string]$Target.Publisher) -InstallLocation ([string]$Target.InstallLocation)
        Render-T4WUninstallLeftoverScan
        Set-T4WStatusMessage ('Leftover scan found ' + @($script:T4WUninstallLeftoverScan.Candidates).Count + ' candidate(s).')
    } catch {
        Set-T4WStatusMessage 'Leftover scan failed.'
        Show-T4WInfo -Title 'Leftover scan failed' -Message $_.Exception.Message -Detail $script:T4WLogFile
    } finally {
        Set-T4WBusy -Busy $false
    }
}

function Invoke-T4WQuarantineLeftoversUI {
    $selected = @($script:T4WUninstallLeftoverSelected.Values)
    if ($selected.Count -eq 0) {
        Show-T4WInfo -Title 'No leftovers selected' -Message 'Select at least one leftover item to quarantine.'
        return
    }
    $bytes = 0L
    foreach ($candidate in $selected) { $bytes += [long]$candidate.SizeBytes }
    $accepted = Show-T4WConfirm -Title 'Quarantine selected leftovers?' -Message ('Move ' + $selected.Count + ' item(s), ' + (Format-T4WBytes -Bytes $bytes) + ', into the Tweak4Windows quarantine?') -Detail 'Nothing is permanently deleted. Restore the items from Tools > Quarantine. Program Files and ProgramData items need an elevated app.' -PrimaryText 'Quarantine'
    if (-not $accepted) { return }
    Set-T4WBusy -Busy $true
    try {
        $source = if ($null -ne $script:T4WUninstallLeftoverTarget) { 'Leftovers: ' + [string]$script:T4WUninstallLeftoverTarget.Name } else { 'Leftovers' }
        $batch = New-T4WQuarantineBatch -Source $source -Entries $selected
        if ([int]$batch.Moved -gt 0) {
            Set-T4WStatusMessage ('Quarantined ' + $batch.Moved + ' item(s), ' + (Format-T4WBytes -Bytes ([long]$batch.Bytes)) + '.')
            $detailParts = @('Restore from Tools > Quarantine at any time.')
            if (@($batch.Failed).Count -gt 0) {
                foreach ($failure in @($batch.Failed | Select-Object -First 5)) { $detailParts += ('Failed: ' + $failure.Path + ' - ' + $failure.Error) }
            }
            if (@($batch.Rejected).Count -gt 0) { $detailParts += ('Skipped unsafe locations: ' + @($batch.Rejected).Count) }
            Show-T4WInfo -Title 'Leftovers quarantined' -Message ('Moved ' + $batch.Moved + ' item(s), ' + (Format-T4WBytes -Bytes ([long]$batch.Bytes)) + '.') -Detail ($detailParts -join [Environment]::NewLine)
        } else {
            Show-T4WInfo -Title 'Nothing was moved' -Message 'The selected items could not be moved into quarantine.' -Detail $script:T4WLogFile
        }
        Start-T4WUninstallLeftoverScan -Target $script:T4WUninstallLeftoverTarget
    } catch {
        Show-T4WInfo -Title 'Quarantine failed' -Message $_.Exception.Message -Detail $script:T4WLogFile
    } finally {
        Set-T4WBusy -Busy $false
    }
}

function Clear-T4WUninstallLeftoverScan {
    $script:T4WUninstallLeftoverTarget = $null
    $script:T4WUninstallLeftoverScan = $null
    if ($script:T4WUninstallRefs.ContainsKey('ScanPanel')) { $script:T4WUninstallRefs['ScanPanel'].Visibility = [System.Windows.Visibility]::Collapsed }
    if ($script:T4WUninstallRefs.ContainsKey('RecentPanel')) { $script:T4WUninstallRefs['RecentPanel'].Visibility = [System.Windows.Visibility]::Visible }
    Render-T4WUninstallRecent
    Update-T4WUninstallStat
}

function Initialize-T4WUninstallPage {
    if ($script:T4WUninstallPageBuilt) { return }
    $panel = $script:T4WWindow.FindName('UninstallPanel')
    if ($null -eq $panel) { return }
    $panel.Children.Clear()
    $script:T4WUninstallRefs = @{}

    if (-not $script:T4WIsAdmin) {
        $panel.Children.Add((New-T4WAdminNotice -Text 'Cleaning Program Files leftovers and removing provisioned Windows apps needs administrator rights. Uninstallers may still show their own UAC prompt.')) | Out-Null
    }

    $tabs = New-Object System.Windows.Controls.StackPanel
    $tabs.Orientation = [System.Windows.Controls.Orientation]::Horizontal
    $tabs.Margin = New-Object System.Windows.Thickness(0, 0, 0, 16)
    $tabPrograms = New-Object System.Windows.Controls.RadioButton
    $tabPrograms.Style = $script:T4WWindow.FindResource('TabRadio')
    $tabPrograms.Content = 'Programs'
    $tabPrograms.GroupName = 'T4WUninstallTab'
    $tabPrograms.IsChecked = ($script:T4WUninstallTab -eq 'programs')
    $tabPrograms.Tag = 'programs'
    $tabPrograms.Add_Checked({ param($sender, $eventArgs) if (-not $script:T4WUninstallSuppressTab) { Set-T4WUninstallTab -Tab 'programs' } })
    $tabs.Children.Add($tabPrograms) | Out-Null

    $tabApps = New-Object System.Windows.Controls.RadioButton
    $tabApps.Style = $script:T4WWindow.FindResource('TabRadio')
    $tabApps.Content = 'Windows apps'
    $tabApps.GroupName = 'T4WUninstallTab'
    $tabApps.IsChecked = ($script:T4WUninstallTab -eq 'apps')
    $tabApps.Tag = 'apps'
    $tabApps.Add_Checked({ param($sender, $eventArgs) if (-not $script:T4WUninstallSuppressTab) { Set-T4WUninstallTab -Tab 'apps' } })
    $tabs.Children.Add($tabApps) | Out-Null

    $tabLeftovers = New-Object System.Windows.Controls.RadioButton
    $tabLeftovers.Style = $script:T4WWindow.FindResource('TabRadio')
    $tabLeftovers.Content = 'Leftovers'
    $tabLeftovers.GroupName = 'T4WUninstallTab'
    $tabLeftovers.IsChecked = ($script:T4WUninstallTab -eq 'leftovers')
    $tabLeftovers.Tag = 'leftovers'
    $tabLeftovers.Add_Checked({ param($sender, $eventArgs) if (-not $script:T4WUninstallSuppressTab) { Set-T4WUninstallTab -Tab 'leftovers' } })
    $tabs.Children.Add($tabLeftovers) | Out-Null
    $panel.Children.Add($tabs) | Out-Null
    $script:T4WUninstallRefs['TabPrograms'] = $tabPrograms
    $script:T4WUninstallRefs['TabApps'] = $tabApps
    $script:T4WUninstallRefs['TabLeftovers'] = $tabLeftovers

    # Programs tab
    $programsPanel = New-Object System.Windows.Controls.StackPanel
    $programToolbar = New-Object System.Windows.Controls.Grid
    $programToolbar.Margin = New-Object System.Windows.Thickness(0, 0, 0, 10)
    $colPToolbarLeft = New-Object System.Windows.Controls.ColumnDefinition
    $colPToolbarLeft.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
    $colPToolbarRight = New-Object System.Windows.Controls.ColumnDefinition
    $colPToolbarRight.Width = [System.Windows.GridLength]::Auto
    $programToolbar.ColumnDefinitions.Add($colPToolbarLeft)
    $programToolbar.ColumnDefinitions.Add($colPToolbarRight)
    $programSearch = New-T4WPageSearchBox -Placeholder 'Search installed programs...' -Width 300
    $programSearch.Box.Add_TextChanged({
        param($sender, $eventArgs)
        $script:T4WUninstallProgramFilter = $sender.Text.Trim()
        Apply-T4WUninstallProgramFilter
    })
    $programToolbar.Children.Add($programSearch.Container) | Out-Null

    $programActions = New-Object System.Windows.Controls.StackPanel
    $programActions.Orientation = [System.Windows.Controls.Orientation]::Horizontal
    $programActions.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    $showSystem = New-Object System.Windows.Controls.Primitives.ToggleButton
    $showSystem.Style = $script:T4WWindow.FindResource('SquareCheck')
    $showSystem.IsChecked = [bool](Get-T4WPref -Name 'UninstallShowSystem' -Default $false)
    $showSystem.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    [System.Windows.Automation.AutomationProperties]::SetName($showSystem, 'Show updates and system components')
    $showSystem.Add_Checked({ Set-T4WPref -Name 'UninstallShowSystem' -Value $true; [void](Save-T4WState); Refresh-T4WUninstallPrograms })
    $showSystem.Add_Unchecked({ Set-T4WPref -Name 'UninstallShowSystem' -Value $false; [void](Save-T4WState); Refresh-T4WUninstallPrograms })
    $programActions.Children.Add($showSystem) | Out-Null
    $showSystemLabel = New-Object System.Windows.Controls.TextBlock
    $showSystemLabel.Style = $script:T4WWindow.FindResource('NoteText')
    $showSystemLabel.Text = 'Updates and system components'
    $showSystemLabel.Margin = New-Object System.Windows.Thickness(8, 0, 12, 0)
    $showSystemLabel.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    $programActions.Children.Add($showSystemLabel) | Out-Null
    $programRefresh = New-Object System.Windows.Controls.Button
    $programRefresh.Style = $script:T4WWindow.FindResource('SecondaryButton')
    $programRefresh.Content = 'Refresh'
    $programRefresh.MinWidth = 88
    $programRefresh.Padding = New-Object System.Windows.Thickness(10, 5, 10, 5)
    $programRefresh.Add_Click({ Refresh-T4WUninstallPrograms })
    $programActions.Children.Add($programRefresh) | Out-Null
    [System.Windows.Controls.Grid]::SetColumn($programActions, 1)
    $programToolbar.Children.Add($programActions) | Out-Null
    $programsPanel.Children.Add($programToolbar) | Out-Null

    $tableHeader = New-Object System.Windows.Controls.Grid
    $tableHeader.Margin = New-Object System.Windows.Thickness(0, 0, 0, 2)
    foreach ($width in @('1*', '105', '90', '170')) {
        $column = New-Object System.Windows.Controls.ColumnDefinition
        if ($width.EndsWith('*')) { $column.Width = [System.Windows.GridLength]::new([double]$width.TrimEnd('*'), [System.Windows.GridUnitType]::Star) }
        else { $column.Width = [System.Windows.GridLength]::new([double]$width, [System.Windows.GridUnitType]::Pixel) }
        $tableHeader.ColumnDefinitions.Add($column)
    }
    foreach ($headerInfo in @(
        @{ Text = 'Program'; Column = 0 },
        @{ Text = 'Version'; Column = 1 },
        @{ Text = 'Size'; Column = 2 },
        @{ Text = ''; Column = 3 }
    )) {
        $header = New-Object System.Windows.Controls.TextBlock
        $header.Style = $script:T4WWindow.FindResource('TableHeader')
        $header.Text = $headerInfo.Text
        $header.Margin = New-Object System.Windows.Thickness(0, 0, 0, 7)
        [System.Windows.Controls.Grid]::SetColumn($header, [int]$headerInfo.Column)
        $tableHeader.Children.Add($header) | Out-Null
    }
    $programsPanel.Children.Add($tableHeader) | Out-Null
    $programList = New-Object System.Windows.Controls.StackPanel
    $programsPanel.Children.Add($programList) | Out-Null
    $programsPanel.Visibility = [System.Windows.Visibility]::Collapsed
    $panel.Children.Add($programsPanel) | Out-Null
    $script:T4WUninstallRefs['ProgramsPanel'] = $programsPanel
    $script:T4WUninstallRefs['ProgramList'] = $programList

    # Windows apps tab
    $appsPanel = New-Object System.Windows.Controls.StackPanel
    $appsToolbar = New-Object System.Windows.Controls.Grid
    $appsToolbar.Margin = New-Object System.Windows.Thickness(0, 0, 0, 8)
    $colAToolbarLeft = New-Object System.Windows.Controls.ColumnDefinition
    $colAToolbarLeft.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
    $colAToolbarRight = New-Object System.Windows.Controls.ColumnDefinition
    $colAToolbarRight.Width = [System.Windows.GridLength]::Auto
    $appsToolbar.ColumnDefinitions.Add($colAToolbarLeft)
    $appsToolbar.ColumnDefinitions.Add($colAToolbarRight)
    $appSearch = New-T4WPageSearchBox -Placeholder 'Search Windows apps...' -Width 300
    $appSearch.Box.Add_TextChanged({
        param($sender, $eventArgs)
        $script:T4WUninstallAppFilter = $sender.Text.Trim()
        Apply-T4WUninstallAppFilter
    })
    $appsToolbar.Children.Add($appSearch.Container) | Out-Null

    $appActions = New-Object System.Windows.Controls.StackPanel
    $appActions.Orientation = [System.Windows.Controls.Orientation]::Horizontal
    $appActions.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    $showProtected = New-Object System.Windows.Controls.Primitives.ToggleButton
    $showProtected.Style = $script:T4WWindow.FindResource('SquareCheck')
    $showProtected.IsChecked = [bool](Get-T4WPref -Name 'UninstallShowProtected' -Default $false)
    $showProtected.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    [System.Windows.Automation.AutomationProperties]::SetName($showProtected, 'Show protected packages')
    $showProtected.Add_Checked({ Set-T4WPref -Name 'UninstallShowProtected' -Value $true; [void](Save-T4WState); Apply-T4WUninstallAppFilter })
    $showProtected.Add_Unchecked({ Set-T4WPref -Name 'UninstallShowProtected' -Value $false; [void](Save-T4WState); Apply-T4WUninstallAppFilter })
    $appActions.Children.Add($showProtected) | Out-Null
    $protectedLabel = New-Object System.Windows.Controls.TextBlock
    $protectedLabel.Style = $script:T4WWindow.FindResource('NoteText')
    $protectedLabel.Text = 'Show protected'
    $protectedLabel.Margin = New-Object System.Windows.Thickness(8, 0, 12, 0)
    $protectedLabel.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    $appActions.Children.Add($protectedLabel) | Out-Null
    $suggestedButton = New-Object System.Windows.Controls.Button
    $suggestedButton.Style = $script:T4WWindow.FindResource('TextButton')
    $suggestedButton.Content = 'Select suggested'
    $suggestedButton.Margin = New-Object System.Windows.Thickness(0, 0, 10, 0)
    $suggestedButton.Add_Click({ Select-T4WUninstallSuggestedApps })
    $appActions.Children.Add($suggestedButton) | Out-Null
    $appRefresh = New-Object System.Windows.Controls.Button
    $appRefresh.Style = $script:T4WWindow.FindResource('SecondaryButton')
    $appRefresh.Content = 'Refresh'
    $appRefresh.MinWidth = 88
    $appRefresh.Padding = New-Object System.Windows.Thickness(10, 5, 10, 5)
    $appRefresh.Add_Click({ Refresh-T4WUninstallApps })
    $appActions.Children.Add($appRefresh) | Out-Null
    [System.Windows.Controls.Grid]::SetColumn($appActions, 1)
    $appsToolbar.Children.Add($appActions) | Out-Null
    $appsPanel.Children.Add($appsToolbar) | Out-Null

    $appNote = New-Object System.Windows.Controls.TextBlock
    $appNote.Style = $script:T4WWindow.FindResource('NoteText')
    $appNote.Text = 'Windows app packages are removed for this account; this is not part of the Tweak4Windows rollback system. Some packages are dependencies of installed desktop apps, so remove only packages you recognize. Most apps can be reinstalled from Microsoft Store. Suggested apps are common extras, not a recommendation to remove everything.'
    $appNote.Margin = New-Object System.Windows.Thickness(0, 0, 0, 10)
    $appsPanel.Children.Add($appNote) | Out-Null

    $provisionRow = New-Object System.Windows.Controls.StackPanel
    $provisionRow.Orientation = [System.Windows.Controls.Orientation]::Horizontal
    $provisionRow.Margin = New-Object System.Windows.Thickness(0, 0, 0, 12)
    $provisionCheck = New-Object System.Windows.Controls.Primitives.ToggleButton
    $provisionCheck.Style = $script:T4WWindow.FindResource('SquareCheck')
    $provisionCheck.IsEnabled = $script:T4WIsAdmin
    $provisionCheck.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    if (-not $script:T4WIsAdmin) { Set-T4WElementTooltip -Element $provisionCheck -Text 'Requires administrator rights.' }
    [System.Windows.Automation.AutomationProperties]::SetName($provisionCheck, 'Also remove provisioned copies for new accounts')
    $provisionRow.Children.Add($provisionCheck) | Out-Null
    $provisionLabel = New-Object System.Windows.Controls.TextBlock
    $provisionLabel.Style = $script:T4WWindow.FindResource('NoteText')
    $provisionLabel.Text = 'Also remove provisioned copies for new accounts (administrator)'
    $provisionLabel.Margin = New-Object System.Windows.Thickness(8, 0, 0, 0)
    $provisionLabel.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    $provisionRow.Children.Add($provisionLabel) | Out-Null
    $appsPanel.Children.Add($provisionRow) | Out-Null
    $script:T4WUninstallRefs['ProvisioningCheck'] = $provisionCheck

    $appList = New-Object System.Windows.Controls.StackPanel
    $appsPanel.Children.Add($appList) | Out-Null

    $appActionBar = New-Object System.Windows.Controls.Grid
    $appActionBar.Margin = New-Object System.Windows.Thickness(0, 12, 0, 0)
    $colBarText = New-Object System.Windows.Controls.ColumnDefinition
    $colBarText.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
    $colBarButton = New-Object System.Windows.Controls.ColumnDefinition
    $colBarButton.Width = [System.Windows.GridLength]::Auto
    $appActionBar.ColumnDefinitions.Add($colBarText)
    $appActionBar.ColumnDefinitions.Add($colBarButton)
    $appSelection = New-Object System.Windows.Controls.TextBlock
    $appSelection.Style = $script:T4WWindow.FindResource('CellData')
    $appSelection.Text = 'No apps selected'
    $appSelection.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    $appActionBar.Children.Add($appSelection) | Out-Null
    $removeApps = New-Object System.Windows.Controls.Button
    $removeApps.Style = $script:T4WWindow.FindResource('DangerButton')
    $removeApps.Content = 'Remove selected apps'
    $removeApps.MinWidth = 150
    $removeApps.IsEnabled = $false
    $removeApps.Add_Click({ Remove-T4WUninstallSelectedAppsUI })
    [System.Windows.Controls.Grid]::SetColumn($removeApps, 1)
    $appActionBar.Children.Add($removeApps) | Out-Null
    $appsPanel.Children.Add($appActionBar) | Out-Null
    $appsPanel.Visibility = [System.Windows.Visibility]::Collapsed
    $panel.Children.Add($appsPanel) | Out-Null
    $script:T4WUninstallRefs['AppsPanel'] = $appsPanel
    $script:T4WUninstallRefs['AppList'] = $appList
    $script:T4WUninstallRefs['AppSelection'] = $appSelection
    $script:T4WUninstallRefs['RemoveAppsButton'] = $removeApps

    # Leftovers tab
    $leftoversPanel = New-Object System.Windows.Controls.StackPanel
    $recentPanel = New-Object System.Windows.Controls.StackPanel
    $recentTitle = New-Object System.Windows.Controls.TextBlock
    $recentTitle.Style = $script:T4WWindow.FindResource('GroupTitle')
    $recentTitle.FontSize = 15
    $recentTitle.Text = 'Recent uninstalls'
    $recentPanel.Children.Add($recentTitle) | Out-Null
    $recentNote = New-Object System.Windows.Controls.TextBlock
    $recentNote.Style = $script:T4WWindow.FindResource('NoteText')
    $recentNote.Text = 'Choose a product you have already uninstalled to scan for leftover folders and Start menu shortcuts. Registry keys are intentionally not deleted automatically: a name match is not proof of ownership.'
    $recentNote.Margin = New-Object System.Windows.Thickness(0, 4, 0, 12)
    $recentPanel.Children.Add($recentNote) | Out-Null
    $recentList = New-Object System.Windows.Controls.StackPanel
    $recentPanel.Children.Add($recentList) | Out-Null
    $leftoversPanel.Children.Add($recentPanel) | Out-Null

    $scanPanel = New-Object System.Windows.Controls.StackPanel
    $scanPanel.Visibility = [System.Windows.Visibility]::Collapsed
    $targetTitle = New-Object System.Windows.Controls.TextBlock
    $targetTitle.Style = $script:T4WWindow.FindResource('GroupTitle')
    $targetTitle.FontSize = 15
    $scanPanel.Children.Add($targetTitle) | Out-Null
    $scanSummary = New-Object System.Windows.Controls.TextBlock
    $scanSummary.Style = $script:T4WWindow.FindResource('NoteText')
    $scanSummary.Margin = New-Object System.Windows.Thickness(0, 4, 0, 4)
    $scanPanel.Children.Add($scanSummary) | Out-Null
    $scanButtons = New-Object System.Windows.Controls.StackPanel
    $scanButtons.Orientation = [System.Windows.Controls.Orientation]::Horizontal
    $scanButtons.Margin = New-Object System.Windows.Thickness(0, 2, 0, 10)
    $rescanButton = New-Object System.Windows.Controls.Button
    $rescanButton.Style = $script:T4WWindow.FindResource('TextButton')
    $rescanButton.Content = 'Scan again'
    $rescanButton.Margin = New-Object System.Windows.Thickness(0, 0, 12, 0)
    $rescanButton.Add_Click({ Start-T4WUninstallLeftoverScan -Target $script:T4WUninstallLeftoverTarget })
    $scanButtons.Children.Add($rescanButton) | Out-Null
    $backButton = New-Object System.Windows.Controls.Button
    $backButton.Style = $script:T4WWindow.FindResource('TextButton')
    $backButton.Content = 'Back to recent uninstalls'
    $backButton.Add_Click({ Clear-T4WUninstallLeftoverScan })
    $scanButtons.Children.Add($backButton) | Out-Null
    $scanPanel.Children.Add($scanButtons) | Out-Null
    $candidateList = New-Object System.Windows.Controls.StackPanel
    $scanPanel.Children.Add($candidateList) | Out-Null
    $leftoverActionBar = New-Object System.Windows.Controls.Grid
    $leftoverActionBar.Margin = New-Object System.Windows.Thickness(0, 12, 0, 0)
    $colLeftText = New-Object System.Windows.Controls.ColumnDefinition
    $colLeftText.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
    $colLeftButton = New-Object System.Windows.Controls.ColumnDefinition
    $colLeftButton.Width = [System.Windows.GridLength]::Auto
    $leftoverActionBar.ColumnDefinitions.Add($colLeftText)
    $leftoverActionBar.ColumnDefinitions.Add($colLeftButton)
    $leftoverSelection = New-Object System.Windows.Controls.TextBlock
    $leftoverSelection.Style = $script:T4WWindow.FindResource('CellData')
    $leftoverSelection.Text = 'No items selected'
    $leftoverSelection.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    $leftoverActionBar.Children.Add($leftoverSelection) | Out-Null
    $quarantineButton = New-Object System.Windows.Controls.Button
    $quarantineButton.Style = $script:T4WWindow.FindResource('PrimaryButton')
    $quarantineButton.Content = 'Quarantine selected'
    $quarantineButton.MinWidth = 150
    $quarantineButton.IsEnabled = $false
    $quarantineButton.Add_Click({ Invoke-T4WQuarantineLeftoversUI })
    [System.Windows.Controls.Grid]::SetColumn($quarantineButton, 1)
    $leftoverActionBar.Children.Add($quarantineButton) | Out-Null
    $scanPanel.Children.Add($leftoverActionBar) | Out-Null
    $leftoversPanel.Children.Add($scanPanel) | Out-Null
    $leftoversPanel.Visibility = [System.Windows.Visibility]::Collapsed
    $panel.Children.Add($leftoversPanel) | Out-Null

    $script:T4WUninstallRefs['LeftoversPanel'] = $leftoversPanel
    $script:T4WUninstallRefs['RecentPanel'] = $recentPanel
    $script:T4WUninstallRefs['RecentList'] = $recentList
    $script:T4WUninstallRefs['ScanPanel'] = $scanPanel
    $script:T4WUninstallRefs['TargetTitle'] = $targetTitle
    $script:T4WUninstallRefs['ScanSummary'] = $scanSummary
    $script:T4WUninstallRefs['CandidateList'] = $candidateList
    $script:T4WUninstallRefs['LeftoverSelection'] = $leftoverSelection
    $script:T4WUninstallRefs['QuarantineButton'] = $quarantineButton

    $script:T4WUninstallPageBuilt = $true
}

function Show-T4WUninstallPage {
    Initialize-T4WUninstallPage
    Set-T4WUninstallTab -Tab $script:T4WUninstallTab
    if ($script:T4WUninstallTab -eq 'programs' -and $null -eq $script:T4WUninstallProgramsCache) {
        Refresh-T4WUninstallPrograms
    } elseif ($script:T4WUninstallTab -eq 'apps' -and $null -eq $script:T4WUninstallAppsCache) {
        Refresh-T4WUninstallApps
    }
    Update-T4WUninstallStat
}
