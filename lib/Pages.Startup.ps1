# Pages.Startup.ps1 - part of Tweak4Windows
# Startup manager UI with reversible backups.

$script:T4WStartupPageBuilt = $false
$script:T4WStartupEntriesCache = $null
$script:T4WStartupDisabledCache = $null
$script:T4WStartupEntryMap = @{}
$script:T4WStartupRows = @()
$script:T4WStartupFilterText = ''

function New-T4WStartupRow {
    param($Entry, [bool]$Disabled)

    $row = New-Object System.Windows.Controls.Border
    $row.BorderThickness = New-Object System.Windows.Thickness(0, 0, 0, 1)
    $row.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, 'LineBrush')
    $row.Background = [System.Windows.Media.Brushes]::Transparent
    $row.Padding = New-Object System.Windows.Thickness(0, 11, 0, 11)

    $grid = New-Object System.Windows.Controls.Grid
    $colBody = New-Object System.Windows.Controls.ColumnDefinition
    $colBody.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
    $colRight = New-Object System.Windows.Controls.ColumnDefinition
    $colRight.Width = [System.Windows.GridLength]::Auto
    $grid.ColumnDefinitions.Add($colBody)
    $grid.ColumnDefinitions.Add($colRight)

    $body = New-Object System.Windows.Controls.StackPanel
    $body.Margin = New-Object System.Windows.Thickness(0, 0, 18, 0)
    $titleRow = New-Object System.Windows.Controls.WrapPanel
    $titleRow.Orientation = [System.Windows.Controls.Orientation]::Horizontal
    $title = New-Object System.Windows.Controls.TextBlock
    $title.Style = $script:T4WWindow.FindResource('CellTitle')
    $title.FontSize = 13
    $title.Text = [string]$Entry.Name
    $title.Margin = New-Object System.Windows.Thickness(0, 0, 8, 0)
    $titleRow.Children.Add($title) | Out-Null
    if ([bool]$Entry.IsSecurity) { $titleRow.Children.Add((New-T4WBadge -Text 'Security' -Tone 'danger')) | Out-Null }
    if ([bool]$Entry.IsSystem) { $titleRow.Children.Add((New-T4WBadge -Text 'System')) | Out-Null }
    if ([bool]$Entry.RequiresAdmin) { $titleRow.Children.Add((New-T4WBadge -Text 'Admin' -Tone 'accent')) | Out-Null }
    if ([bool]$Entry.IsRunOnce) { $titleRow.Children.Add((New-T4WBadge -Text 'Once')) | Out-Null }
    if ($Disabled) { $titleRow.Children.Add((New-T4WBadge -Text 'Disabled')) | Out-Null }
    $body.Children.Add($titleRow) | Out-Null

    $source = New-Object System.Windows.Controls.TextBlock
    $source.Style = $script:T4WWindow.FindResource('CellMeta')
    $source.Margin = New-Object System.Windows.Thickness(0, 3, 0, 0)
    $source.Text = [string]$Entry.Source
    $body.Children.Add($source) | Out-Null

    $command = New-Object System.Windows.Controls.TextBlock
    $command.Style = $script:T4WWindow.FindResource('CellData')
    $command.Margin = New-Object System.Windows.Thickness(0, 2, 0, 0)
    $command.Text = [string]$Entry.Command
    $body.Children.Add($command) | Out-Null
    $grid.Children.Add($body) | Out-Null

    $right = New-Object System.Windows.Controls.StackPanel
    $right.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Right
    $right.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    $right.MinWidth = 76
    $switch = New-Object System.Windows.Controls.Primitives.ToggleButton
    $switch.Style = $script:T4WWindow.FindResource('SwitchToggle')
    $switch.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Right
    $switch.Tag = [string]$Entry.Id
    $switch.IsChecked = -not $Disabled
    $enabled = $true
    if ([bool]$Entry.IsSecurity) { $enabled = $false }
    if ([bool]$Entry.RequiresAdmin -and -not $script:T4WIsAdmin) { $enabled = $false }
    $switch.IsEnabled = $enabled
    [System.Windows.Automation.AutomationProperties]::SetName($switch, ('Toggle startup entry ' + [string]$Entry.Name))
    if ([bool]$Entry.IsSecurity) {
        Set-T4WElementTooltip -Element $switch -Text 'Security software startup entries are protected and cannot be disabled here.'
    } elseif ([bool]$Entry.RequiresAdmin -and -not $script:T4WIsAdmin) {
        Set-T4WElementTooltip -Element $switch -Text 'This entry needs administrator rights. Use Restart elevated at the top of the page.'
    } else {
        Set-T4WElementTooltip -Element $switch -Text $(if ($Disabled) { 'Restore this startup entry.' } else { 'Disable this startup entry. It is backed up first.' })
    }
    if (-not $Disabled) {
        $switch.Add_Unchecked({ param($sender, $eventArgs) Handle-T4WStartupToggle -Id ([string]$sender.Tag) -Desired $false })
        $switch.Add_Checked({ param($sender, $eventArgs) Handle-T4WStartupToggle -Id ([string]$sender.Tag) -Desired $true })
    } else {
        $switch.Add_Checked({ param($sender, $eventArgs) Handle-T4WStartupToggle -Id ([string]$sender.Tag) -Desired $true })
        $switch.Add_Unchecked({ param($sender, $eventArgs) Handle-T4WStartupToggle -Id ([string]$sender.Tag) -Desired $false })
    }
    $right.Children.Add($switch) | Out-Null

    $status = New-Object System.Windows.Controls.TextBlock
    $status.Style = $script:T4WWindow.FindResource('RowStatus')
    if ([bool]$Entry.IsSecurity) {
        $status.Text = 'Protected'
        $status.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, 'DangerBrush')
    } elseif ($Disabled) {
        $status.Text = 'Disabled'
    } elseif ([bool]$Entry.RequiresAdmin -and -not $script:T4WIsAdmin) {
        $status.Text = 'Admin'
    } else {
        $status.Text = 'Active'
        $status.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, 'AccentBrush')
    }
    $right.Children.Add($status) | Out-Null
    [System.Windows.Controls.Grid]::SetColumn($right, 1)
    $grid.Children.Add($right) | Out-Null

    $row.Child = $grid
    $row.Add_MouseEnter({ param($sender, $eventArgs) $sender.Background = $script:T4WWindow.FindResource('HoverBrush') })
    $row.Add_MouseLeave({ param($sender, $eventArgs) $sender.Background = [System.Windows.Media.Brushes]::Transparent })
    Set-T4WElementTooltip -Element $row -Text ([string]$Entry.Source + [Environment]::NewLine + [string]$Entry.Command)

    return [pscustomobject]@{ Element = $row; Search = (([string]$Entry.Name + ' ' + [string]$Entry.Source + ' ' + [string]$Entry.Command).ToLowerInvariant()) }
}

function Render-T4WStartupList {
    $activePanel = $script:T4WStartupRefs['ActivePanel']
    $disabledPanel = $script:T4WStartupRefs['DisabledPanel']
    $activeHeader = $script:T4WStartupRefs['ActiveHeader']
    $disabledHeader = $script:T4WStartupRefs['DisabledHeader']
    $activePanel.Children.Clear()
    $disabledPanel.Children.Clear()
    $script:T4WStartupRows = @()
    $script:T4WStartupEntryMap = @{}

    $active = @($script:T4WStartupEntriesCache)
    $disabled = @($script:T4WStartupDisabledCache)

    $activeHeader.Text = ('Active startup entries (' + $active.Count + ')')
    foreach ($entry in $active) {
        $script:T4WStartupEntryMap[[string]$entry.Id] = $entry
        $rowInfo = New-T4WStartupRow -Entry $entry -Disabled $false
        $activePanel.Children.Add($rowInfo.Element) | Out-Null
        $script:T4WStartupRows += $rowInfo
    }
    if ($active.Count -eq 0) {
        $empty = New-Object System.Windows.Controls.TextBlock
        $empty.Style = $script:T4WWindow.FindResource('NoteText')
        $empty.Text = 'No active startup entries were found for this account.'
        $empty.Margin = New-Object System.Windows.Thickness(0, 6, 0, 10)
        $activePanel.Children.Add($empty) | Out-Null
    }

    if ($disabled.Count -gt 0) {
        $disabledHeader.Visibility = [System.Windows.Visibility]::Visible
        $disabledHeader.Text = ('Disabled by Tweak4Windows (' + $disabled.Count + ')')
        foreach ($entry in $disabled) {
            $script:T4WStartupEntryMap[[string]$entry.Id] = $entry
            $rowInfo = New-T4WStartupRow -Entry $entry -Disabled $true
            $disabledPanel.Children.Add($rowInfo.Element) | Out-Null
            $script:T4WStartupRows += $rowInfo
        }
    } else {
        $disabledHeader.Visibility = [System.Windows.Visibility]::Collapsed
    }

    Apply-T4WStartupFilter
    Set-T4WPageStat ([string]$active.Count + ' active')
}

function Apply-T4WStartupFilter {
    $filter = [string]$script:T4WStartupFilterText
    foreach ($row in @($script:T4WStartupRows)) {
        if ([string]::IsNullOrWhiteSpace($filter)) {
            $row.Element.Visibility = [System.Windows.Visibility]::Visible
        } else {
            $row.Element.Visibility = if ($row.Search.IndexOf($filter, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) { [System.Windows.Visibility]::Visible } else { [System.Windows.Visibility]::Collapsed }
        }
    }
}

function Refresh-T4WStartupPage {
    Set-T4WBusy -Busy $true
    Set-T4WStatusMessage 'Reading startup entries...'
    try {
        $script:T4WStartupEntriesCache = @(Get-T4WStartupActiveEntries)
        $script:T4WStartupDisabledCache = @(Get-T4WStartupDisabledEntries)
        Render-T4WStartupList
        Set-T4WStatusMessage ('Startup entries loaded: ' + @($script:T4WStartupEntriesCache).Count + ' active.')
    } catch {
        Set-T4WStatusMessage 'Startup entries could not be read.'
        Show-T4WInfo -Title 'Startup scan failed' -Message $_.Exception.Message -Detail $script:T4WLogFile
    } finally {
        Set-T4WBusy -Busy $false
    }
}

function Handle-T4WStartupToggle {
    param([string]$Id, [bool]$Desired)
    if (-not $script:T4WStartupEntryMap.ContainsKey($Id)) { return }
    $entry = $script:T4WStartupEntryMap[$Id]

    if (-not $Desired -and [bool]$entry.IsSecurity) {
        Show-T4WInfo -Title 'Protected startup entry' -Message 'Entries used by security software are intentionally protected from changes here.'
        Refresh-T4WStartupPage
        return
    }
    if ([bool]$entry.RequiresAdmin -and -not $script:T4WIsAdmin) {
        [void](Show-T4WElevationPrompt -Message 'Changing this startup entry needs administrator rights.')
        Refresh-T4WStartupPage
        return
    }
    if (-not $Desired -and [bool]$entry.IsSystem) {
        $accepted = Show-T4WConfirm -Title 'Disable a system startup entry?' -Message ('"' + [string]$entry.Name + '" starts from the Windows system area. Disabling it may affect a Windows feature.') -Detail ([string]$entry.Command) -PrimaryText 'Disable entry'
        if (-not $accepted) { Refresh-T4WStartupPage; return }
    }

    Set-T4WBusy -Busy $true
    try {
        if ($Desired) {
            Enable-T4WStartupEntry -Entry $entry
            Set-T4WStatusMessage ('Restored startup entry: ' + [string]$entry.Name)
        } else {
            Disable-T4WStartupEntry -Entry $entry | Out-Null
            Set-T4WStatusMessage ('Disabled startup entry: ' + [string]$entry.Name)
        }
    } catch {
        Show-T4WInfo -Title 'Startup change failed' -Message $_.Exception.Message -Detail $script:T4WLogFile
        Set-T4WStatusMessage 'Startup change failed.'
    } finally {
        Set-T4WBusy -Busy $false
        Refresh-T4WStartupPage
    }
}

function Initialize-T4WStartupPage {
    if ($script:T4WStartupPageBuilt) { return }
    $panel = $script:T4WWindow.FindName('StartupPanel')
    if ($null -eq $panel) { return }
    $panel.Children.Clear()
    $script:T4WStartupRefs = @{}

    if (-not $script:T4WIsAdmin) {
        $notice = New-T4WAdminNotice -Text 'Entries owned by all users need administrator rights. Restart elevated to manage them.'
        $panel.Children.Add($notice) | Out-Null
    }

    $toolbar = New-Object System.Windows.Controls.Grid
    $toolbar.Margin = New-Object System.Windows.Thickness(0, 0, 0, 8)
    $colLeft = New-Object System.Windows.Controls.ColumnDefinition
    $colLeft.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
    $colRight = New-Object System.Windows.Controls.ColumnDefinition
    $colRight.Width = [System.Windows.GridLength]::Auto
    $toolbar.ColumnDefinitions.Add($colLeft)
    $toolbar.ColumnDefinitions.Add($colRight)

    $search = New-T4WPageSearchBox -Placeholder 'Search startup entries...' -Width 300
    $search.Box.Add_TextChanged({
        param($sender, $eventArgs)
        $script:T4WStartupFilterText = $sender.Text.Trim()
        Apply-T4WStartupFilter
    })
    $toolbar.Children.Add($search.Container) | Out-Null

    $refresh = New-Object System.Windows.Controls.Button
    $refresh.Style = $script:T4WWindow.FindResource('SecondaryButton')
    $refresh.Content = 'Refresh'
    $refresh.MinWidth = 92
    $refresh.Margin = New-Object System.Windows.Thickness(10, 0, 0, 0)
    $refresh.Add_Click({ Refresh-T4WStartupPage })
    [System.Windows.Controls.Grid]::SetColumn($refresh, 1)
    $toolbar.Children.Add($refresh) | Out-Null
    $panel.Children.Add($toolbar) | Out-Null

    $note = New-Object System.Windows.Controls.TextBlock
    $note.Style = $script:T4WWindow.FindResource('NoteText')
    $note.Text = 'Disabling an entry records its exact value or shortcut in the Tweak4Windows data folder first. Re-enable it here at any time. Security software entries are read-only.'
    $note.Margin = New-Object System.Windows.Thickness(0, 0, 0, 16)
    $panel.Children.Add($note) | Out-Null

    $activeHeader = New-Object System.Windows.Controls.TextBlock
    $activeHeader.Style = $script:T4WWindow.FindResource('GroupTitle')
    $activeHeader.FontSize = 15
    $activeHeader.Margin = New-Object System.Windows.Thickness(0, 0, 0, 2)
    $panel.Children.Add($activeHeader) | Out-Null
    $activePanel = New-Object System.Windows.Controls.StackPanel
    $panel.Children.Add($activePanel) | Out-Null

    $disabledHeader = New-Object System.Windows.Controls.TextBlock
    $disabledHeader.Style = $script:T4WWindow.FindResource('GroupTitle')
    $disabledHeader.FontSize = 15
    $disabledHeader.Margin = New-Object System.Windows.Thickness(0, 22, 0, 2)
    $disabledHeader.Visibility = [System.Windows.Visibility]::Collapsed
    $panel.Children.Add($disabledHeader) | Out-Null
    $disabledPanel = New-Object System.Windows.Controls.StackPanel
    $panel.Children.Add($disabledPanel) | Out-Null

    $script:T4WStartupRefs['ActiveHeader'] = $activeHeader
    $script:T4WStartupRefs['ActivePanel'] = $activePanel
    $script:T4WStartupRefs['DisabledHeader'] = $disabledHeader
    $script:T4WStartupRefs['DisabledPanel'] = $disabledPanel
    $script:T4WStartupPageBuilt = $true
}

function Show-T4WStartupPage {
    Initialize-T4WStartupPage
    if ($null -eq $script:T4WStartupEntriesCache) {
        Refresh-T4WStartupPage
    } else {
        Apply-T4WStartupFilter
        Set-T4WPageStat ([string]@($script:T4WStartupEntriesCache).Count + ' active')
    }
}
