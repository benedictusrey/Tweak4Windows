# Pages.Specs.ps1 - part of Tweak4Windows
# Specifications page: a dense, read-only equipment inventory.

$script:T4WSpecsPageBuilt = $false
$script:T4WSpecsRefs = @{}
$script:T4WSpecsTab = 'summary'
$script:T4WSpecsSuppressTab = $false
$script:T4WSpecsShowIdentifiers = $false
$script:T4WSpecsSnapshot = $null
$script:T4WSpecsBootTimer = $null

function New-T4WSpecSummaryCell {
    param([string]$Label)
    $stack = New-Object System.Windows.Controls.StackPanel
    $stack.Margin = New-Object System.Windows.Thickness(14, 12, 14, 11)
    $labelBlock = New-Object System.Windows.Controls.TextBlock
    $labelBlock.Style = $script:T4WWindow.FindResource('MetricLabel')
    $labelBlock.Text = $Label
    $stack.Children.Add($labelBlock) | Out-Null
    $valueBlock = New-Object System.Windows.Controls.TextBlock
    $valueBlock.Style = $script:T4WWindow.FindResource('MetricValue')
    $valueBlock.FontSize = 16
    $valueBlock.TextWrapping = [System.Windows.TextWrapping]::Wrap
    $valueBlock.Text = '--'
    $stack.Children.Add($valueBlock) | Out-Null
    $subBlock = New-Object System.Windows.Controls.TextBlock
    $subBlock.Style = $script:T4WWindow.FindResource('MetricUnit')
    $subBlock.TextWrapping = [System.Windows.TextWrapping]::Wrap
    $subBlock.Text = ''
    $stack.Children.Add($subBlock) | Out-Null
    return [pscustomobject]@{ Panel = $stack; Value = $valueBlock; Sub = $subBlock }
}

function New-T4WSpecSection {
    param([string]$Title)
    $wrap = New-Object System.Windows.Controls.StackPanel
    $wrap.Margin = New-Object System.Windows.Thickness(0, 0, 0, 22)
    $header = New-Object System.Windows.Controls.Grid
    $titleBlock = New-Object System.Windows.Controls.TextBlock
    $titleBlock.Style = $script:T4WWindow.FindResource('SpecSectionTitle')
    $titleBlock.Text = $Title
    $header.Children.Add($titleBlock) | Out-Null
    $wrap.Children.Add($header) | Out-Null
    $line = New-Object System.Windows.Controls.Border
    $line.Height = 1
    $line.Margin = New-Object System.Windows.Thickness(0, 0, 0, 8)
    $line.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, 'LineBrush')
    $wrap.Children.Add($line) | Out-Null
    $body = New-Object System.Windows.Controls.StackPanel
    $wrap.Children.Add($body) | Out-Null
    return [pscustomobject]@{ Panel = $wrap; Body = $body }
}

function Add-T4WSpecPair {
    param($Body, [string]$Label, [string]$Value, [switch]$Muted)
    $grid = New-Object System.Windows.Controls.Grid
    $grid.Margin = New-Object System.Windows.Thickness(0, 0, 0, 5)
    $colLabel = New-Object System.Windows.Controls.ColumnDefinition
    $colLabel.Width = [System.Windows.GridLength]::new(150, [System.Windows.GridUnitType]::Pixel)
    $colValue = New-Object System.Windows.Controls.ColumnDefinition
    $colValue.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
    $grid.ColumnDefinitions.Add($colLabel)
    $grid.ColumnDefinitions.Add($colValue)
    $labelBlock = New-Object System.Windows.Controls.TextBlock
    $labelBlock.Style = $script:T4WWindow.FindResource('SpecKey')
    $labelBlock.Text = $Label
    $grid.Children.Add($labelBlock) | Out-Null
    $valueBlock = New-Object System.Windows.Controls.TextBlock
    $valueBlock.Style = $script:T4WWindow.FindResource($(if ($Muted) { 'SpecValueMuted' } else { 'SpecValue' }))
    $valueBlock.Text = if ([string]::IsNullOrWhiteSpace($Value)) { 'Unavailable' } else { $Value }
    if ([string]::IsNullOrWhiteSpace($Value)) { $valueBlock.Style = $script:T4WWindow.FindResource('SpecValueMuted') }
    [System.Windows.Controls.Grid]::SetColumn($valueBlock, 1)
    $grid.Children.Add($valueBlock) | Out-Null
    $Body.Children.Add($grid) | Out-Null
}

function Add-T4WSpecNote {
    param($Body, [string]$Text)
    $note = New-Object System.Windows.Controls.TextBlock
    $note.Style = $script:T4WWindow.FindResource('NoteText')
    $note.FontSize = 10.5
    $note.Margin = New-Object System.Windows.Thickness(0, 4, 0, 0)
    $note.Text = $Text
    $Body.Children.Add($note) | Out-Null
}

function Add-T4WSpecTable {
    param($Body, [string[]]$Headers, [string[]]$Widths, [object[]]$Rows)
    $table = New-Object System.Windows.Controls.StackPanel
    $header = New-Object System.Windows.Controls.Grid
    $header.Margin = New-Object System.Windows.Thickness(0, 0, 0, 3)
    for ($i = 0; $i -lt $Headers.Count; $i++) {
        $column = New-Object System.Windows.Controls.ColumnDefinition
        if ($Widths[$i].EndsWith('*')) { $column.Width = [System.Windows.GridLength]::new([double]$Widths[$i].TrimEnd('*'), [System.Windows.GridUnitType]::Star) }
        else { $column.Width = [System.Windows.GridLength]::new([double]$Widths[$i], [System.Windows.GridUnitType]::Pixel) }
        $header.ColumnDefinitions.Add($column)
        $cell = New-Object System.Windows.Controls.TextBlock
        $cell.Style = $script:T4WWindow.FindResource('TableHeader')
        $cell.Text = $Headers[$i]
        [System.Windows.Controls.Grid]::SetColumn($cell, $i)
        $header.Children.Add($cell) | Out-Null
    }
    $table.Children.Add($header) | Out-Null
    foreach ($rowData in @($Rows)) {
        $row = New-Object System.Windows.Controls.Border
        $row.BorderThickness = New-Object System.Windows.Thickness(0, 0, 0, 1)
        $row.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, 'LineBrush')
        $row.Padding = New-Object System.Windows.Thickness(0, 7, 0, 7)
        $grid = New-Object System.Windows.Controls.Grid
        for ($i = 0; $i -lt $Headers.Count; $i++) {
            $column = New-Object System.Windows.Controls.ColumnDefinition
            if ($Widths[$i].EndsWith('*')) { $column.Width = [System.Windows.GridLength]::new([double]$Widths[$i].TrimEnd('*'), [System.Windows.GridUnitType]::Star) }
            else { $column.Width = [System.Windows.GridLength]::new([double]$Widths[$i], [System.Windows.GridUnitType]::Pixel) }
            $grid.ColumnDefinitions.Add($column)
            $cell = New-Object System.Windows.Controls.TextBlock
            $cell.Style = $script:T4WWindow.FindResource('CellData')
            $cell.Text = if ($null -eq $rowData[$i]) { '' } else { [string]$rowData[$i] }
            $cell.TextWrapping = [System.Windows.TextWrapping]::Wrap
            $cell.Margin = if ($i -eq 0) { New-Object System.Windows.Thickness(0, 0, 12, 0) } else { New-Object System.Windows.Thickness(0, 0, 10, 0) }
            [System.Windows.Controls.Grid]::SetColumn($cell, $i)
            $grid.Children.Add($cell) | Out-Null
        }
        $row.Child = $grid
        $table.Children.Add($row) | Out-Null
    }
    $Body.Children.Add($table) | Out-Null
}

function Set-T4WSpecsTab {
    param([ValidateSet('summary', 'hardware', 'storage', 'network', 'security')][string]$Tab)
    $script:T4WSpecsTab = $Tab
    $script:T4WSpecsSuppressTab = $true
    try {
        foreach ($pair in @(
            @{ Key = 'TabSummary'; Id = 'summary' },
            @{ Key = 'TabHardware'; Id = 'hardware' },
            @{ Key = 'TabStorage'; Id = 'storage' },
            @{ Key = 'TabNetwork'; Id = 'network' },
            @{ Key = 'TabSecurity'; Id = 'security' }
        )) {
            if ($script:T4WSpecsRefs.ContainsKey($pair.Key)) { $script:T4WSpecsRefs[$pair.Key].IsChecked = ($pair.Id -eq $Tab) }
        }
    } finally { $script:T4WSpecsSuppressTab = $false }
    foreach ($panelName in @('SpecSummaryPanel', 'SpecHardwarePanel', 'SpecStoragePanel', 'SpecNetworkPanel', 'SpecSecurityPanel')) {
        if ($script:T4WSpecsRefs.ContainsKey($panelName)) {
            $script:T4WSpecsRefs[$panelName].Visibility = [System.Windows.Visibility]::Collapsed
        }
    }
    $panelKey = switch ($Tab) {
        'summary' { 'SpecSummaryPanel' }
        'hardware' { 'SpecHardwarePanel' }
        'storage' { 'SpecStoragePanel' }
        'network' { 'SpecNetworkPanel' }
        'security' { 'SpecSecurityPanel' }
    }
    if ($script:T4WSpecsRefs.ContainsKey($panelKey)) { $script:T4WSpecsRefs[$panelKey].Visibility = [System.Windows.Visibility]::Visible }
    Render-T4WSpecsTab
}

function Get-T4WSpecsPrimaryGraphics {
    param($Specs)
    $list = @($Specs.Graphics)
    if ($list.Count -eq 0) { return $null }
    $active = @($list | Where-Object { [int]$_.Width -gt 0 } | Select-Object -First 1)
    if ($active.Count -gt 0) { return $active[0] }
    $real = @($list | Where-Object { [string]$_.Name -notmatch 'Virtual|Parsec' } | Select-Object -First 1)
    if ($real.Count -gt 0) { return $real[0] }
    return $list[0]
}

function Get-T4WSpecsSystemVolume {
    param($Specs)
    $drive = ([string]$env:SystemDrive).TrimEnd(':')
    return @($Specs.Storage.Volumes | Where-Object { [string]$_.Drive -eq $drive } | Select-Object -First 1)
}

function Get-T4WSpecsPrimaryDisk {
    param($Specs)
    $list = @($Specs.Storage.Disks)
    if ($list.Count -eq 0) { return $null }
    return $list[0]
}

function Render-T4WSpecsSummary {
    $body = $script:T4WSpecsRefs['SummaryBody']
    if ($null -eq $body) { return }
    $body.Children.Clear()
    $specs = $script:T4WSpecsSnapshot
    if ($null -eq $specs) {
        $loading = New-Object System.Windows.Controls.TextBlock
        $loading.Style = $script:T4WWindow.FindResource('NoteText')
        $loading.Text = 'Reading hardware inventory...'
        $body.Children.Add($loading) | Out-Null
        return
    }

    $summaryGrid = New-Object System.Windows.Controls.Grid
    $summaryGrid.Margin = New-Object System.Windows.Thickness(0, 0, 0, 18)
    $cells = @(
        (New-T4WSpecSummaryCell -Label 'Machine'),
        (New-T4WSpecSummaryCell -Label 'Windows'),
        (New-T4WSpecSummaryCell -Label 'Processor'),
        (New-T4WSpecSummaryCell -Label 'Memory'),
        (New-T4WSpecSummaryCell -Label 'Graphics'),
        (New-T4WSpecSummaryCell -Label 'System drive')
    )
    for ($i = 0; $i -lt 3; $i++) {
        $column = New-Object System.Windows.Controls.ColumnDefinition
        $column.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
        $summaryGrid.ColumnDefinitions.Add($column)
    }
    for ($rowIndex = 0; $rowIndex -lt 2; $rowIndex++) {
        $rowDef = New-Object System.Windows.Controls.RowDefinition
        $rowDef.Height = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
        $summaryGrid.RowDefinitions.Add($rowDef)
        for ($colIndex = 0; $colIndex -lt 3; $colIndex++) {
            $cellIndex = $rowIndex * 3 + $colIndex
            $border = New-Object System.Windows.Controls.Border
            $border.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, 'LineBrush')
            $border.BorderThickness = New-Object System.Windows.Thickness(0, $(if ($rowIndex -eq 0) { 0 } else { 1 }), $(if ($colIndex -lt 2) { 1 } else { 0 }), 0)
            $border.Child = $cells[$cellIndex].Panel
            [System.Windows.Controls.Grid]::SetRow($border, $rowIndex)
            [System.Windows.Controls.Grid]::SetColumn($border, $colIndex)
            $summaryGrid.Children.Add($border) | Out-Null
        }
    }
    $outline = New-Object System.Windows.Controls.Border
    $outline.CornerRadius = New-Object System.Windows.CornerRadius(2)
    $outline.BorderThickness = New-Object System.Windows.Thickness(1)
    $outline.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, 'LineBrush')
    $outline.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, 'SurfaceBrush')
    $outline.Child = $summaryGrid
    $body.Children.Add($outline) | Out-Null

    $machineName = (([string]$specs.System.Manufacturer + ' ' + [string]$specs.System.Model).Trim())
    if ([string]::IsNullOrWhiteSpace($machineName)) { $machineName = 'Unknown PC' }
    $cells[0].Value.Text = $machineName
    $cells[0].Sub.Text = if ([string]$specs.System.Chassis -eq [string]$specs.System.SystemType) { [string]$specs.System.Chassis } else { ([string]$specs.System.Chassis + ' / ' + [string]$specs.System.SystemType) }

    $cells[1].Value.Text = [string]$specs.Os.Name
    $cells[1].Sub.Text = ([string]$specs.Os.Version + ' - build ' + [string]$specs.Os.Build + [Environment]::NewLine + [string]$specs.Os.Architecture)

    $processor = @($specs.Processors | Select-Object -First 1)
    if ($processor.Count -gt 0) {
        $cpu = $processor[0]
        $cells[2].Value.Text = [string]$cpu.Name
        $cells[2].Sub.Text = ([string]$cpu.Cores + ' cores / ' + [string]$cpu.Threads + ' threads' + [Environment]::NewLine + ('{0:0.00} GHz max' -f ([double]$cpu.MaxClockMHz / 1000.0)))
    } else {
        $cells[2].Value.Text = 'Unavailable'
        $cells[2].Sub.Text = 'Processor inventory unavailable.'
    }

    $cells[3].Value.Text = Format-T4WBytes -Bytes ([long]$specs.Memory.TotalBytes)
    $cells[3].Sub.Text = ([string]$specs.Memory.ModuleCount + ' module(s) - ' + [string]$specs.Memory.TypeSummary + [Environment]::NewLine + [string]$specs.Memory.SpeedSummary)

    $gpu = Get-T4WSpecsPrimaryGraphics -Specs $specs
    if ($null -ne $gpu) {
        $cells[4].Value.Text = [string]$gpu.Name
        $cells[4].Sub.Text = ($(if ([long]$gpu.VramBytes -gt 0) { (Format-T4WBytes -Bytes ([long]$gpu.VramBytes)) } else { 'VRAM not reported' }) + [Environment]::NewLine + 'Driver ' + [string]$gpu.DriverVersion)
    } else {
        $cells[4].Value.Text = 'Unavailable'
        $cells[4].Sub.Text = 'Graphics inventory unavailable.'
    }

    $systemVolume = Get-T4WSpecsSystemVolume -Specs $specs
    if ($null -ne $systemVolume) {
        $cells[5].Value.Text = (Format-T4WBytes -Bytes ([long]$systemVolume.Free) + ' free')
        $cells[5].Sub.Text = ('of ' + (Format-T4WBytes -Bytes ([long]$systemVolume.Size)) + ' on ' + [string]$systemVolume.Drive + ':')
    } else {
        $cells[5].Value.Text = 'Unavailable'
        $cells[5].Sub.Text = 'System volume inventory unavailable.'
    }

    $firmwareSection = New-T4WSpecSection -Title 'Windows and firmware'
    Add-T4WSpecPair -Body $firmwareSection.Body -Label 'Edition' -Value $specs.Os.Name
    Add-T4WSpecPair -Body $firmwareSection.Body -Label 'Version' -Value ([string]$specs.Os.Version + ' (build ' + [string]$specs.Os.Build + ')')
    Add-T4WSpecPair -Body $firmwareSection.Body -Label 'Installed' -Value (Format-T4WSpecDate -Value $specs.Os.InstallDate)
    Add-T4WSpecPair -Body $firmwareSection.Body -Label 'Last boot' -Value (Format-T4WSpecDate -Value $specs.Os.LastBoot)
    Add-T4WSpecPair -Body $firmwareSection.Body -Label 'Uptime' -Value $specs.Os.Uptime
    Add-T4WSpecPair -Body $firmwareSection.Body -Label 'DirectX' -Value $specs.Os.DirectX
    Add-T4WSpecPair -Body $firmwareSection.Body -Label 'BIOS' -Value ([string]$specs.Firmware.BiosVendor + ' ' + [string]$specs.Firmware.BiosVersion + ' (' + [string]$specs.Firmware.BiosDate + ')')
    Add-T4WSpecPair -Body $firmwareSection.Body -Label 'Baseboard' -Value ([string]$specs.Firmware.BoardVendor + ' ' + [string]$specs.Firmware.BoardProduct + ' ' + [string]$specs.Firmware.BoardVersion)
    Add-T4WSpecPair -Body $firmwareSection.Body -Label 'Secure Boot' -Value ([string]$specs.Firmware.SecureBoot)
    Add-T4WSpecPair -Body $firmwareSection.Body -Label 'TPM' -Value ([string]$specs.Firmware.Tpm.State)
    if ($script:T4WSpecsShowIdentifiers) {
        Add-T4WSpecPair -Body $firmwareSection.Body -Label 'Device serial' -Value $specs.System.Serial
        Add-T4WSpecPair -Body $firmwareSection.Body -Label 'Hardware UUID' -Value $specs.System.Uuid
        Add-T4WSpecPair -Body $firmwareSection.Body -Label 'Board serial' -Value $specs.Firmware.BoardSerial
        Add-T4WSpecPair -Body $firmwareSection.Body -Label 'BIOS serial' -Value $specs.Firmware.BiosSerial
    } else {
        Add-T4WSpecNote -Body $firmwareSection.Body -Text 'Device serial numbers and the hardware UUID are hidden. Turn on Show identifiers to reveal them.'
    }
    $body.Children.Add($firmwareSection.Panel) | Out-Null
}

function Render-T4WSpecsHardware {
    $body = $script:T4WSpecsRefs['HardwareBody']
    if ($null -eq $body) { return }
    $body.Children.Clear()
    $specs = $script:T4WSpecsSnapshot
    if ($null -eq $specs) { return }

    $processorSection = New-T4WSpecSection -Title 'Processor'
    $processors = @($specs.Processors)
    if ($processors.Count -eq 0) { Add-T4WSpecNote -Body $processorSection.Body -Text 'Processor details could not be read from WMI.' }
    foreach ($cpu in $processors) {
        Add-T4WSpecPair -Body $processorSection.Body -Label 'Name' -Value $cpu.Name
        Add-T4WSpecPair -Body $processorSection.Body -Label 'Manufacturer' -Value $cpu.Manufacturer
        Add-T4WSpecPair -Body $processorSection.Body -Label 'Cores / threads' -Value ([string]$cpu.Cores + ' / ' + [string]$cpu.Threads)
        Add-T4WSpecPair -Body $processorSection.Body -Label 'Clock' -Value (('{0:0.00} GHz max' -f ([double]$cpu.MaxClockMHz / 1000.0)) + $(if ([int]$cpu.CurrentClockMHz -gt 0) { ' - ' + ('{0:0.00} GHz current' -f ([double]$cpu.CurrentClockMHz / 1000.0)) } else { '' }))
        Add-T4WSpecPair -Body $processorSection.Body -Label 'Cache' -Value ('L2 ' + [math]::Round($cpu.L2KB / 1024.0, 1) + ' MB, L3 ' + [math]::Round($cpu.L3KB / 1024.0, 1) + ' MB')
        Add-T4WSpecPair -Body $processorSection.Body -Label 'Socket' -Value $cpu.Socket
        Add-T4WSpecPair -Body $processorSection.Body -Label 'Architecture' -Value ([string]$cpu.Architecture + ' - ' + [string]$cpu.AddressWidth + '-bit')
        if ($script:T4WSpecsShowIdentifiers) { Add-T4WSpecPair -Body $processorSection.Body -Label 'Processor ID' -Value $cpu.ProcessorId }
    }
    $body.Children.Add($processorSection.Panel) | Out-Null

    $memorySection = New-T4WSpecSection -Title 'Memory'
    Add-T4WSpecPair -Body $memorySection.Body -Label 'Installed' -Value ((Format-T4WBytes -Bytes ([long]$specs.Memory.TotalBytes)) + ' in ' + [string]$specs.Memory.ModuleCount + ' module(s)')
    Add-T4WSpecPair -Body $memorySection.Body -Label 'Type / speed' -Value ([string]$specs.Memory.TypeSummary + ' / ' + [string]$specs.Memory.SpeedSummary)
    if ([int]$specs.Memory.SlotCount -gt 0) { Add-T4WSpecPair -Body $memorySection.Body -Label 'Slots' -Value ([string]$specs.Memory.ModuleCount + ' used of ' + [string]$specs.Memory.SlotCount) }
    if ([long]$specs.Memory.MaxCapacity -gt 0) { Add-T4WSpecPair -Body $memorySection.Body -Label 'Maximum capacity' -Value (Format-T4WBytes -Bytes ([long]$specs.Memory.MaxCapacity)) }
    $memoryRows = @()
    foreach ($module in @($specs.Memory.Modules)) {
        $memoryRows += , @(
            $module.Slot,
            (Format-T4WBytes -Bytes ([long]$module.Capacity)),
            $(if ([int]$module.Speed -gt 0) { [string]$module.Speed + ' MT/s' } else { '--' }),
            $module.Type,
            $(if ($script:T4WSpecsShowIdentifiers -and -not [string]::IsNullOrWhiteSpace([string]$module.Serial)) { $module.Serial } else { $module.Manufacturer + ' ' + $module.PartNumber })
        )
    }
    if ($memoryRows.Count -gt 0) {
        Add-T4WSpecTable -Body $memorySection.Body -Headers @('Module', 'Capacity', 'Speed', 'Type', 'Device') -Widths @('1*', '90', '80', '70', '1.2*') -Rows $memoryRows
    } else {
        Add-T4WSpecNote -Body $memorySection.Body -Text 'No physical memory modules were reported.'
    }
    $body.Children.Add($memorySection.Panel) | Out-Null

    $graphicsSection = New-T4WSpecSection -Title 'Graphics and displays'
    foreach ($gpu in @($specs.Graphics)) {
        $gpuBlock = New-Object System.Windows.Controls.StackPanel
        $gpuBlock.Margin = New-Object System.Windows.Thickness(0, 0, 0, 10)
        $gpuTitle = New-Object System.Windows.Controls.TextBlock
        $gpuTitle.Style = $script:T4WWindow.FindResource('CellTitle')
        $gpuTitle.Text = [string]$gpu.Name
        $gpuBlock.Children.Add($gpuTitle) | Out-Null
        $gpuDetail = New-Object System.Windows.Controls.TextBlock
        $gpuDetail.Style = $script:T4WWindow.FindResource('NoteText')
        $gpuDetail.FontSize = 10.5
        $gpuDetail.Text = ('VRAM ' + $(if ([long]$gpu.VramBytes -gt 0) { Format-T4WBytes -Bytes ([long]$gpu.VramBytes) + $(if ($gpu.VramExact) { '' } else { ' reported' }) } else { 'not reported' }) + '  -  Driver ' + [string]$gpu.DriverVersion + ' (' + [string]$gpu.DriverDate + ')' + $(if ([int]$gpu.Width -gt 0) { '  -  ' + [string]$gpu.Width + ' x ' + [string]$gpu.Height + ' @ ' + [string]$gpu.RefreshRate + ' Hz' } else { '' }))
        $gpuBlock.Children.Add($gpuDetail) | Out-Null
        $graphicsSection.Body.Children.Add($gpuBlock) | Out-Null
    }
    if (@($specs.Graphics).Count -eq 0) { Add-T4WSpecNote -Body $graphicsSection.Body -Text 'No graphics adapters were reported.' }
    foreach ($monitor in @($specs.Monitors)) {
        $monitorText = ('Display: ' + [string]$monitor.Manufacturer + ' ' + [string]$monitor.Name + ' (' + [string]$monitor.Year + ')' + $(if ($script:T4WSpecsShowIdentifiers -and -not [string]::IsNullOrWhiteSpace([string]$monitor.Serial)) { ' - serial ' + [string]$monitor.Serial } else { '' }))
        Add-T4WSpecPair -Body $graphicsSection.Body -Label 'Monitor' -Value $monitorText
    }
    $body.Children.Add($graphicsSection.Panel) | Out-Null

    $audioSection = New-T4WSpecSection -Title 'Audio'
    if (@($specs.Audio).Count -eq 0) { Add-T4WSpecNote -Body $audioSection.Body -Text 'No audio devices were reported.' }
    foreach ($device in @($specs.Audio)) {
        Add-T4WSpecPair -Body $audioSection.Body -Label $device.Name -Value ($device.Manufacturer + ' - ' + $device.Status)
    }
    $body.Children.Add($audioSection.Panel) | Out-Null

    $powerSection = New-T4WSpecSection -Title 'Power'
    if ($null -eq $specs.Battery) {
        Add-T4WSpecNote -Body $powerSection.Body -Text 'No battery detected. This is normal on a desktop.'
    } else {
        Add-T4WSpecPair -Body $powerSection.Body -Label 'Battery' -Value $specs.Battery.Name
        Add-T4WSpecPair -Body $powerSection.Body -Label 'Charge / status' -Value ($(if ($null -ne $specs.Battery.Charge) { [string]$specs.Battery.Charge + '%' } else { 'Unknown' }) + ' - ' + [string]$specs.Battery.Status)
        if ([int]$specs.Battery.DesignCapacity -gt 0) { Add-T4WSpecPair -Body $powerSection.Body -Label 'Design capacity' -Value ([string]$specs.Battery.DesignCapacity + ' mWh') }
        if ([int]$specs.Battery.FullCapacity -gt 0) { Add-T4WSpecPair -Body $powerSection.Body -Label 'Full charge capacity' -Value ([string]$specs.Battery.FullCapacity + ' mWh') }
        if ($null -ne $specs.Battery.HealthPercent) { Add-T4WSpecPair -Body $powerSection.Body -Label 'Battery health' -Value ([string]$specs.Battery.HealthPercent + '% of design capacity') }
        if ($null -ne $specs.Battery.CycleCount) { Add-T4WSpecPair -Body $powerSection.Body -Label 'Cycle count' -Value ([string]$specs.Battery.CycleCount) }
    }
    $body.Children.Add($powerSection.Panel) | Out-Null

    $thermalSection = New-T4WSpecSection -Title 'Sensors'
    if ([bool]$specs.Thermal.Available) {
        foreach ($zone in @($specs.Thermal.Zones)) {
            Add-T4WSpecPair -Body $thermalSection.Body -Label $zone.Zone -Value ([string]$zone.Temperature + ' C')
        }
        Add-T4WSpecNote -Body $thermalSection.Body -Text ([string]$specs.Thermal.Note)
    } else {
        Add-T4WSpecNote -Body $thermalSection.Body -Text ([string]$specs.Thermal.Note)
    }
    $body.Children.Add($thermalSection.Panel) | Out-Null
}

function Render-T4WSpecsStorage {
    $body = $script:T4WSpecsRefs['StorageBody']
    if ($null -eq $body) { return }
    $body.Children.Clear()
    $specs = $script:T4WSpecsSnapshot
    if ($null -eq $specs) { return }

    $diskSection = New-T4WSpecSection -Title 'Physical disks'
    $diskRows = @()
    foreach ($disk in @($specs.Storage.Disks)) {
        $diskRows += , @(
            $disk.Name,
            (Format-T4WBytes -Bytes ([long]$disk.Size)),
            ([string]$disk.Media + ' / ' + [string]$disk.Bus),
            $disk.Health
        )
    }
    if ($diskRows.Count -gt 0) {
        Add-T4WSpecTable -Body $diskSection.Body -Headers @('Disk', 'Capacity', 'Type', 'Health') -Widths @('1*', '100', '120', '90') -Rows $diskRows
        foreach ($disk in @($specs.Storage.Disks)) {
            $diskDetail = New-Object System.Windows.Controls.StackPanel
            $diskDetail.Margin = New-Object System.Windows.Thickness(0, 9, 0, 2)
            $diskName = New-Object System.Windows.Controls.TextBlock
            $diskName.Style = $script:T4WWindow.FindResource('CellTitle')
            $diskName.Text = [string]$disk.Name
            $diskDetail.Children.Add($diskName) | Out-Null
            $diskMeta = New-Object System.Windows.Controls.TextBlock
            $diskMeta.Style = $script:T4WWindow.FindResource('NoteText')
            $diskMeta.FontSize = 10.5
            $diskMeta.Text = ('Firmware ' + [string]$disk.Firmware + '  -  ' + [string]$disk.Location + $(if ($script:T4WSpecsShowIdentifiers -and -not [string]::IsNullOrWhiteSpace([string]$disk.Serial)) { '  -  Serial ' + [string]$disk.Serial } else { '' }))
            $diskDetail.Children.Add($diskMeta) | Out-Null
            $diskSection.Body.Children.Add($diskDetail) | Out-Null
        }
    } else {
        Add-T4WSpecNote -Body $diskSection.Body -Text 'No physical disk inventory is available.'
    }
    $body.Children.Add($diskSection.Panel) | Out-Null

    $volumeSection = New-T4WSpecSection -Title 'Volumes'
    $volumeRows = @()
    foreach ($volume in @($specs.Storage.Volumes)) {
        $volumeRows += , @(
            ([string]$volume.Drive + ':'),
            $(if ([string]::IsNullOrWhiteSpace([string]$volume.Label)) { 'Local disk' } else { $volume.Label }),
            $volume.FileSystem,
            (Format-T4WBytes -Bytes ([long]$volume.Size)),
            (Format-T4WBytes -Bytes ([long]$volume.Free))
        )
    }
    if ($volumeRows.Count -gt 0) {
        Add-T4WSpecTable -Body $volumeSection.Body -Headers @('Drive', 'Label', 'File system', 'Size', 'Free') -Widths @('55', '1*', '100', '95', '95') -Rows $volumeRows
    } else {
        Add-T4WSpecNote -Body $volumeSection.Body -Text 'No logical volumes were reported.'
    }
    Add-T4WSpecNote -Body $volumeSection.Body -Text ([string]$specs.Storage.ReliabilityNote)
    $body.Children.Add($volumeSection.Panel) | Out-Null
}

function Render-T4WSpecsNetwork {
    $body = $script:T4WSpecsRefs['NetworkBody']
    if ($null -eq $body) { return }
    $body.Children.Clear()
    $specs = $script:T4WSpecsSnapshot
    if ($null -eq $specs) { return }

    $section = New-T4WSpecSection -Title 'Physical adapters'
    $adapters = @($specs.Network)
    if ($adapters.Count -eq 0) {
        Add-T4WSpecNote -Body $section.Body -Text 'No physical network adapters were reported.'
    }
    foreach ($adapter in $adapters) {
        $block = New-Object System.Windows.Controls.StackPanel
        $block.Margin = New-Object System.Windows.Thickness(0, 0, 0, 17)
        $titleRow = New-Object System.Windows.Controls.WrapPanel
        $titleRow.Orientation = [System.Windows.Controls.Orientation]::Horizontal
        $adapterTitle = New-Object System.Windows.Controls.TextBlock
        $adapterTitle.Style = $script:T4WWindow.FindResource('CellTitle')
        $adapterTitle.FontSize = 12
        $adapterTitle.Text = [string]$adapter.Name
        $adapterTitle.Margin = New-Object System.Windows.Thickness(0, 0, 8, 0)
        $titleRow.Children.Add($adapterTitle) | Out-Null
        $statusBadge = New-T4WBadge -Text ([string]$adapter.Status) -Tone $(if ([string]$adapter.Status -eq 'Connected') { 'accent' } else { 'muted' })
        $titleRow.Children.Add($statusBadge) | Out-Null
        $block.Children.Add($titleRow) | Out-Null
        $desc = New-Object System.Windows.Controls.TextBlock
        $desc.Style = $script:T4WWindow.FindResource('NoteText')
        $desc.FontSize = 10.5
        $desc.Text = [string]$adapter.Description
        $desc.Margin = New-Object System.Windows.Thickness(0, 2, 0, 6)
        $block.Children.Add($desc) | Out-Null
        Add-T4WSpecPair -Body $block -Label 'Link' -Value ([string]$adapter.Speed + ' - ' + [string]$adapter.AdapterType)
        Add-T4WSpecPair -Body $block -Label 'MAC address' -Value $(if ($script:T4WSpecsShowIdentifiers) { [string]$adapter.Mac } else { 'Hidden' }) -Muted:(-not $script:T4WSpecsShowIdentifiers)
        Add-T4WSpecPair -Body $block -Label 'IPv4' -Value $(if (@($adapter.IPv4).Count -gt 0) { @($adapter.IPv4) -join [Environment]::NewLine } else { 'None' })
        if (@($adapter.IPv6).Count -gt 0) { Add-T4WSpecPair -Body $block -Label 'IPv6' -Value (@($adapter.IPv6) -join [Environment]::NewLine) }
        Add-T4WSpecPair -Body $block -Label 'Gateway' -Value $(if (@($adapter.Gateway).Count -gt 0) { @($adapter.Gateway) -join [Environment]::NewLine } else { 'None' })
        if (@($adapter.DNS).Count -gt 0) { Add-T4WSpecPair -Body $block -Label 'DNS' -Value (@($adapter.DNS) -join [Environment]::NewLine) }
        if ($null -ne $adapter.Dhcp) { Add-T4WSpecPair -Body $block -Label 'DHCP' -Value $(if ($adapter.Dhcp) { 'Enabled' } else { 'Static' }) }
        $section.Body.Children.Add($block) | Out-Null
    }
    Add-T4WSpecNote -Body $section.Body -Text 'Physical adapters only. Loopback, virtual, and tunnel adapters are omitted.'
    $body.Children.Add($section.Panel) | Out-Null
}

function Render-T4WSpecsSecurity {
    $body = $script:T4WSpecsRefs['SecurityBody']
    if ($null -eq $body) { return }
    $body.Children.Clear()
    $specs = $script:T4WSpecsSnapshot
    if ($null -eq $specs) { return }
    $security = $specs.Security

    $postureSection = New-T4WSpecSection -Title 'Windows security posture'
    foreach ($row in @($security.Posture)) {
        $grid = New-Object System.Windows.Controls.Grid
        $grid.Margin = New-Object System.Windows.Thickness(0, 0, 0, 7)
        $colDot = New-Object System.Windows.Controls.ColumnDefinition
        $colDot.Width = [System.Windows.GridLength]::Auto
        $colLabel = New-Object System.Windows.Controls.ColumnDefinition
        $colLabel.Width = [System.Windows.GridLength]::new(150, [System.Windows.GridUnitType]::Pixel)
        $colValue = New-Object System.Windows.Controls.ColumnDefinition
        $colValue.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
        $grid.ColumnDefinitions.Add($colDot)
        $grid.ColumnDefinitions.Add($colLabel)
        $grid.ColumnDefinitions.Add($colValue)
        $dot = New-Object System.Windows.Controls.Border
        $dot.Width = 5; $dot.Height = 5
        $dot.Margin = New-Object System.Windows.Thickness(0, 5, 9, 0)
        $dot.VerticalAlignment = [System.Windows.VerticalAlignment]::Top
        $dot.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, (New-T4WDashboardToneBrush -Tone ([string]$row.Tone)))
        $grid.Children.Add($dot) | Out-Null
        $label = New-Object System.Windows.Controls.TextBlock
        $label.Style = $script:T4WWindow.FindResource('SpecKey')
        $label.Text = [string]$row.Label
        [System.Windows.Controls.Grid]::SetColumn($label, 1)
        $grid.Children.Add($label) | Out-Null
        $value = New-Object System.Windows.Controls.TextBlock
        $value.Style = $script:T4WWindow.FindResource('SpecValue')
        $value.Text = [string]$row.Value
        [System.Windows.Controls.Grid]::SetColumn($value, 2)
        $grid.Children.Add($value) | Out-Null
        if (-not [string]::IsNullOrWhiteSpace([string]$row.Detail)) { Set-T4WElementTooltip -Element $grid -Text ([string]$row.Detail) }
        $postureSection.Body.Children.Add($grid) | Out-Null
    }
    Add-T4WSpecNote -Body $postureSection.Body -Text 'Security values are read from Windows Security Center and Windows policy. Tweak4Windows never changes them.'
    $body.Children.Add($postureSection.Panel) | Out-Null

    $detailSection = New-T4WSpecSection -Title 'Protection details'
    Add-T4WSpecPair -Body $detailSection.Body -Label 'Antivirus' -Value ($(if ($security.Antivirus.Available) { $security.Antivirus.Name } else { 'Unavailable' }) + $(if ($security.Antivirus.Available) { ' - ' + $(if ($security.Antivirus.Enabled) { 'active' } else { 'protection off' }) } else { '' }))
    if ($null -ne $security.Antivirus.Products) {
        foreach ($product in @($security.Antivirus.Products)) {
            if (-not [string]::IsNullOrWhiteSpace([string]$product.Name)) {
                Add-T4WSpecPair -Body $detailSection.Body -Label ('  ' + $product.Name) -Value $(if ($product.Enabled) { 'On' } else { 'Off' }) -Muted:(-not $product.Enabled)
            }
        }
    }
    $firewallProfiles = @($security.Firewall.Profiles)
    if ($firewallProfiles.Count -gt 0) {
        $firewallText = @()
        foreach ($profile in $firewallProfiles) { $firewallText += ([string]$profile.Name + ': ' + $(if ($profile.Enabled) { 'on' } else { 'off' })) }
        Add-T4WSpecPair -Body $detailSection.Body -Label 'Firewall profiles' -Value ($firewallText -join ', ')
    } else {
        Add-T4WSpecPair -Body $detailSection.Body -Label 'Firewall profiles' -Value 'Unavailable' -Muted
    }
    Add-T4WSpecPair -Body $detailSection.Body -Label 'Secure Boot detail' -Value $security.SecureBoot.Detail
    Add-T4WSpecPair -Body $detailSection.Body -Label 'User Account Control' -Value $security.Uac.Detail
    Add-T4WSpecPair -Body $detailSection.Body -Label 'TPM' -Value (($security.Tpm.State) + $(if (-not [string]::IsNullOrWhiteSpace([string]$security.Tpm.Version)) { ' - ' + $security.Tpm.Version } else { '' }))
    Add-T4WSpecPair -Body $detailSection.Body -Label 'Virtualization-based security' -Value $(if ($security.Vbs.Available) { $security.Vbs.Status } else { 'Unavailable on this edition or PC' }) -Muted:(-not $security.Vbs.Available)
    if ($security.Vbs.Available -and @($security.Vbs.Running).Count -gt 0) {
        $services = @()
        if (@($security.Vbs.Running) -contains 1) { $services += 'Credential Guard' }
        if (@($security.Vbs.Running) -contains 2) { $services += 'Memory integrity' }
        if ($services.Count -gt 0) { Add-T4WSpecPair -Body $detailSection.Body -Label 'VBS services' -Value ($services -join ', ') }
    }
    $body.Children.Add($detailSection.Panel) | Out-Null

    $actions = New-Object System.Windows.Controls.StackPanel
    $actions.Orientation = [System.Windows.Controls.Orientation]::Horizontal
    $securityButton = New-Object System.Windows.Controls.Button
    $securityButton.Style = $script:T4WWindow.FindResource('SecondaryButton')
    $securityButton.Content = 'Open Windows Security'
    $securityButton.Padding = New-Object System.Windows.Thickness(12, 6, 12, 6)
    $securityButton.Add_Click({ Open-T4WWindowsSecurity })
    $actions.Children.Add($securityButton) | Out-Null
    $body.Children.Add($actions) | Out-Null
}

function Render-T4WSpecsTab {
    if (-not $script:T4WSpecsPageBuilt) { return }
    switch ($script:T4WSpecsTab) {
        'summary' { Render-T4WSpecsSummary }
        'hardware' { Render-T4WSpecsHardware }
        'storage' { Render-T4WSpecsStorage }
        'network' { Render-T4WSpecsNetwork }
        'security' { Render-T4WSpecsSecurity }
    }
}

function Render-T4WSpecsPage {
    foreach ($panelName in @('SpecSummaryPanel', 'SpecHardwarePanel', 'SpecStoragePanel', 'SpecNetworkPanel', 'SpecSecurityPanel')) {
        if ($script:T4WSpecsRefs.ContainsKey($panelName)) { $script:T4WSpecsRefs[$panelName].Visibility = [System.Windows.Visibility]::Collapsed }
    }
    $panelKey = switch ($script:T4WSpecsTab) {
        'summary' { 'SpecSummaryPanel' }
        'hardware' { 'SpecHardwarePanel' }
        'storage' { 'SpecStoragePanel' }
        'network' { 'SpecNetworkPanel' }
        'security' { 'SpecSecurityPanel' }
    }
    if ($script:T4WSpecsRefs.ContainsKey($panelKey)) { $script:T4WSpecsRefs[$panelKey].Visibility = [System.Windows.Visibility]::Visible }
    Render-T4WSpecsTab
    if ($null -ne $script:T4WSpecsSnapshot) {
        Set-T4WPageStat ('read-only - measured ' + ([datetime]$script:T4WSpecsSnapshot.GeneratedAt).ToString('HH:mm'))
    } else {
        Set-T4WPageStat 'read-only'
    }
}

function Refresh-T4WSpecsPage {
    Set-T4WBusy -Busy $true
    Set-T4WStatusMessage 'Reading hardware inventory...'
    try {
        $script:T4WSpecsSnapshot = Get-T4WSystemSpecs -Force
        Render-T4WSpecsPage
        Set-T4WStatusMessage 'Hardware inventory refreshed.'
    } catch {
        Set-T4WStatusMessage 'Hardware inventory could not be read.'
        Show-T4WInfo -Title 'Could not read specifications' -Message $_.Exception.Message -Detail $script:T4WLogFile
    } finally {
        Set-T4WBusy -Busy $false
    }
}

function Copy-T4WSpecs {
    if ($null -eq $script:T4WSpecsSnapshot) { return }
    try {
        $report = Get-T4WSpecsReport -Specs $script:T4WSpecsSnapshot -IncludeIdentifiers:$script:T4WSpecsShowIdentifiers
        [System.Windows.Clipboard]::SetText($report)
        Set-T4WStatusMessage $(if ($script:T4WSpecsShowIdentifiers) { 'Specifications copied with identifiers.' } else { 'Specifications copied; identifiers were left out.' })
    } catch {
        Show-T4WInfo -Title 'Could not copy specifications' -Message $_.Exception.Message
    }
}

function Initialize-T4WSpecsPage {
    if ($script:T4WSpecsPageBuilt) { return }
    $panel = $script:T4WWindow.FindName('SpecsPanel')
    if ($null -eq $panel) { return }
    $panel.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Stretch
    $panel.Children.Clear()
    $script:T4WSpecsRefs = @{}

    $toolbar = New-Object System.Windows.Controls.Grid
    $toolbar.Margin = New-Object System.Windows.Thickness(0, 0, 0, 14)
    $colLeft = New-Object System.Windows.Controls.ColumnDefinition
    $colLeft.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
    $colRight = New-Object System.Windows.Controls.ColumnDefinition
    $colRight.Width = [System.Windows.GridLength]::Auto
    $toolbar.ColumnDefinitions.Add($colLeft)
    $toolbar.ColumnDefinitions.Add($colRight)

    $identifierStack = New-Object System.Windows.Controls.StackPanel
    $identifierStack.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    $identifierRow = New-Object System.Windows.Controls.StackPanel
    $identifierRow.Orientation = [System.Windows.Controls.Orientation]::Horizontal
    $identifierCheck = New-Object System.Windows.Controls.Primitives.ToggleButton
    $identifierCheck.Style = $script:T4WWindow.FindResource('SquareCheck')
    $identifierCheck.IsChecked = $script:T4WSpecsShowIdentifiers
    $identifierCheck.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    [System.Windows.Automation.AutomationProperties]::SetName($identifierCheck, 'Show device identifiers')
    $identifierCheck.Add_Checked({
        $script:T4WSpecsShowIdentifiers = $true
        if ($script:T4WSpecsRefs.ContainsKey('IdentifierNote')) { $script:T4WSpecsRefs['IdentifierNote'].Text = 'Serial numbers and MAC addresses are visible in this session.' }
        Render-T4WSpecsTab
    })
    $identifierCheck.Add_Unchecked({
        $script:T4WSpecsShowIdentifiers = $false
        if ($script:T4WSpecsRefs.ContainsKey('IdentifierNote')) { $script:T4WSpecsRefs['IdentifierNote'].Text = 'Serial numbers and MAC addresses are hidden.' }
        Render-T4WSpecsTab
    })
    $identifierRow.Children.Add($identifierCheck) | Out-Null
    $identifierLabel = New-Object System.Windows.Controls.TextBlock
    $identifierLabel.Style = $script:T4WWindow.FindResource('NoteText')
    $identifierLabel.FontSize = 11
    $identifierLabel.Text = 'Show identifiers'
    $identifierLabel.Margin = New-Object System.Windows.Thickness(8, 0, 0, 0)
    $identifierLabel.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    $identifierRow.Children.Add($identifierLabel) | Out-Null
    $identifierStack.Children.Add($identifierRow) | Out-Null
    $identifierNote = New-Object System.Windows.Controls.TextBlock
    $identifierNote.Style = $script:T4WWindow.FindResource('InstrumentCaption')
    $identifierNote.Text = 'Serial numbers and MAC addresses are hidden.'
    $identifierNote.Margin = New-Object System.Windows.Thickness(0, 3, 0, 0)
    $identifierStack.Children.Add($identifierNote) | Out-Null
    $toolbar.Children.Add($identifierStack) | Out-Null

    $actions = New-Object System.Windows.Controls.StackPanel
    $actions.Orientation = [System.Windows.Controls.Orientation]::Horizontal
    $actions.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Right
    $refreshButton = New-Object System.Windows.Controls.Button
    $refreshButton.Style = $script:T4WWindow.FindResource('SecondaryButton')
    $refreshButton.Content = 'Refresh'
    $refreshButton.MinWidth = 80
    $refreshButton.Padding = New-Object System.Windows.Thickness(10, 5, 10, 5)
    $refreshButton.Margin = New-Object System.Windows.Thickness(0, 0, 8, 0)
    $refreshButton.Add_Click({ Refresh-T4WSpecsPage })
    $actions.Children.Add($refreshButton) | Out-Null
    $copyButton = New-Object System.Windows.Controls.Button
    $copyButton.Style = $script:T4WWindow.FindResource('SecondaryButton')
    $copyButton.Content = 'Copy specs'
    $copyButton.Padding = New-Object System.Windows.Thickness(10, 5, 10, 5)
    $copyButton.Add_Click({ Copy-T4WSpecs })
    $actions.Children.Add($copyButton) | Out-Null
    [System.Windows.Controls.Grid]::SetColumn($actions, 1)
    $toolbar.Children.Add($actions) | Out-Null
    $panel.Children.Add($toolbar) | Out-Null

    $tabs = New-Object System.Windows.Controls.StackPanel
    $tabs.Orientation = [System.Windows.Controls.Orientation]::Horizontal
    $tabs.Margin = New-Object System.Windows.Thickness(0, 0, 0, 16)
    $tabSpecs = @(
        @{ Id = 'summary'; Label = 'Summary' },
        @{ Id = 'hardware'; Label = 'Hardware' },
        @{ Id = 'storage'; Label = 'Storage' },
        @{ Id = 'network'; Label = 'Network' },
        @{ Id = 'security'; Label = 'Security' }
    )
    foreach ($tabSpec in $tabSpecs) {
        $tab = New-Object System.Windows.Controls.RadioButton
        $tab.Style = $script:T4WWindow.FindResource('TabRadio')
        $tab.Content = [string]$tabSpec.Label
        $tab.GroupName = 'T4WSpecsTab'
        $tab.Tag = [string]$tabSpec.Id
        $tab.IsChecked = ($script:T4WSpecsTab -eq [string]$tabSpec.Id)
        $tab.Add_Checked({
            param($sender, $eventArgs)
            if (-not $script:T4WSpecsSuppressTab) { Set-T4WSpecsTab -Tab ([string]$sender.Tag) }
        })
        $tabs.Children.Add($tab) | Out-Null
        $key = switch ([string]$tabSpec.Id) {
            'summary' { 'TabSummary' }
            'hardware' { 'TabHardware' }
            'storage' { 'TabStorage' }
            'network' { 'TabNetwork' }
            'security' { 'TabSecurity' }
        }
        $script:T4WSpecsRefs[$key] = $tab
    }
    $panel.Children.Add($tabs) | Out-Null

    $panels = @(
        @{ Name = 'SpecSummaryPanel'; Key = 'SummaryBody' },
        @{ Name = 'SpecHardwarePanel'; Key = 'HardwareBody' },
        @{ Name = 'SpecStoragePanel'; Key = 'StorageBody' },
        @{ Name = 'SpecNetworkPanel'; Key = 'NetworkBody' },
        @{ Name = 'SpecSecurityPanel'; Key = 'SecurityBody' }
    )
    foreach ($spec in $panels) {
        $hostPanel = New-Object System.Windows.Controls.StackPanel
        $hostPanel.Visibility = [System.Windows.Visibility]::Collapsed
        $panel.Children.Add($hostPanel) | Out-Null
        $script:T4WSpecsRefs[[string]$spec.Name] = $hostPanel
        $script:T4WSpecsRefs[[string]$spec.Key] = $hostPanel
    }

    $script:T4WSpecsRefs['IdentifierCheck'] = $identifierCheck
    $script:T4WSpecsRefs['IdentifierNote'] = $identifierNote
    $script:T4WSpecsPageBuilt = $true
    Set-T4WSpecsTab -Tab $script:T4WSpecsTab
}

function Stop-T4WSpecsBoot {
    if ($null -ne $script:T4WSpecsBootTimer) {
        try { $script:T4WSpecsBootTimer.Stop() } catch { }
        $script:T4WSpecsBootTimer = $null
    }
}

function Show-T4WSpecsPage {
    Initialize-T4WSpecsPage
    $script:T4WSpecsSnapshot = $script:T4WSpecsCache
    if ($null -ne $script:T4WSpecsSnapshot) {
        Render-T4WSpecsPage
        return
    }
    if ($script:T4WIsRender) {
        $script:T4WSpecsSnapshot = Get-T4WSystemSpecs -Force
        Render-T4WSpecsPage
        return
    }
    Render-T4WSpecsPage
    Set-T4WPageStat 'reading...'
    if ($null -ne $script:T4WSpecsBootTimer) { return }
    $timer = New-Object System.Windows.Threading.DispatcherTimer
    $timer.Interval = [TimeSpan]::FromMilliseconds(120)
    $timer.Add_Tick({
        $senderTimer = $script:T4WSpecsBootTimer
        if ($null -ne $senderTimer) { try { $senderTimer.Stop() } catch { } }
        $script:T4WSpecsBootTimer = $null
        if ($script:T4WView -ne 'specs') { return }
        try {
            $script:T4WSpecsSnapshot = Get-T4WSystemSpecs -Force
            Render-T4WSpecsPage
            Set-T4WStatusMessage 'Hardware inventory loaded.'
        } catch {
            Set-T4WPageStat 'read-only'
            Set-T4WStatusMessage 'Hardware inventory could not be read.'
        }
    })
    $timer.Start()
    $script:T4WSpecsBootTimer = $timer
}
