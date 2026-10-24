# Pages.Overview.ps1 - part of Tweak4Windows
# Dashboard: transparent system index, live traces, security posture,
# attention items, top memory, and maintenance entry points.

$script:T4WOverviewBuilt = $false
$script:T4WOverviewRefs = @{}
$script:T4WOverviewTimer = $null
$script:T4WOverviewBootTimer = $null
$script:T4WOverviewIndexTimer = $null
$script:T4WOverviewHistory = New-Object System.Collections.ArrayList
$script:T4WOverviewSamples = 0
$script:T4WOverviewLastSampleAt = [datetime]::MinValue
$script:T4WOverviewIndexAt = [datetime]::MinValue
$script:T4WOverviewIndexPending = $false
$script:T4WOverviewLastIndex = $null
$script:T4WOverviewAnimateNextScore = $false
$script:T4WDashboardScoreTimer = $null
$script:T4WDashboardScoreStartedAt = [datetime]::MinValue
$script:T4WDashboardScoreFrom = 0
$script:T4WDashboardScoreTo = 0
$script:T4WDashboardScoreTarget = $null
$script:T4WDashboardChartWidth = 600
$script:T4WDashboardChartHeight = 110
$script:T4WDashboardHistoryMax = 30

function New-T4WDashboardVital {
    param([string]$Label)
    $cell = New-Object System.Windows.Controls.StackPanel
    $cell.Margin = New-Object System.Windows.Thickness(15, 8, 15, 2)
    $labelBlock = New-Object System.Windows.Controls.TextBlock
    $labelBlock.Style = $script:T4WWindow.FindResource('MetricLabel')
    $labelBlock.Text = $Label
    $cell.Children.Add($labelBlock) | Out-Null
    $valueBlock = New-Object System.Windows.Controls.TextBlock
    $valueBlock.Style = $script:T4WWindow.FindResource('MetricValue')
    $valueBlock.FontSize = 14
    $valueBlock.Margin = New-Object System.Windows.Thickness(0, 3, 0, 0)
    $valueBlock.Text = '--'
    $cell.Children.Add($valueBlock) | Out-Null
    return [pscustomobject]@{ Cell = $cell; Value = $valueBlock }
}

function New-T4WOverviewActionRow {
    param([string]$Title, [string]$Description, [string]$ButtonText, [scriptblock]$OnClick)
    $row = New-Object System.Windows.Controls.Border
    $row.BorderThickness = New-Object System.Windows.Thickness(0, 0, 0, 1)
    $row.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, 'LineBrush')
    $row.Background = [System.Windows.Media.Brushes]::Transparent

    $grid = New-Object System.Windows.Controls.Grid
    $grid.Margin = New-Object System.Windows.Thickness(0, 10, 0, 10)
    $colText = New-Object System.Windows.Controls.ColumnDefinition
    $colText.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
    $colButton = New-Object System.Windows.Controls.ColumnDefinition
    $colButton.Width = [System.Windows.GridLength]::Auto
    $grid.ColumnDefinitions.Add($colText)
    $grid.ColumnDefinitions.Add($colButton)

    $stack = New-Object System.Windows.Controls.StackPanel
    $titleBlock = New-Object System.Windows.Controls.TextBlock
    $titleBlock.Style = $script:T4WWindow.FindResource('CellTitle')
    $titleBlock.Text = $Title
    $stack.Children.Add($titleBlock) | Out-Null
    $descriptionBlock = New-Object System.Windows.Controls.TextBlock
    $descriptionBlock.Style = $script:T4WWindow.FindResource('NoteText')
    $descriptionBlock.Margin = New-Object System.Windows.Thickness(0, 3, 18, 0)
    $descriptionBlock.Text = $Description
    $stack.Children.Add($descriptionBlock) | Out-Null
    $grid.Children.Add($stack) | Out-Null

    $button = New-Object System.Windows.Controls.Button
    $button.Style = $script:T4WWindow.FindResource('TextButton')
    $button.Content = $ButtonText
    $button.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    $button.Margin = New-Object System.Windows.Thickness(16, 0, 0, 0)
    if ($null -ne $OnClick) { $button.Add_Click($OnClick) }
    [System.Windows.Controls.Grid]::SetColumn($button, 1)
    $grid.Children.Add($button) | Out-Null

    $row.Child = $grid
    $row.Add_MouseEnter({ param($sender, $eventArgs) $sender.Background = $script:T4WWindow.FindResource('HoverBrush') })
    $row.Add_MouseLeave({ param($sender, $eventArgs) $sender.Background = [System.Windows.Media.Brushes]::Transparent })

    return [pscustomobject]@{ Element = $row; Description = $descriptionBlock; Button = $button }
}

function New-T4WDashboardToneBrush {
    param([string]$Tone)
    switch ($Tone) {
        'good' { return 'GoodBrush' }
        'watch' { return 'AccentBrush' }
        'danger' { return 'DangerBrush' }
        default { return 'DimBrush' }
    }
}

function Update-T4WDashboardScoreScale {
    param($Score)
    if (-not $script:T4WOverviewRefs.ContainsKey('ScaleCanvas')) { return }
    $canvas = $script:T4WOverviewRefs['ScaleCanvas']
    $canvas.Children.Clear()
    $width = 600.0
    $baseline = 28.0

    $base = New-Object System.Windows.Shapes.Line
    $base.X1 = 4; $base.X2 = 596; $base.Y1 = $baseline; $base.Y2 = $baseline
    $base.SetResourceReference([System.Windows.Shapes.Shape]::StrokeProperty, 'LineStrongBrush')
    $base.StrokeThickness = 1
    $canvas.Children.Add($base) | Out-Null

    for ($i = 0; $i -le 40; $i++) {
        $x = 4.0 + (($i / 40.0) * 592.0)
        $height = if (($i % 5) -eq 0) { 10.0 } else { 5.0 }
        $tick = New-Object System.Windows.Shapes.Line
        $tick.X1 = $x; $tick.X2 = $x
        $tick.Y1 = $baseline - $height; $tick.Y2 = $baseline
        $tick.SetResourceReference([System.Windows.Shapes.Shape]::StrokeProperty, 'LineStrongBrush')
        $tick.StrokeThickness = if (($i % 5) -eq 0) { 1.0 } else { 0.75 }
        $tick.Opacity = if (($i % 5) -eq 0) { 0.9 } else { 0.45 }
        $canvas.Children.Add($tick) | Out-Null
    }

    if ($null -ne $Score) {
        $x = 4.0 + ([math]::Min(1000.0, [math]::Max(0.0, [double]$Score)) / 1000.0) * 592.0
        $marker = New-Object System.Windows.Shapes.Rectangle
        $marker.Width = 2
        $marker.Height = 20
        $marker.SetResourceReference([System.Windows.Shapes.Shape]::FillProperty, 'AccentBrush')
        [System.Windows.Controls.Canvas]::SetLeft($marker, $x - 1)
        [System.Windows.Controls.Canvas]::SetTop($marker, 10)
        $canvas.Children.Add($marker) | Out-Null

        $points = New-Object System.Windows.Media.PointCollection
        $points.Add((New-Object System.Windows.Point(($x - 4), 4)))
        $points.Add((New-Object System.Windows.Point(($x + 4), 4)))
        $points.Add((New-Object System.Windows.Point($x, 10)))
        $triangle = New-Object System.Windows.Shapes.Polygon
        $triangle.Points = $points
        $triangle.SetResourceReference([System.Windows.Shapes.Shape]::FillProperty, 'AccentBrush')
        $canvas.Children.Add($triangle) | Out-Null
    }
}

function Update-T4WDashboardGroups {
    param($Index)
    if (-not $script:T4WOverviewRefs.ContainsKey('GroupsPanel')) { return }
    $panel = $script:T4WOverviewRefs['GroupsPanel']
    $panel.Children.Clear()
    $definitions = @($script:T4WHealthIndexGroups)
    $groupResults = if ($null -ne $Index) { @($Index.Groups) } else { @() }
    foreach ($definition in $definitions) {
        $group = @($groupResults | Where-Object { $_.Id -eq $definition.Id }) | Select-Object -First 1
        $row = New-Object System.Windows.Controls.Grid
        $row.Margin = New-Object System.Windows.Thickness(0, 0, 0, 9)
        $colLabel = New-Object System.Windows.Controls.ColumnDefinition
        $colLabel.Width = [System.Windows.GridLength]::Auto
        $colTrack = New-Object System.Windows.Controls.ColumnDefinition
        $colTrack.Width = [System.Windows.GridLength]::Auto
        $colValue = New-Object System.Windows.Controls.ColumnDefinition
        $colValue.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
        $row.ColumnDefinitions.Add($colLabel)
        $row.ColumnDefinitions.Add($colTrack)
        $row.ColumnDefinitions.Add($colValue)

        $label = New-Object System.Windows.Controls.TextBlock
        $label.Style = $script:T4WWindow.FindResource('CellMeta')
        $label.Text = [string]$definition.Name
        $label.Width = 86
        $label.Margin = New-Object System.Windows.Thickness(0, 0, 8, 0)
        $row.Children.Add($label) | Out-Null

        $track = New-Object System.Windows.Controls.Border
        $track.Width = 160
        $track.Height = 3
        $track.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
        $track.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, 'LineBrush')
        $fill = New-Object System.Windows.Controls.Border
        $fill.Height = 3
        $fill.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Left
        if ($null -ne $group -and $null -ne $group.Ratio) {
            $fill.Width = [math]::Round(160.0 * [double]$group.Ratio, 1)
            if ([double]$group.Ratio -ge 0.85) { $fill.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, 'GoodBrush') }
            elseif ([double]$group.Ratio -ge 0.55) { $fill.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, 'AccentBrush') }
            else { $fill.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, 'DangerBrush') }
        } else {
            $fill.Width = 0
        }
        $track.Child = $fill
        [System.Windows.Controls.Grid]::SetColumn($track, 1)
        $row.Children.Add($track) | Out-Null

        $value = New-Object System.Windows.Controls.TextBlock
        $value.Style = $script:T4WWindow.FindResource('CellData')
        $value.TextAlignment = [System.Windows.TextAlignment]::Right
        $value.Text = if ($null -ne $group -and $null -ne $group.Points) {
            ([string]$group.Points + ' / ' + [string]$definition.Weight + $(if ($group.Coverage -lt 100) { ' *' } else { '' }))
        } else {
            '-- / ' + [string]$definition.Weight
        }
        if ($null -ne $group -and $group.Coverage -lt 100) {
            Set-T4WElementTooltip -Element $value -Text ('Only ' + [string]$group.Coverage + '% of this group was measurable.')
        }
        [System.Windows.Controls.Grid]::SetColumn($value, 2)
        $row.Children.Add($value) | Out-Null
        $panel.Children.Add($row) | Out-Null
    }
}

function Update-T4WDashboardPosture {
    param($Security)
    if (-not $script:T4WOverviewRefs.ContainsKey('PosturePanel')) { return }
    $panel = $script:T4WOverviewRefs['PosturePanel']
    $panel.Children.Clear()
    $rows = if ($null -ne $Security) { @($Security.Posture) } else {
        @(
            [pscustomobject]@{ Label = 'Antivirus'; Value = 'Checking'; Tone = 'dim'; Detail = '' },
            [pscustomobject]@{ Label = 'Firewall'; Value = 'Checking'; Tone = 'dim'; Detail = '' },
            [pscustomobject]@{ Label = 'Secure Boot'; Value = 'Checking'; Tone = 'dim'; Detail = '' },
            [pscustomobject]@{ Label = 'User Account Control'; Value = 'Checking'; Tone = 'dim'; Detail = '' },
            [pscustomobject]@{ Label = 'TPM'; Value = 'Checking'; Tone = 'dim'; Detail = '' }
        )
    }
    foreach ($postureRow in $rows) {
        $grid = New-Object System.Windows.Controls.Grid
        $grid.Margin = New-Object System.Windows.Thickness(0, 0, 0, 8)
        $colDot = New-Object System.Windows.Controls.ColumnDefinition
        $colDot.Width = [System.Windows.GridLength]::Auto
        $colLabel = New-Object System.Windows.Controls.ColumnDefinition
        $colLabel.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
        $colValue = New-Object System.Windows.Controls.ColumnDefinition
        $colValue.Width = [System.Windows.GridLength]::Auto
        $grid.ColumnDefinitions.Add($colDot)
        $grid.ColumnDefinitions.Add($colLabel)
        $grid.ColumnDefinitions.Add($colValue)

        $dot = New-Object System.Windows.Controls.Border
        $dot.Width = 5
        $dot.Height = 5
        $dot.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
        $dot.Margin = New-Object System.Windows.Thickness(0, 0, 9, 0)
        $dot.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, (New-T4WDashboardToneBrush -Tone ([string]$postureRow.Tone)))
        $grid.Children.Add($dot) | Out-Null

        $label = New-Object System.Windows.Controls.TextBlock
        $label.Style = $script:T4WWindow.FindResource('CellMeta')
        $label.FontSize = 10.5
        $label.Text = [string]$postureRow.Label
        [System.Windows.Controls.Grid]::SetColumn($label, 1)
        $grid.Children.Add($label) | Out-Null

        $value = New-Object System.Windows.Controls.TextBlock
        $value.Style = $script:T4WWindow.FindResource('CellData')
        $value.Text = [string]$postureRow.Value
        $value.TextAlignment = [System.Windows.TextAlignment]::Right
        $value.Margin = New-Object System.Windows.Thickness(10, 0, 0, 0)
        $value.MaxWidth = 130
        $value.TextWrapping = [System.Windows.TextWrapping]::Wrap
        $value.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, (New-T4WDashboardToneBrush -Tone ([string]$postureRow.Tone)))
        [System.Windows.Controls.Grid]::SetColumn($value, 2)
        $grid.Children.Add($value) | Out-Null

        if (-not [string]::IsNullOrWhiteSpace([string]$postureRow.Detail)) {
            Set-T4WElementTooltip -Element $grid -Text ([string]$postureRow.Detail)
        }
        $panel.Children.Add($grid) | Out-Null
    }
}

function Update-T4WDashboardAttention {
    param($Index)
    if (-not $script:T4WOverviewRefs.ContainsKey('AttentionPanel')) { return }
    $panel = $script:T4WOverviewRefs['AttentionPanel']
    $panel.Children.Clear()
    if ($null -eq $Index) {
        $note = New-Object System.Windows.Controls.TextBlock
        $note.Style = $script:T4WWindow.FindResource('NoteText')
        $note.Text = 'Reading stability and security signals...'
        $panel.Children.Add($note) | Out-Null
        return
    }
    $items = @($Index.Attention | Select-Object -First 4)
    if ($items.Count -eq 0) {
        $note = New-Object System.Windows.Controls.TextBlock
        $note.Style = $script:T4WWindow.FindResource('NoteText')
        $note.Text = 'No failing signals in the measured checks. Keep an eye on the live trace for transient load.'
        $note.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, 'GoodBrush')
        $panel.Children.Add($note) | Out-Null
        return
    }
    foreach ($check in $items) {
        $row = New-Object System.Windows.Controls.Border
        $row.BorderThickness = New-Object System.Windows.Thickness(0, 0, 0, 1)
        $row.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, 'LineBrush')
        $row.Padding = New-Object System.Windows.Thickness(0, 8, 0, 8)
        $grid = New-Object System.Windows.Controls.Grid
        $colRail = New-Object System.Windows.Controls.ColumnDefinition
        $colRail.Width = [System.Windows.GridLength]::Auto
        $colBody = New-Object System.Windows.Controls.ColumnDefinition
        $colBody.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
        $colPoints = New-Object System.Windows.Controls.ColumnDefinition
        $colPoints.Width = [System.Windows.GridLength]::Auto
        $grid.ColumnDefinitions.Add($colRail)
        $grid.ColumnDefinitions.Add($colBody)
        $grid.ColumnDefinitions.Add($colPoints)

        $rail = New-Object System.Windows.Controls.Border
        $rail.Width = 2
        $rail.Margin = New-Object System.Windows.Thickness(0, 1, 10, 1)
        $rail.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, $(if ([string]$check.Status -eq 'attention') { 'DangerBrush' } else { 'AccentBrush' }))
        $grid.Children.Add($rail) | Out-Null

        $body = New-Object System.Windows.Controls.StackPanel
        $title = New-Object System.Windows.Controls.TextBlock
        $title.Style = $script:T4WWindow.FindResource('CellTitle')
        $title.Text = [string]$check.Label
        $body.Children.Add($title) | Out-Null
        $meta = New-Object System.Windows.Controls.TextBlock
        $meta.Style = $script:T4WWindow.FindResource('NoteText')
        $meta.FontSize = 10.5
        $meta.Margin = New-Object System.Windows.Thickness(0, 2, 0, 0)
        $meta.Text = if (-not [string]::IsNullOrWhiteSpace([string]$check.Advice)) { [string]$check.Advice } else { [string]$check.Detail }
        $body.Children.Add($meta) | Out-Null
        [System.Windows.Controls.Grid]::SetColumn($body, 1)
        $grid.Children.Add($body) | Out-Null

        $points = New-Object System.Windows.Controls.StackPanel
        $points.VerticalAlignment = [System.Windows.VerticalAlignment]::Top
        $value = New-Object System.Windows.Controls.TextBlock
        $value.Style = $script:T4WWindow.FindResource('CellData')
        $value.Text = [string]$check.Value
        $value.TextAlignment = [System.Windows.TextAlignment]::Right
        $points.Children.Add($value) | Out-Null
        if ($null -ne $check.Score) {
            $lost = [int][math]::Round(([double]$check.Weight) * (1.0 - [double]$check.Score))
            $loss = New-Object System.Windows.Controls.TextBlock
            $loss.Style = $script:T4WWindow.FindResource('CellMeta')
            $loss.FontSize = 9.5
            $loss.Text = [string]$lost + ' points at risk'
            $loss.TextAlignment = [System.Windows.TextAlignment]::Right
            $loss.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, 'DimBrush')
            $points.Children.Add($loss) | Out-Null
        }
        [System.Windows.Controls.Grid]::SetColumn($points, 2)
        $grid.Children.Add($points) | Out-Null
        Set-T4WElementTooltip -Element $row -Text ([string]$check.Detail)
        $row.Child = $grid
        $panel.Children.Add($row) | Out-Null
    }
}

function Update-T4WDashboardChart {
    if (-not $script:T4WOverviewRefs.ContainsKey('ChartCanvas')) { return }
    $canvas = $script:T4WOverviewRefs['ChartCanvas']
    $canvas.Children.Clear()
    $width = 600.0
    $height = 110.0
    $top = 7.0
    $bottom = 103.0
    $plotHeight = $bottom - $top

    foreach ($level in @(0, 25, 50, 75, 100)) {
        $y = $bottom - (($level / 100.0) * $plotHeight)
        $line = New-Object System.Windows.Shapes.Line
        $line.X1 = 4; $line.X2 = 596; $line.Y1 = $y; $line.Y2 = $y
        $line.SetResourceReference([System.Windows.Shapes.Shape]::StrokeProperty, 'LineBrush')
        $line.StrokeThickness = 1
        $line.Opacity = if ($level -eq 0 -or $level -eq 100) { 0.7 } else { 0.35 }
        $canvas.Children.Add($line) | Out-Null
    }

    $history = @($script:T4WOverviewHistory)
    if ($history.Count -eq 0) { return }
    $count = $history.Count
    $slots = $script:T4WDashboardHistoryMax
    $step = 592.0 / ($slots - 1)
    $pointsCpu = New-Object System.Windows.Media.PointCollection
    $pointsMem = New-Object System.Windows.Media.PointCollection
    $cpuValues = @()
    $memValues = @()
    for ($i = 0; $i -lt $count; $i++) {
        $sample = $history[$i]
        $slotIndex = $slots - $count + $i
        $x = 4.0 + ($slotIndex * $step)
        if ($null -ne $sample.Cpu) {
            $y = $bottom - ([math]::Min(100.0, [math]::Max(0.0, [double]$sample.Cpu)) / 100.0) * $plotHeight
            $pointsCpu.Add((New-Object System.Windows.Point($x, $y)))
            $cpuValues += $sample.Cpu
        }
        if ($null -ne $sample.Memory) {
            $y = $bottom - ([math]::Min(100.0, [math]::Max(0.0, [double]$sample.Memory)) / 100.0) * $plotHeight
            $pointsMem.Add((New-Object System.Windows.Point($x, $y)))
            $memValues += $sample.Memory
        }
    }

    if ($pointsCpu.Count -ge 1) {
        $first = $pointsCpu[0]
        $last = $pointsCpu[$pointsCpu.Count - 1]
        $areaPoints = New-Object System.Windows.Media.PointCollection
        $areaPoints.Add((New-Object System.Windows.Point($first.X, $bottom)))
        foreach ($point in $pointsCpu) { $areaPoints.Add($point) }
        $areaPoints.Add((New-Object System.Windows.Point($last.X, $bottom)))
        $area = New-Object System.Windows.Shapes.Polygon
        $area.Points = $areaPoints
        $area.SetResourceReference([System.Windows.Shapes.Shape]::FillProperty, 'AccentBrush')
        $area.Opacity = 0.09
        $canvas.Children.Add($area) | Out-Null
    }
    if ($pointsMem.Count -ge 1) {
        $memoryLine = New-Object System.Windows.Shapes.Polyline
        $memoryLine.Points = $pointsMem
        $memoryLine.SetResourceReference([System.Windows.Shapes.Shape]::StrokeProperty, 'TextBrush')
        $memoryLine.StrokeThickness = 1.1
        $memoryLine.Opacity = 0.58
        $dash = New-Object System.Windows.Media.DoubleCollection
        $dash.Add(2); $dash.Add(2)
        $memoryLine.StrokeDashArray = $dash
        $canvas.Children.Add($memoryLine) | Out-Null
    }
    if ($pointsCpu.Count -ge 1) {
        $cpuLine = New-Object System.Windows.Shapes.Polyline
        $cpuLine.Points = $pointsCpu
        $cpuLine.SetResourceReference([System.Windows.Shapes.Shape]::StrokeProperty, 'AccentBrush')
        $cpuLine.StrokeThickness = 1.6
        $canvas.Children.Add($cpuLine) | Out-Null
    }
    foreach ($pair in @(
        @{ Points = $pointsCpu; Brush = 'AccentBrush' },
        @{ Points = $pointsMem; Brush = 'TextBrush' }
    )) {
        $pointCollection = $pair.Points
        if ($pointCollection.Count -gt 0) {
            $lastPoint = $pointCollection[$pointCollection.Count - 1]
            $dot = New-Object System.Windows.Shapes.Ellipse
            $dot.Width = 4
            $dot.Height = 4
            $dot.SetResourceReference([System.Windows.Shapes.Shape]::FillProperty, [string]$pair.Brush)
            [System.Windows.Controls.Canvas]::SetLeft($dot, $lastPoint.X - 2)
            [System.Windows.Controls.Canvas]::SetTop($dot, $lastPoint.Y - 2)
            $canvas.Children.Add($dot) | Out-Null
        }
    }

    $latestCpu = if ($cpuValues.Count -gt 0) { [double]$cpuValues[$cpuValues.Count - 1] } else { $null }
    $latestMem = if ($memValues.Count -gt 0) { [double]$memValues[$memValues.Count - 1] } else { $null }
    if ($script:T4WOverviewRefs.ContainsKey('CpuLegend')) {
        $script:T4WOverviewRefs['CpuLegend'].Text = if ($null -ne $latestCpu) { ('CPU  {0:0}%' -f $latestCpu) } else { 'CPU  --' }
    }
    if ($script:T4WOverviewRefs.ContainsKey('MemLegend')) {
        $script:T4WOverviewRefs['MemLegend'].Text = if ($null -ne $latestMem) { ('Memory  {0:0}%' -f $latestMem) } else { 'Memory  --' }
    }
    if ($script:T4WOverviewRefs.ContainsKey('ChartHint')) {
        $script:T4WOverviewRefs['ChartHint'].Text = if ($history.Count -lt 5) {
            'Collecting the 60-second trace. Samples arrive every two seconds.'
        } elseif ($null -ne $latestCpu) {
            'Solid amber is processor load; dashed bone is physical memory in use. Samples every two seconds.'
        } else {
            'Processor counter unavailable. The dashed trace is memory in use; samples every two seconds.'
        }
    }
}

function Update-T4WOverviewMetrics {
    if (-not $script:T4WOverviewBuilt) { return }
    $snapshot = Get-T4WHealthSnapshot
    $script:T4WOverviewSamples++

    $uptime = $script:T4WOverviewRefs['Uptime']
    if ($null -ne $uptime) { $uptime.Value.Text = [string]$snapshot.Uptime }
    $processes = $script:T4WOverviewRefs['Processes']
    if ($null -ne $processes) { $processes.Value.Text = [string]$snapshot.ProcessCount }
    $memory = $script:T4WOverviewRefs['MemoryFree']
    if ($null -ne $memory) {
        if ([long]$snapshot.TotalMemory -gt 0) {
            $percent = [math]::Round(([double]$snapshot.FreeMemory / [double]$snapshot.TotalMemory) * 100)
            $memory.Value.Text = (Format-T4WBytes -Bytes ([long]$snapshot.FreeMemory) + ' / ' + $percent + '%')
        } else { $memory.Value.Text = '--' }
    }
    $disk = $script:T4WOverviewRefs['DiskFree']
    if ($null -ne $disk) {
        if ([long]$snapshot.DiskTotal -gt 0) {
            $percent = [math]::Round(([double]$snapshot.DiskFree / [double]$snapshot.DiskTotal) * 100)
            $disk.Value.Text = (Format-T4WBytes -Bytes ([long]$snapshot.DiskFree) + ' / ' + $percent + '%')
        } else { $disk.Value.Text = '--' }
    }

    $cpu = $snapshot.CpuPercent
    $memUsed = $null
    if ([long]$snapshot.TotalMemory -gt 0) {
        $memUsed = ([double]$snapshot.UsedMemory / [double]$snapshot.TotalMemory) * 100.0
    }
    $script:T4WOverviewHistory.Add([pscustomobject]@{ Cpu = $cpu; Memory = $memUsed }) | Out-Null
    while ($script:T4WOverviewHistory.Count -gt $script:T4WDashboardHistoryMax) {
        $script:T4WOverviewHistory.RemoveAt(0)
    }
    $script:T4WOverviewLastSampleAt = Get-Date
    Update-T4WDashboardChart

    $processPanel = $script:T4WOverviewRefs['ProcessPanel']
    if ($null -ne $processPanel) {
        $processPanel.Children.Clear()
        $top = @($snapshot.TopProcesses)
        $max = 1L
        foreach ($process in $top) { if ([long]$process.WorkingSet -gt $max) { $max = [long]$process.WorkingSet } }
        foreach ($process in $top) {
            $row = New-Object System.Windows.Controls.StackPanel
            $row.Margin = New-Object System.Windows.Thickness(0, 0, 0, 8)
            $line = New-Object System.Windows.Controls.Grid
            $colName = New-Object System.Windows.Controls.ColumnDefinition
            $colName.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
            $colMem = New-Object System.Windows.Controls.ColumnDefinition
            $colMem.Width = [System.Windows.GridLength]::Auto
            $line.ColumnDefinitions.Add($colName)
            $line.ColumnDefinitions.Add($colMem)
            $name = New-Object System.Windows.Controls.TextBlock
            $name.Style = $script:T4WWindow.FindResource('CellMeta')
            $name.Text = [string]$process.Name
            $line.Children.Add($name) | Out-Null
            $memoryValue = New-Object System.Windows.Controls.TextBlock
            $memoryValue.Style = $script:T4WWindow.FindResource('CellData')
            $memoryValue.Text = Format-T4WBytes -Bytes ([long]$process.WorkingSet)
            [System.Windows.Controls.Grid]::SetColumn($memoryValue, 1)
            $line.Children.Add($memoryValue) | Out-Null
            $row.Children.Add($line) | Out-Null

            $track = New-Object System.Windows.Controls.Border
            $track.Height = 2
            $track.Width = 160
            $track.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Left
            $track.Margin = New-Object System.Windows.Thickness(0, 3, 0, 0)
            $track.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, 'LineBrush')
            $fill = New-Object System.Windows.Controls.Border
            $fill.Height = 2
            $fill.Width = [math]::Round(160 * ([double]$process.WorkingSet / [double]$max), 1)
            $fill.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Left
            $fill.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, 'AccentBrush')
            $fill.Opacity = 0.7
            $track.Child = $fill
            $row.Children.Add($track) | Out-Null
            $processPanel.Children.Add($row) | Out-Null
        }
        if ($top.Count -eq 0) {
            $none = New-Object System.Windows.Controls.TextBlock
            $none.Style = $script:T4WWindow.FindResource('NoteText')
            $none.Text = 'No process data available.'
            $processPanel.Children.Add($none) | Out-Null
        }
    }

    Set-T4WPageStat ('updated ' + (Get-Date).ToString('HH:mm'))
}

function Get-T4WDashboardCpuAverage {
    param([int]$Samples = 15)
    $values = @($script:T4WOverviewHistory | ForEach-Object { $_.Cpu } | Where-Object { $null -ne $_ } | Select-Object -Last $Samples)
    if ($values.Count -lt 3) { return $null }
    if ($values.Count -lt 8) {
        # During initial calibration one page-build spike should not define the
        # score. The median is more stable than a three-sample mean.
        $sorted = @($values | Sort-Object)
        return [double]$sorted[[int][math]::Floor($sorted.Count / 2)]
    }
    return [double](($values | Measure-Object -Average).Average)
}

function Stop-T4WDashboardScoreAnimation {
    if ($null -ne $script:T4WDashboardScoreTimer) {
        try { $script:T4WDashboardScoreTimer.Stop() } catch { }
        $script:T4WDashboardScoreTimer = $null
    }
}

function Start-T4WDashboardScoreAnimation {
    param([System.Windows.Controls.TextBlock]$Target, [int]$From, [int]$To)

    if ($null -eq $Target) { return }
    if ($From -eq $To) {
        $Target.Text = [string]$To
        return
    }

    Stop-T4WDashboardScoreAnimation
    $script:T4WDashboardScoreStartedAt = Get-Date
    $script:T4WDashboardScoreFrom = $From
    $script:T4WDashboardScoreTo = $To
    $script:T4WDashboardScoreTarget = $Target
    $Target.Text = [string]$From
    $timer = New-Object System.Windows.Threading.DispatcherTimer
    $timer.Interval = [TimeSpan]::FromMilliseconds(16)
    $timer.Add_Tick({
        $target = $script:T4WDashboardScoreTarget
        if ($null -eq $target) {
            Stop-T4WDashboardScoreAnimation
            return
        }
        $elapsed = ((Get-Date) - $script:T4WDashboardScoreStartedAt).TotalMilliseconds
        $progress = [math]::Min(1.0, $elapsed / 560.0)
        $eased = 1.0 - [math]::Pow(1.0 - $progress, 3.0)
        $value = [int][math]::Round($script:T4WDashboardScoreFrom + (($script:T4WDashboardScoreTo - $script:T4WDashboardScoreFrom) * $eased))
        $target.Text = [string]$value
        if ($progress -ge 1.0) {
            $target.Text = [string]$script:T4WDashboardScoreTo
            $script:T4WDashboardScoreTarget = $null
            Stop-T4WDashboardScoreAnimation
        }
    })
    $script:T4WDashboardScoreTimer = $timer
    $timer.Start()
}

function Update-T4WDashboardIndex {
    param($Index, [switch]$Force, [switch]$UseSnapshotCpu, [object]$CpuPercent = $null)
    if ($null -eq $Index) {
        $Index = Get-T4WSystemHealthIndex -Force:$Force -UseSnapshotCpu:$UseSnapshotCpu -CpuPercent $CpuPercent
    }
    $script:T4WOverviewLastIndex = $Index
    $script:T4WOverviewIndexAt = [datetime]$Index.GeneratedAt
    $script:T4WOverviewIndexPending = $false

    if ($script:T4WOverviewRefs.ContainsKey('ScoreValue')) {
        $scoreBlock = $script:T4WOverviewRefs['ScoreValue']
        $previousText = [string]$scoreBlock.Text
        $targetText = if ($null -ne $Index.Score) { [string]$Index.Score } else { '--' }
        if ($null -ne $Index.Score -and $script:T4WOverviewAnimateNextScore -and (Test-T4WAnimationsEnabled)) {
            $from = 0
            if ($previousText -match '^\d+$') { $from = [int]$previousText }
            $script:T4WOverviewAnimateNextScore = $false
            Start-T4WDashboardScoreAnimation -Target $scoreBlock -From $from -To ([int]$Index.Score)
        } else {
            Stop-T4WDashboardScoreAnimation
            $scoreBlock.Text = $targetText
            if ($null -ne $Index.Score) { $script:T4WOverviewAnimateNextScore = $false }
        }
    }
    if ($script:T4WOverviewRefs.ContainsKey('Grade')) {
        $grade = if ($null -ne $Index.Score) { [string]$Index.Grade } else { 'Unavailable' }
        $script:T4WOverviewRefs['Grade'].Text = $grade
        $tone = if ($null -eq $Index.Score) { 'DimBrush' } elseif ($Index.Score -ge 800) { 'GoodBrush' } elseif ($Index.Score -ge 600) { 'AccentBrush' } else { 'DangerBrush' }
        $script:T4WOverviewRefs['Grade'].SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, $tone)
    }
    if ($script:T4WOverviewRefs.ContainsKey('Coverage')) {
        $coverage = [int]$Index.Coverage
        $script:T4WOverviewRefs['Coverage'].Text = if ($coverage -ge 100) { 'Full measurement' } else { ('Coverage ' + $coverage + '%') }
    }
    if ($script:T4WOverviewRefs.ContainsKey('ScoreNote')) {
        $when = ([datetime]$Index.GeneratedAt).ToString('HH:mm')
        $script:T4WOverviewRefs['ScoreNote'].Text = if ($Index.IsPartial) {
            ('Measured at ' + $when + '. Unavailable checks are excluded; the reading is partial.')
        } else {
            ('Measured at ' + $when + '. All 1,000 weight points are represented.')
        }
    }
    Update-T4WDashboardScoreScale -Score $Index.Score
    Update-T4WDashboardGroups -Index $Index
    Update-T4WDashboardPosture -Security $Index.Security
    Update-T4WDashboardAttention -Index $Index
    Set-T4WPageStat ('measured ' + ([datetime]$Index.GeneratedAt).ToString('HH:mm'))
}

function Update-T4WOverviewCounts {
    if (-not $script:T4WOverviewBuilt) { return }
    try {
        $startup = Get-T4WStartupSummary
        if ($script:T4WOverviewRefs.ContainsKey('StartupDesc')) {
            $script:T4WOverviewRefs['StartupDesc'].Text = ([string]$startup.Active + ' active startup entries; ' + [string]$startup.Disabled + ' disabled and backed up.')
        }
    } catch { }
    try {
        $programCount = @(Get-T4WInstalledPrograms).Count
        if ($script:T4WOverviewRefs.ContainsKey('UninstallDesc')) {
            $script:T4WOverviewRefs['UninstallDesc'].Text = ([string]$programCount + ' installed programs, plus Windows apps and leftover scanning.')
        }
    } catch { }
    $tracked = Get-T4WBaselineCount
    if ($script:T4WOverviewRefs.ContainsKey('TweaksDesc')) {
        if ($tracked -gt 0) { $script:T4WOverviewRefs['TweaksDesc'].Text = ([string]$tracked + ' tracked change(s) can be restored exactly.') }
        else { $script:T4WOverviewRefs['TweaksDesc'].Text = 'No tracked changes. Reversible settings and the quarantine live in Tools.' }
    }
    if ($script:T4WOverviewRefs.ContainsKey('CleanupDesc')) {
        $lastAt = [string](Get-T4WPref -Name 'LastCleanupAt' -Default '')
        $lastBytes = [long](Get-T4WPref -Name 'LastCleanupBytes' -Default 0)
        if (-not [string]::IsNullOrWhiteSpace($lastAt)) {
            $when = $lastAt
            try { $when = ([datetime]::Parse($lastAt)).ToString('MMM d, HH:mm') } catch { }
            $script:T4WOverviewRefs['CleanupDesc'].Text = ('Last cleanup freed ' + (Format-T4WBytes -Bytes $lastBytes) + ' on ' + $when + '. Open to scan again.')
        } else {
            $script:T4WOverviewRefs['CleanupDesc'].Text = 'Preview temporary files, browser caches, and other safe locations before deleting.'
        }
    }
}

function Update-T4WOverviewTheme {
    if (-not $script:T4WOverviewBuilt) { return }
    Update-T4WDashboardChart
    if ($null -ne $script:T4WOverviewLastIndex) {
        Update-T4WDashboardScoreScale -Score $script:T4WOverviewLastIndex.Score
        Update-T4WDashboardGroups -Index $script:T4WOverviewLastIndex
        Update-T4WDashboardPosture -Security $script:T4WOverviewLastIndex.Security
        Update-T4WDashboardAttention -Index $script:T4WOverviewLastIndex
    } else {
        Update-T4WDashboardScoreScale -Score $null
        Update-T4WDashboardGroups -Index $null
        Update-T4WDashboardPosture -Security $null
        Update-T4WDashboardAttention -Index $null
    }
}

function Show-T4WHealthMethod {
    $detail = 'Groups and weights:' + [Environment]::NewLine +
        'Performance 250 (CPU 100, memory 80, disk 70)' + [Environment]::NewLine +
        'Stability 300 (critical events 150, unexpected shutdowns 150)' + [Environment]::NewLine +
        'Security 250 (antivirus 90, firewall 80, UAC 40, Secure Boot 40)' + [Environment]::NewLine +
        'Maintenance 200 (pending restart 100, storage health 100)' + [Environment]::NewLine +
        'Processor load is taken from a recent live-trace window for rechecks; the first reading uses the median of its first samples.' + [Environment]::NewLine +
        'Missing checks are excluded and coverage is shown. Thresholds and limits are described in README.md.'
    Show-T4WInfo -Title 'How the system index works' -Message 'The index is a weighted health reading from 0 to 1000. It is a diagnostic heuristic, not a hardware benchmark.' -Detail $detail
}

function Open-T4WWindowsSecurity {
    try {
        Start-Process -FilePath 'windowsdefender://' -ErrorAction Stop | Out-Null
    } catch {
        Show-T4WInfo -Title 'Windows Security did not open' -Message 'Open Windows Security from the Start menu to review protection status.' -Detail $_.Exception.Message
    }
}

function Initialize-T4WOverviewPage {
    if ($script:T4WOverviewBuilt) { return }
    $panel = $script:T4WWindow.FindName('OverviewPanel')
    if ($null -eq $panel) { return }
    $panel.Children.Clear()
    $script:T4WOverviewRefs = @{}

    # ------------------------------------------------------------------
    # Score plate and security posture
    # ------------------------------------------------------------------
    $topGrid = New-Object System.Windows.Controls.Grid
    $colScore = New-Object System.Windows.Controls.ColumnDefinition
    $colScore.Width = New-Object System.Windows.GridLength(2.1, [System.Windows.GridUnitType]::Star)
    $colPosture = New-Object System.Windows.Controls.ColumnDefinition
    $colPosture.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
    $topGrid.ColumnDefinitions.Add($colScore)
    $topGrid.ColumnDefinitions.Add($colPosture)

    $scoreBorder = New-Object System.Windows.Controls.Border
    $scoreBorder.CornerRadius = New-Object System.Windows.CornerRadius(2)
    $scoreBorder.BorderThickness = New-Object System.Windows.Thickness(1)
    $scoreBorder.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, 'LineBrush')
    $scoreBorder.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, 'SurfaceBrush')
    $scoreBorder.Padding = New-Object System.Windows.Thickness(20, 16, 20, 14)
    $scoreBorder.Margin = New-Object System.Windows.Thickness(0, 0, 22, 0)
    $scoreStack = New-Object System.Windows.Controls.StackPanel

    $scoreHeader = New-Object System.Windows.Controls.Grid
    $scoreHeaderLabel = New-Object System.Windows.Controls.TextBlock
    $scoreHeaderLabel.Style = $script:T4WWindow.FindResource('InstrumentCaption')
    $scoreHeaderLabel.Text = 'System index'
    $scoreHeader.Children.Add($scoreHeaderLabel) | Out-Null
    $methodButton = New-Object System.Windows.Controls.Button
    $methodButton.Style = $script:T4WWindow.FindResource('TextButton')
    $methodButton.Content = 'How it is scored'
    $methodButton.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Right
    $methodButton.FontSize = 10.5
    $methodButton.Add_Click({ Show-T4WHealthMethod })
    [System.Windows.Controls.Grid]::SetColumn($methodButton, 1)
    $scoreHeader.ColumnDefinitions.Add((New-Object System.Windows.Controls.ColumnDefinition))
    $scoreHeader.ColumnDefinitions.Add((New-Object System.Windows.Controls.ColumnDefinition))
    $scoreHeader.ColumnDefinitions[0].Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
    $scoreHeader.ColumnDefinitions[1].Width = [System.Windows.GridLength]::Auto
    $scoreHeader.Children.Add($methodButton) | Out-Null
    $scoreStack.Children.Add($scoreHeader) | Out-Null

    $scoreRow = New-Object System.Windows.Controls.Grid
    $scoreRow.Margin = New-Object System.Windows.Thickness(0, 3, 0, 0)
    $scoreColValue = New-Object System.Windows.Controls.ColumnDefinition
    $scoreColValue.Width = [System.Windows.GridLength]::Auto
    $scoreColGrade = New-Object System.Windows.Controls.ColumnDefinition
    $scoreColGrade.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
    $scoreRow.ColumnDefinitions.Add($scoreColValue)
    $scoreRow.ColumnDefinitions.Add($scoreColGrade)

    $valueStack = New-Object System.Windows.Controls.StackPanel
    $valueStack.Orientation = [System.Windows.Controls.Orientation]::Horizontal
    $scoreValue = New-Object System.Windows.Controls.TextBlock
    $scoreValue.Style = $script:T4WWindow.FindResource('ScoreValue')
    $scoreValue.Text = '--'
    $valueStack.Children.Add($scoreValue) | Out-Null
    $denominator = New-Object System.Windows.Controls.TextBlock
    $denominator.Style = $script:T4WWindow.FindResource('ScoreDenom')
    $denominator.Text = '/ 1000'
    $valueStack.Children.Add($denominator) | Out-Null
    $scoreRow.Children.Add($valueStack) | Out-Null

    $gradeStack = New-Object System.Windows.Controls.StackPanel
    $gradeStack.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Right
    $gradeStack.VerticalAlignment = [System.Windows.VerticalAlignment]::Bottom
    $gradeStack.Margin = New-Object System.Windows.Thickness(18, 0, 0, 2)
    $gradeText = New-Object System.Windows.Controls.TextBlock
    $gradeText.Style = $script:T4WWindow.FindResource('GradeText')
    $gradeText.Text = 'Measuring'
    $gradeText.TextAlignment = [System.Windows.TextAlignment]::Right
    $gradeStack.Children.Add($gradeText) | Out-Null
    $coverageText = New-Object System.Windows.Controls.TextBlock
    $coverageText.Style = $script:T4WWindow.FindResource('InstrumentCaption')
    $coverageText.Text = 'Waiting for samples'
    $coverageText.TextAlignment = [System.Windows.TextAlignment]::Right
    $coverageText.Margin = New-Object System.Windows.Thickness(0, 2, 0, 0)
    $gradeStack.Children.Add($coverageText) | Out-Null
    [System.Windows.Controls.Grid]::SetColumn($gradeStack, 1)
    $scoreRow.Children.Add($gradeStack) | Out-Null
    $scoreStack.Children.Add($scoreRow) | Out-Null

    $scaleHolder = New-Object System.Windows.Controls.StackPanel
    $scaleHolder.Margin = New-Object System.Windows.Thickness(0, 8, 0, 1)
    $scaleCanvas = New-Object System.Windows.Controls.Canvas
    $scaleCanvas.Width = 600
    $scaleCanvas.Height = 36
    $scaleViewbox = New-Object System.Windows.Controls.Viewbox
    $scaleViewbox.Stretch = [System.Windows.Media.Stretch]::Fill
    $scaleViewbox.Height = 36
    $scaleViewbox.Child = $scaleCanvas
    $scaleHolder.Children.Add($scaleViewbox) | Out-Null
    $scaleLabels = New-Object System.Windows.Controls.Grid
    foreach ($i in 0..4) {
        $label = New-Object System.Windows.Controls.TextBlock
        $label.Style = $script:T4WWindow.FindResource('ChartLabel')
        $label.Text = [string]($i * 250)
        if ($i -eq 0) { $label.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Left }
        elseif ($i -eq 4) { $label.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Right }
        else { $label.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Center }
        $column = New-Object System.Windows.Controls.ColumnDefinition
        $column.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
        $scaleLabels.ColumnDefinitions.Add($column)
        [System.Windows.Controls.Grid]::SetColumn($label, $i)
        $scaleLabels.Children.Add($label) | Out-Null
    }
    $scaleHolder.Children.Add($scaleLabels) | Out-Null
    $scoreStack.Children.Add($scaleHolder) | Out-Null

    $groupsPanel = New-Object System.Windows.Controls.StackPanel
    $groupsPanel.Margin = New-Object System.Windows.Thickness(0, 9, 0, 0)
    $scoreStack.Children.Add($groupsPanel) | Out-Null

    $scoreNote = New-Object System.Windows.Controls.TextBlock
    $scoreNote.Style = $script:T4WWindow.FindResource('InstrumentCaption')
    $scoreNote.Margin = New-Object System.Windows.Thickness(0, 4, 0, 0)
    $scoreNote.Text = 'A weighted health reading from local measurements. It is not a benchmark.'
    $scoreStack.Children.Add($scoreNote) | Out-Null

    $scoreFooter = New-Object System.Windows.Controls.Grid
    $scoreFooter.Margin = New-Object System.Windows.Thickness(0, 8, 0, 0)
    $footerColLeft = New-Object System.Windows.Controls.ColumnDefinition
    $footerColLeft.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
    $footerColRight = New-Object System.Windows.Controls.ColumnDefinition
    $footerColRight.Width = [System.Windows.GridLength]::Auto
    $scoreFooter.ColumnDefinitions.Add($footerColLeft)
    $scoreFooter.ColumnDefinitions.Add($footerColRight)
    $recheckButton = New-Object System.Windows.Controls.Button
    $recheckButton.Style = $script:T4WWindow.FindResource('TextButton')
    $recheckButton.Content = 'Recheck index'
    $recheckButton.FontSize = 10.5
    $recheckButton.Add_Click({
        $cpuAverage = Get-T4WDashboardCpuAverage
        if ($null -ne $cpuAverage) {
            Update-T4WDashboardIndex -Force -CpuPercent $cpuAverage
        } else {
            Update-T4WDashboardIndex -Force -UseSnapshotCpu:($script:T4WOverviewSamples -ge 2)
        }
        Set-T4WStatusMessage 'System index rechecked.'
    })
    [System.Windows.Controls.Grid]::SetColumn($recheckButton, 1)
    $scoreFooter.Children.Add($recheckButton) | Out-Null
    $scoreStack.Children.Add($scoreFooter) | Out-Null

    $scoreBorder.Child = $scoreStack
    $topGrid.Children.Add($scoreBorder) | Out-Null

    $postureBorder = New-Object System.Windows.Controls.Border
    $postureBorder.CornerRadius = New-Object System.Windows.CornerRadius(2)
    $postureBorder.BorderThickness = New-Object System.Windows.Thickness(1)
    $postureBorder.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, 'LineBrush')
    $postureBorder.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, 'SurfaceBrush')
    $postureBorder.Padding = New-Object System.Windows.Thickness(16, 16, 16, 14)
    $postureStack = New-Object System.Windows.Controls.StackPanel
    $postureTitle = New-Object System.Windows.Controls.TextBlock
    $postureTitle.Style = $script:T4WWindow.FindResource('GroupTitle')
    $postureTitle.FontSize = 14
    $postureTitle.Text = 'Security posture'
    $postureStack.Children.Add($postureTitle) | Out-Null
    $postureNote = New-Object System.Windows.Controls.TextBlock
    $postureNote.Style = $script:T4WWindow.FindResource('InstrumentCaption')
    $postureNote.Text = 'Read-only checks reported by Windows.'
    $postureNote.Margin = New-Object System.Windows.Thickness(0, 3, 0, 11)
    $postureStack.Children.Add($postureNote) | Out-Null
    $posturePanel = New-Object System.Windows.Controls.StackPanel
    $postureStack.Children.Add($posturePanel) | Out-Null
    $postureLink = New-Object System.Windows.Controls.Button
    $postureLink.Style = $script:T4WWindow.FindResource('TextButton')
    $postureLink.Content = 'Open Windows Security'
    $postureLink.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Left
    $postureLink.FontSize = 10.5
    $postureLink.Margin = New-Object System.Windows.Thickness(0, 6, 0, 0)
    $postureLink.Add_Click({ Open-T4WWindowsSecurity })
    $postureStack.Children.Add($postureLink) | Out-Null
    $postureBorder.Child = $postureStack
    [System.Windows.Controls.Grid]::SetColumn($postureBorder, 1)
    $topGrid.Children.Add($postureBorder) | Out-Null
    $panel.Children.Add($topGrid) | Out-Null

    # ------------------------------------------------------------------
    # Live performance trace
    # ------------------------------------------------------------------
    $traceBorder = New-Object System.Windows.Controls.Border
    $traceBorder.CornerRadius = New-Object System.Windows.CornerRadius(2)
    $traceBorder.BorderThickness = New-Object System.Windows.Thickness(1)
    $traceBorder.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, 'LineBrush')
    $traceBorder.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, 'SurfaceBrush')
    $traceBorder.Padding = New-Object System.Windows.Thickness(18, 14, 18, 6)
    $traceBorder.Margin = New-Object System.Windows.Thickness(0, 22, 0, 0)
    $traceStack = New-Object System.Windows.Controls.StackPanel

    $traceHeader = New-Object System.Windows.Controls.Grid
    $traceTitle = New-Object System.Windows.Controls.TextBlock
    $traceTitle.Style = $script:T4WWindow.FindResource('GroupTitle')
    $traceTitle.FontSize = 15
    $traceTitle.Text = 'Live performance'
    $traceHeader.Children.Add($traceTitle) | Out-Null
    $legend = New-Object System.Windows.Controls.StackPanel
    $legend.Orientation = [System.Windows.Controls.Orientation]::Horizontal
    $legend.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Right
    $legend.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    $cpuSwatch = New-Object System.Windows.Controls.Border
    $cpuSwatch.Width = 9; $cpuSwatch.Height = 2
    $cpuSwatch.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, 'AccentBrush')
    $cpuSwatch.Margin = New-Object System.Windows.Thickness(0, 0, 6, 0)
    $legend.Children.Add($cpuSwatch) | Out-Null
    $cpuLegend = New-Object System.Windows.Controls.TextBlock
    $cpuLegend.Style = $script:T4WWindow.FindResource('CellData')
    $cpuLegend.Text = 'CPU  --'
    $cpuLegend.Margin = New-Object System.Windows.Thickness(0, 0, 20, 0)
    $legend.Children.Add($cpuLegend) | Out-Null
    $memSwatch = New-Object System.Windows.Controls.Border
    $memSwatch.Width = 12; $memSwatch.Height = 1
    $memSwatch.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, 'TextBrush')
    $memSwatch.Margin = New-Object System.Windows.Thickness(0, 0, 6, 0)
    $legend.Children.Add($memSwatch) | Out-Null
    $memLegend = New-Object System.Windows.Controls.TextBlock
    $memLegend.Style = $script:T4WWindow.FindResource('CellData')
    $memLegend.Text = 'Memory  --'
    $legend.Children.Add($memLegend) | Out-Null
    [System.Windows.Controls.Grid]::SetColumn($legend, 1)
    $traceHeader.ColumnDefinitions.Add((New-Object System.Windows.Controls.ColumnDefinition))
    $traceHeader.ColumnDefinitions.Add((New-Object System.Windows.Controls.ColumnDefinition))
    $traceHeader.ColumnDefinitions[0].Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
    $traceHeader.ColumnDefinitions[1].Width = [System.Windows.GridLength]::Auto
    $traceHeader.Children.Add($legend) | Out-Null
    $traceStack.Children.Add($traceHeader) | Out-Null

    $chartGrid = New-Object System.Windows.Controls.Grid
    $chartGrid.Margin = New-Object System.Windows.Thickness(0, 10, 0, 0)
    $chartColLabels = New-Object System.Windows.Controls.ColumnDefinition
    $chartColLabels.Width = [System.Windows.GridLength]::Auto
    $chartColPlot = New-Object System.Windows.Controls.ColumnDefinition
    $chartColPlot.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
    $chartGrid.ColumnDefinitions.Add($chartColLabels)
    $chartGrid.ColumnDefinitions.Add($chartColPlot)
    $yLabels = New-Object System.Windows.Controls.Grid
    $yLabels.Width = 32
    $yLabels.Margin = New-Object System.Windows.Thickness(0, 0, 8, 0)
    foreach ($spec in @(
        @{ Text = '100'; Vertical = 'Top' },
        @{ Text = '50'; Vertical = 'Center' },
        @{ Text = '0'; Vertical = 'Bottom' }
    )) {
        $label = New-Object System.Windows.Controls.TextBlock
        $label.Style = $script:T4WWindow.FindResource('ChartLabel')
        $label.Text = [string]$spec.Text
        $label.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Right
        $label.VerticalAlignment = [System.Windows.VerticalAlignment]$spec.Vertical
        $yLabels.Children.Add($label) | Out-Null
    }
    $chartGrid.Children.Add($yLabels) | Out-Null
    $chartCanvas = New-Object System.Windows.Controls.Canvas
    $chartCanvas.Width = 600
    $chartCanvas.Height = 110
    $chartViewbox = New-Object System.Windows.Controls.Viewbox
    $chartViewbox.Stretch = [System.Windows.Media.Stretch]::Fill
    $chartViewbox.Height = 110
    $chartViewbox.Child = $chartCanvas
    [System.Windows.Controls.Grid]::SetColumn($chartViewbox, 1)
    $chartGrid.Children.Add($chartViewbox) | Out-Null
    $traceStack.Children.Add($chartGrid) | Out-Null

    $xLabels = New-Object System.Windows.Controls.Grid
    $xLabels.Margin = New-Object System.Windows.Thickness(40, 2, 2, 0)
    $xLeft = New-Object System.Windows.Controls.TextBlock
    $xLeft.Style = $script:T4WWindow.FindResource('ChartLabel')
    $xLeft.Text = '60 seconds ago'
    $xLabels.Children.Add($xLeft) | Out-Null
    $xRight = New-Object System.Windows.Controls.TextBlock
    $xRight.Style = $script:T4WWindow.FindResource('ChartLabel')
    $xRight.Text = 'now'
    $xRight.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Right
    $xLabels.Children.Add($xRight) | Out-Null
    $traceStack.Children.Add($xLabels) | Out-Null

    $chartHint = New-Object System.Windows.Controls.TextBlock
    $chartHint.Style = $script:T4WWindow.FindResource('InstrumentCaption')
    $chartHint.Margin = New-Object System.Windows.Thickness(40, 4, 2, 0)
    $chartHint.Text = 'Collecting the 60-second trace.'
    $traceStack.Children.Add($chartHint) | Out-Null

    $vitalsLine = New-Object System.Windows.Controls.Border
    $vitalsLine.BorderThickness = New-Object System.Windows.Thickness(0, 1, 0, 0)
    $vitalsLine.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, 'LineBrush')
    $vitalsLine.Margin = New-Object System.Windows.Thickness(0, 10, 0, 0)
    $vitalsGrid = New-Object System.Windows.Controls.Grid
    $vitalCells = @(
        (New-T4WDashboardVital -Label 'Uptime'),
        (New-T4WDashboardVital -Label 'Processes'),
        (New-T4WDashboardVital -Label 'Memory available'),
        (New-T4WDashboardVital -Label 'System drive free')
    )
    for ($i = 0; $i -lt $vitalCells.Count; $i++) {
        $cell = $vitalCells[$i].Cell
        if ($i -gt 0) {
            $cell.Margin = New-Object System.Windows.Thickness(15, 8, 15, 2)
            $cellBorder = New-Object System.Windows.Controls.Border
            $cellBorder.BorderThickness = New-Object System.Windows.Thickness(1, 0, 0, 0)
            $cellBorder.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, 'LineBrush')
            $cellBorder.Child = $cell
            $vitalsGrid.Children.Add($cellBorder) | Out-Null
        } else {
            $vitalsGrid.Children.Add($cell) | Out-Null
        }
        $column = New-Object System.Windows.Controls.ColumnDefinition
        $column.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
        $vitalsGrid.ColumnDefinitions.Add($column)
        [System.Windows.Controls.Grid]::SetColumn($vitalsGrid.Children[$i], $i)
    }
    $vitalsLine.Child = $vitalsGrid
    $traceStack.Children.Add($vitalsLine) | Out-Null
    $traceBorder.Child = $traceStack
    $panel.Children.Add($traceBorder) | Out-Null

    # ------------------------------------------------------------------
    # Attention and top memory
    # ------------------------------------------------------------------
    $lowerGrid = New-Object System.Windows.Controls.Grid
    $lowerGrid.Margin = New-Object System.Windows.Thickness(0, 24, 0, 0)
    $leftCol = New-Object System.Windows.Controls.ColumnDefinition
    $leftCol.Width = New-Object System.Windows.GridLength(1.35, [System.Windows.GridUnitType]::Star)
    $rightCol = New-Object System.Windows.Controls.ColumnDefinition
    $rightCol.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
    $lowerGrid.ColumnDefinitions.Add($leftCol)
    $lowerGrid.ColumnDefinitions.Add($rightCol)

    $left = New-Object System.Windows.Controls.StackPanel
    $left.Margin = New-Object System.Windows.Thickness(0, 0, 30, 0)
    $attentionTitle = New-Object System.Windows.Controls.TextBlock
    $attentionTitle.Style = $script:T4WWindow.FindResource('GroupTitle')
    $attentionTitle.FontSize = 15
    $attentionTitle.Text = 'Worth a look'
    $left.Children.Add($attentionTitle) | Out-Null
    $attentionNote = New-Object System.Windows.Controls.TextBlock
    $attentionNote.Style = $script:T4WWindow.FindResource('NoteText')
    $attentionNote.Text = 'Signals that lowered the index. They are observations, not automatic fixes.'
    $attentionNote.Margin = New-Object System.Windows.Thickness(0, 3, 0, 4)
    $left.Children.Add($attentionNote) | Out-Null
    $attentionPanel = New-Object System.Windows.Controls.StackPanel
    $left.Children.Add($attentionPanel) | Out-Null
    $lowerGrid.Children.Add($left) | Out-Null

    $right = New-Object System.Windows.Controls.StackPanel
    $right.Margin = New-Object System.Windows.Thickness(30, 0, 0, 0)
    $memoryTitle = New-Object System.Windows.Controls.TextBlock
    $memoryTitle.Style = $script:T4WWindow.FindResource('GroupTitle')
    $memoryTitle.FontSize = 15
    $memoryTitle.Text = 'Top memory'
    $right.Children.Add($memoryTitle) | Out-Null
    $memoryNote = New-Object System.Windows.Controls.TextBlock
    $memoryNote.Style = $script:T4WWindow.FindResource('NoteText')
    $memoryNote.Text = 'Largest working sets right now.'
    $memoryNote.Margin = New-Object System.Windows.Thickness(0, 3, 0, 8)
    $right.Children.Add($memoryNote) | Out-Null
    $processPanel = New-Object System.Windows.Controls.StackPanel
    $right.Children.Add($processPanel) | Out-Null
    $taskButton = New-Object System.Windows.Controls.Button
    $taskButton.Style = $script:T4WWindow.FindResource('TextButton')
    $taskButton.Content = 'Open Task Manager'
    $taskButton.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Left
    $taskButton.Margin = New-Object System.Windows.Thickness(0, 10, 0, 0)
    $taskButton.Add_Click({ try { Start-Process -FilePath 'taskmgr.exe' -ErrorAction Stop | Out-Null } catch { } })
    $right.Children.Add($taskButton) | Out-Null
    [System.Windows.Controls.Grid]::SetColumn($right, 1)
    $lowerGrid.Children.Add($right) | Out-Null
    $panel.Children.Add($lowerGrid) | Out-Null

    # ------------------------------------------------------------------
    # Maintenance actions
    # ------------------------------------------------------------------
    $maintenanceTitle = New-Object System.Windows.Controls.TextBlock
    $maintenanceTitle.Style = $script:T4WWindow.FindResource('GroupTitle')
    $maintenanceTitle.FontSize = 15
    $maintenanceTitle.Text = 'Maintenance'
    $maintenanceTitle.Margin = New-Object System.Windows.Thickness(0, 26, 0, 0)
    $panel.Children.Add($maintenanceTitle) | Out-Null
    $maintenanceNote = New-Object System.Windows.Controls.TextBlock
    $maintenanceNote.Style = $script:T4WWindow.FindResource('NoteText')
    $maintenanceNote.Text = 'The jobs this PC is ready for. Nothing runs until you open a page and confirm.'
    $maintenanceNote.Margin = New-Object System.Windows.Thickness(0, 3, 0, 3)
    $panel.Children.Add($maintenanceNote) | Out-Null
    $cleanupRow = New-T4WOverviewActionRow -Title 'Cleanup' -Description 'Preview temporary files, browser caches, and other safe locations before deleting.' -ButtonText 'Open cleanup' -OnClick { Set-T4WView -ViewId 'cleanup' }
    $startupRow = New-T4WOverviewActionRow -Title 'Startup' -Description 'Review startup entries.' -ButtonText 'Review startup' -OnClick { Set-T4WView -ViewId 'startup' }
    $uninstallRow = New-T4WOverviewActionRow -Title 'Uninstall' -Description 'Manage installed programs and Windows apps.' -ButtonText 'Open uninstall' -OnClick { Set-T4WView -ViewId 'uninstall' }
    $tweaksRow = New-T4WOverviewActionRow -Title 'Tracked tweaks' -Description 'Review or revert changes.' -ButtonText 'Review tools' -OnClick { Set-T4WView -ViewId 'tools' }
    foreach ($row in @($cleanupRow, $startupRow, $uninstallRow, $tweaksRow)) { $panel.Children.Add($row.Element) | Out-Null }

    $script:T4WOverviewRefs['ScoreValue'] = $scoreValue
    $script:T4WOverviewRefs['Grade'] = $gradeText
    $script:T4WOverviewRefs['Coverage'] = $coverageText
    $script:T4WOverviewRefs['ScoreNote'] = $scoreNote
    $script:T4WOverviewRefs['ScaleCanvas'] = $scaleCanvas
    $script:T4WOverviewRefs['GroupsPanel'] = $groupsPanel
    $script:T4WOverviewRefs['PosturePanel'] = $posturePanel
    $script:T4WOverviewRefs['AttentionPanel'] = $attentionPanel
    $script:T4WOverviewRefs['ChartCanvas'] = $chartCanvas
    $script:T4WOverviewRefs['ChartHint'] = $chartHint
    $script:T4WOverviewRefs['CpuLegend'] = $cpuLegend
    $script:T4WOverviewRefs['MemLegend'] = $memLegend
    $script:T4WOverviewRefs['ProcessPanel'] = $processPanel
    $script:T4WOverviewRefs['Uptime'] = $vitalCells[0]
    $script:T4WOverviewRefs['Processes'] = $vitalCells[1]
    $script:T4WOverviewRefs['MemoryFree'] = $vitalCells[2]
    $script:T4WOverviewRefs['DiskFree'] = $vitalCells[3]
    $script:T4WOverviewRefs['CleanupDesc'] = $cleanupRow.Description
    $script:T4WOverviewRefs['StartupDesc'] = $startupRow.Description
    $script:T4WOverviewRefs['UninstallDesc'] = $uninstallRow.Description
    $script:T4WOverviewRefs['TweaksDesc'] = $tweaksRow.Description

    Update-T4WDashboardScoreScale -Score $null
    Update-T4WDashboardGroups -Index $null
    Update-T4WDashboardPosture -Security $null
    Update-T4WDashboardAttention -Index $null
    Update-T4WDashboardChart
    $script:T4WOverviewBuilt = $true
}

function Stop-T4WOverviewTimer {
    Stop-T4WDashboardScoreAnimation
    foreach ($timerName in @('T4WOverviewTimer', 'T4WOverviewBootTimer', 'T4WOverviewIndexTimer')) {
        $timer = Get-Variable -Name $timerName -Scope Script -ValueOnly -ErrorAction SilentlyContinue
        if ($null -ne $timer) {
            try { $timer.Stop() } catch { }
            Set-Variable -Name $timerName -Scope Script -Value $null
        }
    }
}

function Start-T4WOverviewTimer {
    if ($null -ne $script:T4WOverviewTimer) { return }
    $timer = New-Object System.Windows.Threading.DispatcherTimer
    $timer.Interval = [TimeSpan]::FromSeconds(2)
    $timer.Add_Tick({
        if ($script:T4WView -ne 'overview') { return }
        Update-T4WOverviewMetrics
        if ($script:T4WOverviewSamples -ge 2 -and -not $script:T4WOverviewIndexPending -and ((Get-Date) - $script:T4WOverviewIndexAt).TotalSeconds -ge 30) {
            Update-T4WDashboardIndex -Force -CpuPercent (Get-T4WDashboardCpuAverage)
        }
    })
    $timer.Start()
    $script:T4WOverviewTimer = $timer
}

function Start-T4WOverviewBoot {
    if ($null -ne $script:T4WOverviewBootTimer) { return }
    $timer = New-Object System.Windows.Threading.DispatcherTimer
    $timer.Interval = [TimeSpan]::FromMilliseconds(120)
    $timer.Add_Tick({
        $sender = $script:T4WOverviewBootTimer
        if ($null -ne $sender) { try { $sender.Stop() } catch { } }
        $script:T4WOverviewBootTimer = $null
        if ($script:T4WView -ne 'overview') { return }
        Update-T4WOverviewMetrics
        Update-T4WOverviewCounts
        Start-T4WOverviewTimer
        if ($script:T4WOverviewIndexPending) {
            $indexTimer = New-Object System.Windows.Threading.DispatcherTimer
            # Give the live sampler a few points before scoring processor load.
            # A single reading taken while the page is being built is usually a
            # transient spike, not a stable description of the machine.
            $indexTimer.Interval = [TimeSpan]::FromMilliseconds(4500)
            $indexTimer.Add_Tick({
                $senderTimer = $script:T4WOverviewIndexTimer
                if ($null -ne $senderTimer) { try { $senderTimer.Stop() } catch { } }
                $script:T4WOverviewIndexTimer = $null
                if ($script:T4WView -ne 'overview') { return }
                if ($script:T4WOverviewIndexPending) {
                    Update-T4WDashboardIndex -Force -CpuPercent (Get-T4WDashboardCpuAverage)
                }
            })
            $indexTimer.Start()
            $script:T4WOverviewIndexTimer = $indexTimer
        }
    })
    $timer.Start()
    $script:T4WOverviewBootTimer = $timer
}

function Refresh-T4WOverview {
    Update-T4WOverviewMetrics
    Update-T4WOverviewCounts
    if ($null -ne $script:T4WOverviewLastIndex) {
        Update-T4WDashboardIndex -Index $script:T4WOverviewLastIndex
    }
}

function Show-T4WOverviewPage {
    Initialize-T4WOverviewPage
    $script:T4WOverviewAnimateNextScore = $true
    $now = Get-Date
    $script:T4WOverviewHistory.Clear()
    $script:T4WOverviewSamples = 0
    $cache = $script:T4WHealthIndexCache
    if ($null -ne $cache) {
        $cacheAge = ($now - [datetime]$cache.GeneratedAt).TotalSeconds
        if ($cacheAge -lt 120) {
            Update-T4WDashboardIndex -Index $cache
            $script:T4WOverviewIndexPending = ($cacheAge -gt 60)
        } else {
            $script:T4WOverviewIndexPending = $true
            Update-T4WDashboardScoreScale -Score $null
            Update-T4WDashboardGroups -Index $null
            Update-T4WDashboardAttention -Index $null
            if ($script:T4WOverviewRefs.ContainsKey('ScoreValue')) { $script:T4WOverviewRefs['ScoreValue'].Text = '--' }
            if ($script:T4WOverviewRefs.ContainsKey('Grade')) { $script:T4WOverviewRefs['Grade'].Text = 'Calibrating' }
            if ($script:T4WOverviewRefs.ContainsKey('Coverage')) { $script:T4WOverviewRefs['Coverage'].Text = 'Collecting first samples' }
            Update-T4WDashboardPosture -Security $null
        }
    } else {
        $script:T4WOverviewIndexPending = $true
        Update-T4WDashboardScoreScale -Score $null
        Update-T4WDashboardGroups -Index $null
        Update-T4WDashboardAttention -Index $null
        Update-T4WDashboardPosture -Security $null
        if ($script:T4WOverviewRefs.ContainsKey('Grade')) { $script:T4WOverviewRefs['Grade'].Text = 'Calibrating' }
        if ($script:T4WOverviewRefs.ContainsKey('Coverage')) { $script:T4WOverviewRefs['Coverage'].Text = 'Collecting first samples' }
    }

    if ($script:T4WIsRender) {
        # Off-screen render and UI tests need the complete page without waiting
        # for a user-visible boot timer.
        Update-T4WOverviewMetrics
        Update-T4WOverviewCounts
        Update-T4WDashboardIndex -Force
        if ($null -ne $script:T4WOverviewLastIndex) { Set-T4WPageStat ('measured ' + ([datetime]$script:T4WOverviewLastIndex.GeneratedAt).ToString('HH:mm')) }
    } else {
        if ($script:T4WOverviewHistory.Count -eq 0) { Update-T4WDashboardChart }
        Set-T4WPageStat 'reading...'
        Start-T4WOverviewBoot
    }
}
