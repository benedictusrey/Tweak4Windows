# Pages.Cleanup.ps1 - part of Tweak4Windows
# Preview-first cleanup UI.

$script:T4WCleanupPageBuilt = $false
$script:T4WCleanupRows = @{}
$script:T4WCleanupScan = $null
$script:T4WCleanupScanning = $false
$script:T4WCleanupScanButton = $null
$script:T4WCleanupCleanButton = $null

function Get-T4WCleanupSelectedIds {
    $selected = @(Get-T4WPref -Name 'CleanupSelected' -Default @('user-temp', 'browser-cache', 'error-reports', 'thumbnails', 'directx-cache'))
    $known = @{}
    foreach ($category in @(Get-T4WCleanupCategories)) { $known[$category.Id] = $true }
    return @($selected | Where-Object { $known.ContainsKey([string]$_) } | ForEach-Object { [string]$_ })
}

function Save-T4WCleanupSelectedIds {
    param([string[]]$Ids)
    Set-T4WPref -Name 'CleanupSelected' -Value @($Ids)
    [void](Save-T4WState)
}

function Update-T4WCleanupSummary {
    if (-not $script:T4WCleanupPageBuilt) { return }
    $selectedIds = @(Get-T4WCleanupSelectedIds)
    $bytes = 0L
    $items = 0
    if ($null -ne $script:T4WCleanupScan) {
        foreach ($result in @($script:T4WCleanupScan)) {
            if ($selectedIds -contains [string]$result.Id) {
                $bytes += [long]$result.Bytes
                $items += [int]$result.FileCount
            }
        }
        if ($selectedIds.Count -eq 0) {
            Set-T4WPageStat 'No categories selected'
        } else {
            Set-T4WPageStat ((Format-T4WBytes -Bytes $bytes) + ' selected')
        }
    } else {
        if ($selectedIds.Count -eq 0) { Set-T4WPageStat 'No categories selected' }
        else { Set-T4WPageStat 'Scan needed' }
    }
}

function Update-T4WCleanupRow {
    param($Record)
    if ([bool]$Record.Category.Admin -and -not $script:T4WIsAdmin) {
        $Record.Size.Text = '--'
        $Record.Count.Text = 'admin required'
        $Record.Size.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, 'MutedBrush')
        return
    }
    $scan = $null
    if ($null -ne $script:T4WCleanupScan) {
        $scan = @($script:T4WCleanupScan | Where-Object { [string]$_.Id -eq [string]$Record.Category.Id }) | Select-Object -First 1
    }
    if ($null -eq $scan) {
        $Record.Size.Text = '--'
        $Record.Count.Text = 'not scanned'
        $Record.Size.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, 'TextBrush')
    } else {
        $Record.Size.Text = Format-T4WBytes -Bytes ([long]$scan.Bytes)
        $unit = if ([string]$scan.Kind -eq 'RecycleBin') { 'item(s)' } else { 'file(s)' }
        $Record.Count.Text = ([string]$scan.FileCount + ' ' + $unit)
        if (-not [string]::IsNullOrWhiteSpace([string]$scan.Error)) {
            if ([int]$scan.FileCount -gt 0) {
                $Record.Count.Text = ([string]$scan.FileCount + ' ' + $unit + ' - some skipped')
                $Record.Size.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, 'TextBrush')
            } else {
                $Record.Count.Text = 'scan issue'
                $Record.Size.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, 'DangerBrush')
            }
        } else {
            $Record.Size.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, 'TextBrush')
        }
    }
    if ([string]::IsNullOrWhiteSpace([string]$Record.Count.Text)) { $Record.Count.Text = '' }
}

function Update-T4WCleanupRows {
    foreach ($id in $script:T4WCleanupRows.Keys) {
        Update-T4WCleanupRow -Record $script:T4WCleanupRows[$id]
    }
    Update-T4WCleanupSummary
}

function Start-T4WCleanupScanUI {
    if ($script:T4WCleanupScanning) { return }
    $script:T4WCleanupScanning = $true
    Set-T4WBusy -Busy $true
    if ($null -ne $script:T4WCleanupScanButton) {
        $script:T4WCleanupScanButton.IsEnabled = $false
        $script:T4WCleanupScanButton.Content = 'Scanning...'
    }
    if ($null -ne $script:T4WCleanupCleanButton) { $script:T4WCleanupCleanButton.IsEnabled = $false }
    Set-T4WStatusMessage 'Scanning cleanup locations...'
    try {
        Wait-T4WUiIdle -Milliseconds 40
        $ageHours = [int](Get-T4WPref -Name 'CleanupAgeHours' -Default 24)
        $script:T4WCleanupScan = @(Get-T4WCleanupScan -Categories @(Get-T4WCleanupCategories) -AgeHours $ageHours)
        Update-T4WCleanupRows
        Set-T4WStatusMessage 'Cleanup scan finished. Review the categories, then clean.'
    } catch {
        Show-T4WInfo -Title 'Cleanup scan failed' -Message $_.Exception.Message -Detail $script:T4WLogFile
        Set-T4WStatusMessage 'Cleanup scan failed.'
    } finally {
        $script:T4WCleanupScanning = $false
        Set-T4WBusy -Busy $false
        if ($null -ne $script:T4WCleanupScanButton) {
            $script:T4WCleanupScanButton.IsEnabled = $true
            $script:T4WCleanupScanButton.Content = 'Scan again'
        }
        if ($null -ne $script:T4WCleanupCleanButton) { $script:T4WCleanupCleanButton.IsEnabled = ($null -ne $script:T4WCleanupScan) }
        Update-T4WCleanupSummary
    }
}

function Handle-T4WCleanupCategoryChanged {
    param([string]$Id, [bool]$Checked)
    $selected = @(Get-T4WCleanupSelectedIds)
    if ($Checked) {
        if ($selected -notcontains $Id) { $selected += $Id }
    } else {
        $selected = @($selected | Where-Object { $_ -ne $Id })
    }
    Save-T4WCleanupSelectedIds -Ids $selected
    Update-T4WCleanupSummary
}

function Handle-T4WCleanupAgeChanged {
    param([int]$Hours)
    Set-T4WPref -Name 'CleanupAgeHours' -Value $Hours
    [void](Save-T4WState)
    $script:T4WCleanupScan = $null
    foreach ($id in $script:T4WCleanupRows.Keys) {
        $record = $script:T4WCleanupRows[$id]
        $record.Size.Text = '--'
        $record.Count.Text = 'scan needed'
    }
    if ($null -ne $script:T4WCleanupCleanButton) { $script:T4WCleanupCleanButton.IsEnabled = $false }
    Update-T4WCleanupSummary
    Set-T4WStatusMessage 'File age changed. Scan again to refresh the preview.'
}

function Invoke-T4WCleanupUI {
    $selectedIds = @(Get-T4WCleanupSelectedIds)
    if ($selectedIds.Count -eq 0) {
        Show-T4WInfo -Title 'No categories selected' -Message 'Select at least one cleanup category first.'
        return
    }
    if ($null -eq $script:T4WCleanupScan) {
        Start-T4WCleanupScanUI
    }
    if ($null -eq $script:T4WCleanupScan) {
        Show-T4WInfo -Title 'Cleanup scan needed' -Message 'The cleanup locations could not be scanned, so nothing was deleted.'
        return
    }

    $categories = @(Get-T4WCleanupCategories | Where-Object {
        $selectedIds -contains [string]$_.Id -and ((-not [bool]$_.Admin) -or $script:T4WIsAdmin)
    })
    if ($categories.Count -eq 0) {
        Show-T4WInfo -Title 'No categories selected' -Message 'Select at least one cleanup category first.'
        return
    }

    $bytes = 0L
    $files = 0
    $notes = @()
    foreach ($category in $categories) {
        $result = @($script:T4WCleanupScan | Where-Object { [string]$_.Id -eq [string]$category.Id }) | Select-Object -First 1
        if ($null -ne $result) {
            $bytes += [long]$result.Bytes
            $files += [int]$result.FileCount
        }
        if (-not [string]::IsNullOrWhiteSpace([string]$category.Notes)) { $notes += ([string]$category.Name + ': ' + [string]$category.Notes) }
    }
    $names = @($categories | ForEach-Object { [string]$_.Name })
    $detailLines = @(
        ('Categories: ' + ($names -join ', ')),
        ('Preview: ' + $files + ' item(s), ' + (Format-T4WBytes -Bytes $bytes) + '.'),
        'Files are deleted permanently; they are not sent to the Recycle Bin.',
        'Close browsers before cleaning browser caches. Locked files are skipped.'
    )
    $detailLines += $notes
    $detail = ($detailLines -join [Environment]::NewLine)

    $accepted = Show-T4WDialog -Title 'Permanently clean selected files?' `
        -Message ('Tweak4Windows will delete the selected temporary files and caches: ' + $names.Count + ' categories, ' + (Format-T4WBytes -Bytes $bytes) + '.') `
        -Detail $detail -PrimaryText 'Delete permanently' -SecondaryText 'Cancel' -Danger -RequireAcknowledge `
        -AcknowledgeText 'I understand these files will be permanently deleted and cannot be restored by Tweak4Windows.'
    if (-not $accepted) { return }

    $ageHours = [int](Get-T4WPref -Name 'CleanupAgeHours' -Default 24)
    $restart = [bool](Get-T4WPref -Name 'CleanupRestartExplorer' -Default $true)
    Set-T4WBusy -Busy $true
    Set-T4WStatusMessage 'Cleaning selected locations...'
    try {
        $result = Invoke-T4WCleanup -Categories $categories -AgeHours $ageHours -RestartExplorer:$restart
        $summaryLines = @(
            ('Deleted: ' + $result.Files + ' item(s)'),
            ('Freed: ' + (Format-T4WBytes -Bytes ([long]$result.Bytes)))
        )
        if ([int]$result.Skipped -gt 0) { $summaryLines += ('Skipped or in use: ' + $result.Skipped) }
        if ([bool]$result.ExplorerRestarted) { $summaryLines += 'File Explorer was restarted to release locked cache files.' }
        if (@($result.Errors).Count -gt 0) {
            $summaryLines += ''
            $summaryLines += 'Issues:'
            foreach ($errorMessage in @($result.Errors | Select-Object -First 6)) { $summaryLines += ('- ' + [string]$errorMessage) }
        }
        Set-T4WStatusMessage ('Cleanup freed ' + (Format-T4WBytes -Bytes ([long]$result.Bytes)) + '.')
        Show-T4WInfo -Title 'Cleanup finished' -Message ('Freed ' + (Format-T4WBytes -Bytes ([long]$result.Bytes)) + ' across ' + $result.Files + ' item(s).') -Detail ($summaryLines -join [Environment]::NewLine)
    } catch {
        Set-T4WStatusMessage 'Cleanup failed.'
        Show-T4WInfo -Title 'Cleanup failed' -Message $_.Exception.Message -Detail $script:T4WLogFile
    } finally {
        Set-T4WBusy -Busy $false
        Start-T4WCleanupScanUI
    }
}

function Initialize-T4WCleanupPage {
    if ($script:T4WCleanupPageBuilt) { return }
    $panel = $script:T4WWindow.FindName('CleanupPanel')
    if ($null -eq $panel) { return }
    $panel.Children.Clear()
    $script:T4WCleanupRows = @{}
    $initialSelected = @(Get-T4WCleanupSelectedIds)
    if (-not $script:T4WIsAdmin) {
        $adminIds = @(Get-T4WCleanupCategories | Where-Object { [bool]$_.Admin } | ForEach-Object { [string]$_.Id })
        $initialSelected = @($initialSelected | Where-Object { $adminIds -notcontains $_ })
        Save-T4WCleanupSelectedIds -Ids $initialSelected
    }

    if (-not $script:T4WIsAdmin) {
        $notice = New-T4WAdminNotice -Text 'Windows temporary files, system crash dumps, prefetch data, and the Windows Update cache need administrator rights. They stay disabled until Tweak4Windows is restarted elevated.'
        $panel.Children.Add($notice) | Out-Null
    }

    $toolbar = New-Object System.Windows.Controls.Grid
    $toolbar.Margin = New-Object System.Windows.Thickness(0, 0, 0, 14)
    $colLeft = New-Object System.Windows.Controls.ColumnDefinition
    $colLeft.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
    $colRight = New-Object System.Windows.Controls.ColumnDefinition
    $colRight.Width = [System.Windows.GridLength]::Auto
    $toolbar.ColumnDefinitions.Add($colLeft)
    $toolbar.ColumnDefinitions.Add($colRight)

    $left = New-Object System.Windows.Controls.StackPanel
    $ageLabel = New-Object System.Windows.Controls.TextBlock
    $ageLabel.Style = $script:T4WWindow.FindResource('MetricLabel')
    $ageLabel.Text = 'File age for temporary files and reports'
    $left.Children.Add($ageLabel) | Out-Null
    $ageRow = New-Object System.Windows.Controls.StackPanel
    $ageRow.Orientation = [System.Windows.Controls.Orientation]::Horizontal
    $ageRow.Margin = New-Object System.Windows.Thickness(0, 5, 0, 0)
    $currentAge = [int](Get-T4WPref -Name 'CleanupAgeHours' -Default 24)
    foreach ($option in @(
        [pscustomobject]@{ Hours = 1; Label = '1 hour' },
        [pscustomobject]@{ Hours = 24; Label = '24 hours' },
        [pscustomobject]@{ Hours = 168; Label = '7 days' },
        [pscustomobject]@{ Hours = 720; Label = '30 days' },
        [pscustomobject]@{ Hours = 0; Label = 'Everything' }
    )) {
        $segment = New-Object System.Windows.Controls.RadioButton
        $segment.Style = $script:T4WWindow.FindResource('SegmentRadio')
        $segment.Content = $option.Label
        $segment.GroupName = 'T4WCleanupAge'
        $segment.Tag = [int]$option.Hours
        if ($currentAge -eq [int]$option.Hours) { $segment.IsChecked = $true }
        $segment.Add_Checked({
            param($sender, $eventArgs)
            Handle-T4WCleanupAgeChanged -Hours ([int]$sender.Tag)
        })
        $ageRow.Children.Add($segment) | Out-Null
    }
    $left.Children.Add($ageRow) | Out-Null
    $toolbar.Children.Add($left) | Out-Null

    $actions = New-Object System.Windows.Controls.StackPanel
    $actions.Orientation = [System.Windows.Controls.Orientation]::Horizontal
    $actions.VerticalAlignment = [System.Windows.VerticalAlignment]::Bottom
    $scanButton = New-Object System.Windows.Controls.Button
    $scanButton.Style = $script:T4WWindow.FindResource('SecondaryButton')
    $scanButton.Content = if ($null -eq $script:T4WCleanupScan) { 'Scan' } else { 'Scan again' }
    $scanButton.MinWidth = 100
    $scanButton.Add_Click({ Start-T4WCleanupScanUI })
    $actions.Children.Add($scanButton) | Out-Null
    $cleanButton = New-Object System.Windows.Controls.Button
    $cleanButton.Style = $script:T4WWindow.FindResource('DangerButton')
    $cleanButton.Content = 'Clean selected'
    $cleanButton.MinWidth = 116
    $cleanButton.IsEnabled = $false
    $cleanButton.Margin = New-Object System.Windows.Thickness(8, 0, 0, 0)
    $cleanButton.Add_Click({ Invoke-T4WCleanupUI })
    $actions.Children.Add($cleanButton) | Out-Null
    [System.Windows.Controls.Grid]::SetColumn($actions, 1)
    $toolbar.Children.Add($actions) | Out-Null
    $panel.Children.Add($toolbar) | Out-Null
    $script:T4WCleanupScanButton = $scanButton
    $script:T4WCleanupCleanButton = $cleanButton

    $warningNote = New-Object System.Windows.Controls.TextBlock
    $warningNote.Style = $script:T4WWindow.FindResource('NoteText')
    $warningNote.Text = 'Cleanup is permanent and only targets temp and cache locations defined by Tweak4Windows. User documents, downloads, cookies, and passwords are never included.'
    $warningNote.Margin = New-Object System.Windows.Thickness(0, 0, 0, 10)
    $panel.Children.Add($warningNote) | Out-Null

    $restartRow = New-Object System.Windows.Controls.StackPanel
    $restartRow.Orientation = [System.Windows.Controls.Orientation]::Horizontal
    $restartRow.Margin = New-Object System.Windows.Thickness(0, 0, 0, 16)
    $restartCheck = New-Object System.Windows.Controls.Primitives.ToggleButton
    $restartCheck.Style = $script:T4WWindow.FindResource('SquareCheck')
    $restartCheck.IsChecked = [bool](Get-T4WPref -Name 'CleanupRestartExplorer' -Default $true)
    $restartCheck.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    [System.Windows.Automation.AutomationProperties]::SetName($restartCheck, 'Restart File Explorer if locked cache files are skipped')
    $restartCheck.Add_Checked({
        Set-T4WPref -Name 'CleanupRestartExplorer' -Value $true
        [void](Save-T4WState)
    })
    $restartCheck.Add_Unchecked({
        Set-T4WPref -Name 'CleanupRestartExplorer' -Value $false
        [void](Save-T4WState)
    })
    $restartRow.Children.Add($restartCheck) | Out-Null
    $restartLabel = New-Object System.Windows.Controls.TextBlock
    $restartLabel.Style = $script:T4WWindow.FindResource('NoteText')
    $restartLabel.Text = 'Restart File Explorer if thumbnail or icon cache files are locked. Folder windows will close.'
    $restartLabel.Margin = New-Object System.Windows.Thickness(9, 0, 0, 0)
    $restartLabel.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    $restartRow.Children.Add($restartLabel) | Out-Null
    $panel.Children.Add($restartRow) | Out-Null

    $list = New-Object System.Windows.Controls.StackPanel
    foreach ($category in @(Get-T4WCleanupCategories)) {
        $row = New-Object System.Windows.Controls.Border
        $row.BorderThickness = New-Object System.Windows.Thickness(0, 0, 0, 1)
        $row.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, 'LineBrush')
        $row.Padding = New-Object System.Windows.Thickness(0, 11, 0, 11)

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
        $check.Tag = [string]$category.Id
        $check.VerticalAlignment = [System.Windows.VerticalAlignment]::Top
        $check.Margin = New-Object System.Windows.Thickness(0, 2, 12, 0)
        [System.Windows.Automation.AutomationProperties]::SetName($check, $category.Name)
        $available = (-not [bool]$category.Admin) -or $script:T4WIsAdmin
        $selected = $initialSelected -contains [string]$category.Id
        $check.IsChecked = ($selected -and $available)
        $check.IsEnabled = $available
        if (-not $available) { Set-T4WElementTooltip -Element $check -Text 'Requires administrator rights. Restart elevated to select this category.' }
        $check.Add_Checked({
            param($sender, $eventArgs)
            Handle-T4WCleanupCategoryChanged -Id ([string]$sender.Tag) -Checked $true
        })
        $check.Add_Unchecked({
            param($sender, $eventArgs)
            Handle-T4WCleanupCategoryChanged -Id ([string]$sender.Tag) -Checked $false
        })
        $grid.Children.Add($check) | Out-Null

        $body = New-Object System.Windows.Controls.StackPanel
        $body.Margin = New-Object System.Windows.Thickness(0, 0, 18, 0)
        $titleRow = New-Object System.Windows.Controls.WrapPanel
        $titleRow.Orientation = [System.Windows.Controls.Orientation]::Horizontal
        $title = New-Object System.Windows.Controls.TextBlock
        $title.Style = $script:T4WWindow.FindResource('CellTitle')
        $title.FontSize = 13
        $title.Text = [string]$category.Name
        $title.Margin = New-Object System.Windows.Thickness(0, 0, 8, 0)
        $titleRow.Children.Add($title) | Out-Null
        if ([bool]$category.Admin) { $titleRow.Children.Add((New-T4WBadge -Text 'Admin' -Tone 'accent')) | Out-Null }
        if ([bool]$category.Advanced) { $titleRow.Children.Add((New-T4WBadge -Text 'Advanced' -Tone 'danger')) | Out-Null }
        if ([bool]$category.Danger) { $titleRow.Children.Add((New-T4WBadge -Text 'Permanent' -Tone 'danger')) | Out-Null }
        if ([bool]$category.RestartExplorer) { $titleRow.Children.Add((New-T4WBadge -Text 'Restart')) | Out-Null }
        $body.Children.Add($titleRow) | Out-Null

        $description = New-Object System.Windows.Controls.TextBlock
        $description.Style = $script:T4WWindow.FindResource('NoteText')
        $description.Text = [string]$category.Description
        $description.Margin = New-Object System.Windows.Thickness(0, 3, 0, 0)
        $body.Children.Add($description) | Out-Null
        [System.Windows.Controls.Grid]::SetColumn($body, 1)
        $grid.Children.Add($body) | Out-Null

        $sizeStack = New-Object System.Windows.Controls.StackPanel
        $sizeStack.MinWidth = 105
        $sizeStack.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Right
        $size = New-Object System.Windows.Controls.TextBlock
        $size.Style = $script:T4WWindow.FindResource('CellTitle')
        $size.TextAlignment = [System.Windows.TextAlignment]::Right
        $size.Text = '--'
        $sizeStack.Children.Add($size) | Out-Null
        $count = New-Object System.Windows.Controls.TextBlock
        $count.Style = $script:T4WWindow.FindResource('CellData')
        $count.TextAlignment = [System.Windows.TextAlignment]::Right
        $count.Margin = New-Object System.Windows.Thickness(0, 3, 0, 0)
        $count.Text = 'not scanned'
        $sizeStack.Children.Add($count) | Out-Null
        [System.Windows.Controls.Grid]::SetColumn($sizeStack, 2)
        $grid.Children.Add($sizeStack) | Out-Null

        $row.Child = $grid
        $list.Children.Add($row) | Out-Null
        $script:T4WCleanupRows[[string]$category.Id] = [pscustomobject]@{
            Category = $category
            Check = $check
            Size = $size
            Count = $count
        }
    }
    $panel.Children.Add($list) | Out-Null
    $script:T4WCleanupPageBuilt = $true
}

function Show-T4WCleanupPage {
    Initialize-T4WCleanupPage
    if ($null -ne $script:T4WCleanupScan) {
        if ($null -ne $script:T4WCleanupCleanButton) { $script:T4WCleanupCleanButton.IsEnabled = $true }
        if ($null -ne $script:T4WCleanupScanButton) { $script:T4WCleanupScanButton.Content = 'Scan again' }
        Update-T4WCleanupSummary
    } else {
        Update-T4WCleanupRows
        if ($null -ne $script:T4WCleanupCleanButton) { $script:T4WCleanupCleanButton.IsEnabled = $false }
        if ($null -ne $script:T4WCleanupScanButton) { $script:T4WCleanupScanButton.Content = 'Scan' }
        Set-T4WPageStat 'Scan needed'
    }
}
