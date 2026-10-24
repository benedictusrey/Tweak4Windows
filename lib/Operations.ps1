# Operations.ps1 - part of Tweak4Windows
# Shared helpers for cleanup, uninstall leftovers, startup management, and
# safe quarantine. Loaded after Engine.ps1.

$script:T4WProtectedLeafNames = @(
    'windows', 'microsoft', 'commonfiles', 'windowsapps', 'packagecache',
    'installer', 'winsxs', 'system32', 'syswow64', 'temp', 'packages',
    'microsoftshared', 'microsoftnet', 'internetexplorer', 'windowsdefender',
    'programfiles', 'programfilesx86', 'programdata', 'users', 'public',
    'default', 'allusers', 'startmenu', 'programs', 'startup', 'appdata',
    'local', 'roaming', 'locallow', 'desktop', 'documents', 'downloads',
    'pictures', 'music', 'videos', 'applicationdata'
)
$script:T4WQuarantineTestRoots = @()

function Format-T4WBytes {
    param([long]$Bytes)
    if ($Bytes -lt 0) { return '0 B' }
    if ($Bytes -lt 1024) { return ([string]$Bytes + ' B') }
    $units = @('KB', 'MB', 'GB', 'TB')
    $value = [double]$Bytes / 1024.0
    $index = 0
    while ($value -ge 1024.0 -and $index -lt ($units.Count - 1)) {
        $value = $value / 1024.0
        $index++
    }
    if ($value -ge 100) {
        return ('{0:0} {1}' -f $value, $units[$index])
    }
    return ('{0:0.0} {1}' -f $value, $units[$index])
}

function Format-T4WCount {
    param([long]$Count)
    return $Count.ToString('N0')
}

function Get-T4WStableId {
    param([string]$Text)
    $sha = [System.Security.Cryptography.SHA1]::Create()
    try {
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($Text)
        $hash = $sha.ComputeHash($bytes)
        return ([System.BitConverter]::ToString($hash) -replace '-', '').ToLowerInvariant().Substring(0, 20)
    } finally {
        $sha.Dispose()
    }
}

function Get-T4WAllowedQuarantineRoots {
    $candidates = @(
        $env:ProgramFiles,
        ${env:ProgramFiles(x86)},
        $env:ProgramData,
        $env:LOCALAPPDATA,
        $env:APPDATA,
        (Join-Path -Path $env:USERPROFILE -ChildPath 'AppData\LocalLow')
    )
    $roots = @()
    foreach ($candidate in $candidates) {
        if ([string]::IsNullOrWhiteSpace($candidate)) { continue }
        try {
            $full = [System.IO.Path]::GetFullPath($candidate).TrimEnd('\')
            if (Test-Path -LiteralPath $full) {
                $roots += $full
            }
        } catch { }
    }
    foreach ($candidate in @($script:T4WQuarantineTestRoots)) {
        if ([string]::IsNullOrWhiteSpace($candidate)) { continue }
        try {
            $full = [System.IO.Path]::GetFullPath($candidate).TrimEnd('\')
            if (Test-Path -LiteralPath $full) { $roots += $full }
        } catch { }
    }
    return @($roots | Sort-Object -Unique)
}

function Test-T4WPathUnderRoots {
    param([string]$Path, [string[]]$Roots)
    if ([string]::IsNullOrWhiteSpace($Path)) { return $false }
    try { $full = [System.IO.Path]::GetFullPath($Path).TrimEnd('\') } catch { return $false }
    foreach ($root in @($Roots)) {
        if ([string]::IsNullOrWhiteSpace($root)) { continue }
        try {
            $trimmed = [System.IO.Path]::GetFullPath($root).TrimEnd('\')
        } catch { continue }
        if ($full.Length -gt $trimmed.Length -and $full.StartsWith($trimmed + '\', [System.StringComparison]::OrdinalIgnoreCase)) {
            return $true
        }
    }
    return $false
}

function Test-T4WPathInsideRoot {
    param([string]$Path, [string]$Root)
    if ([string]::IsNullOrWhiteSpace($Path) -or [string]::IsNullOrWhiteSpace($Root)) { return $false }
    try {
        $full = [System.IO.Path]::GetFullPath($Path).TrimEnd('\')
        $trimmed = [System.IO.Path]::GetFullPath($Root).TrimEnd('\')
    } catch { return $false }
    return ($full.Length -gt $trimmed.Length -and $full.StartsWith($trimmed + '\', [System.StringComparison]::OrdinalIgnoreCase))
}

function Test-T4WPathChainNoReparse {
    param([string]$Path)
    try {
        $full = [System.IO.Path]::GetFullPath($Path).TrimEnd('\')
    } catch { return $false }
    $root = [System.IO.Path]::GetPathRoot($full)
    if ([string]::IsNullOrWhiteSpace($root)) { return $false }
    $relative = $full.Substring($root.Length)
    $current = $root.TrimEnd('\')
    if ([string]::IsNullOrWhiteSpace($current)) { return $false }
    foreach ($segment in @($relative -split '\\')) {
        if ([string]::IsNullOrWhiteSpace($segment)) { continue }
        $current = $current + '\' + $segment
        if (-not (Test-Path -LiteralPath $current)) { continue }
        try {
            $attributes = [System.IO.File]::GetAttributes($current)
            if (($attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { return $false }
        } catch { return $false }
    }
    return $true
}

function Test-T4WQuarantinePath {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return $false }
    try { $full = [System.IO.Path]::GetFullPath($Path).TrimEnd('\') } catch { return $false }
    if (-not (Test-Path -LiteralPath $full)) { return $false }
    if (-not (Test-T4WPathUnderRoots -Path $full -Roots (Get-T4WAllowedQuarantineRoots))) { return $false }
    if (-not (Test-T4WPathChainNoReparse -Path $full)) { return $false }

    $leaf = [System.IO.Path]::GetFileName($full)
    if ([string]::IsNullOrWhiteSpace($leaf)) { return $false }
    $normalizedLeaf = ConvertTo-T4WNormalizedName $leaf
    if ($script:T4WProtectedLeafNames -contains $normalizedLeaf.ToLowerInvariant()) { return $false }

    if (-not [string]::IsNullOrWhiteSpace($script:T4WDataDir)) {
        if (Test-T4WPathInsideRoot -Path $full -Root (Join-Path $script:T4WDataDir 'Quarantine')) { return $false }
        if (Test-T4WPathInsideRoot -Path $full -Root $script:T4WDataDir) { return $false }
    }
    return $true
}

function Test-T4WQuarantineDestination {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return $false }
    try { $full = [System.IO.Path]::GetFullPath($Path).TrimEnd('\') } catch { return $false }
    if (-not (Test-T4WPathUnderRoots -Path $full -Roots (Get-T4WAllowedQuarantineRoots))) {
        return $false
    }
    $leaf = [System.IO.Path]::GetFileName($full)
    if ([string]::IsNullOrWhiteSpace($leaf)) { return $false }
    if ($script:T4WProtectedLeafNames -contains (ConvertTo-T4WNormalizedName $leaf).ToLowerInvariant()) { return $false }
    if (-not [string]::IsNullOrWhiteSpace($script:T4WDataDir) -and (Test-T4WPathInsideRoot -Path $full -Root $script:T4WDataDir)) { return $false }
    if (-not (Test-T4WPathChainNoReparse -Path $full)) { return $false }
    return $true
}

function ConvertTo-T4WNormalizedName {
    param([string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return '' }
    return [regex]::Replace($Text.ToLowerInvariant(), '[^\p{L}\p{Nd}]+', '')
}

function Split-T4WNameWords {
    param([string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return @() }
    $matches = [regex]::Matches($Text.ToLowerInvariant(), '[\p{L}\p{Nd}]{3,}')
    $words = @()
    foreach ($match in $matches) { $words += $match.Value }
    return @($words)
}

function Get-T4WProductIdentity {
    param(
        [string]$DisplayName,
        [string]$Publisher,
        [string]$InstallLocation = '',
        [string]$ExtraText = ''
    )

    $stopWords = @(
        'microsoft', 'windows', 'corporation', 'corp', 'incorporated', 'inc',
        'llc', 'ltd', 'limited', 'gmbh', 'company', 'technologies', 'technology',
        'software', 'systems', 'system', 'solutions', 'services', 'service',
        'studio', 'app', 'apps', 'application', 'applications', 'desktop',
        'client', 'server', 'tool', 'tools', 'utility', 'utilities', 'driver',
        'drivers', 'runtime', 'redistributable', 'framework', 'package',
        'installer', 'setup', 'update', 'updater', 'updates', 'helper', 'agent',
        'plugin', 'plugins', 'extension', 'extensions', 'support', 'assistant',
        'manager', 'control', 'center', 'media', 'player', 'editor', 'viewer',
        'suite', 'professional', 'pro', 'premium', 'standard', 'home', 'basic',
        'free', 'trial', 'beta', 'preview', 'x64', 'x86', '64bit', '32bit',
        'for', 'and', 'the', 'with', 'from', 'your', 'edition', 'version',
        'adobe', 'google', 'apple', 'oracle', 'intel', 'nvidia', 'amd',
        'realtek', 'dell', 'lenovo', 'asus', 'acer', 'samsung', 'sony'
    )
    $publisherStopWords = @(
        'microsoft', 'google', 'apple', 'adobe', 'oracle', 'intel', 'nvidia',
        'advanced', 'micro', 'devices', 'realtek', 'dell', 'hewlett', 'packard',
        'lenovo', 'asus', 'acer', 'samsung', 'sony', 'canon', 'brother',
        'logitech', 'razer', 'corsair', 'valve', 'steam'
    )

    $fullName = ConvertTo-T4WNormalizedName $DisplayName
    $words = @(Split-T4WNameWords $DisplayName | Where-Object { $stopWords -notcontains $_ })
    $publisherWords = @(Split-T4WNameWords $Publisher | Where-Object { $stopWords -notcontains $_ -and $publisherStopWords -notcontains $_ })

    $tokens = @()
    foreach ($word in @($words)) {
        if ($word.Length -ge 3 -and $word -notmatch '^\d+$' -and $tokens -notcontains $word) {
            $tokens += $word
        }
    }

    if (-not [string]::IsNullOrWhiteSpace($InstallLocation)) {
        $leaf = [System.IO.Path]::GetFileName($InstallLocation.TrimEnd('\'))
        foreach ($word in @(Split-T4WNameWords $leaf)) {
            if ($stopWords -notcontains $word -and $word.Length -ge 4 -and $tokens -notcontains $word) {
                $tokens += $word
            }
        }
    }

    foreach ($word in @(Split-T4WNameWords $ExtraText)) {
        if ($stopWords -notcontains $word -and $word.Length -ge 4 -and $tokens -notcontains $word) {
            $tokens += $word
        }
    }

    return [pscustomobject]@{
        FullName       = $fullName
        Tokens         = @($tokens)
        PublisherWords = @($publisherWords)
        DisplayName    = $DisplayName
        Publisher      = $Publisher
    }
}

function Get-T4WNameMatch {
    param([string]$LeafName, $Identity)
    $leaf = ConvertTo-T4WNormalizedName $LeafName
    if ([string]::IsNullOrWhiteSpace($leaf) -or $null -eq $Identity) {
        return [pscustomobject]@{ Match = $false; Confidence = ''; Reason = '' }
    }

    if ($Identity.FullName.Length -ge 6 -and $leaf.Contains($Identity.FullName)) {
        return [pscustomobject]@{ Match = $true; Confidence = 'High'; Reason = 'name contains the full product name' }
    }

    $best = [pscustomobject]@{ Match = $false; Confidence = ''; Reason = '' }
    foreach ($token in @($Identity.Tokens)) {
        if ($token.Length -ge 6 -and $leaf.Contains($token)) {
            return [pscustomobject]@{ Match = $true; Confidence = 'High'; Reason = ('name contains "' + $token + '"') }
        }
        if ($token.Length -ge 4 -and $leaf.Contains($token)) {
            if ($best.Confidence -ne 'High') {
                $best = [pscustomobject]@{ Match = $true; Confidence = 'Medium'; Reason = ('name contains "' + $token + '"') }
            }
        }
        if ($token.Length -eq 3 -and $leaf -eq $token) {
            if ([string]::IsNullOrWhiteSpace($best.Confidence)) {
                $best = [pscustomobject]@{ Match = $true; Confidence = 'Medium'; Reason = ('name matches "' + $token + '"') }
            }
        }
    }

    foreach ($publisherToken in @($Identity.PublisherWords)) {
        if ($publisherToken.Length -ge 4 -and $leaf.Contains($publisherToken)) {
            if ([string]::IsNullOrWhiteSpace($best.Confidence)) {
                $best = [pscustomobject]@{ Match = $true; Confidence = 'Medium'; Reason = ('name contains publisher "' + $publisherToken + '"') }
            }
            break
        }
    }
    return $best
}

function Get-T4WPathSize {
    param([string]$Path)
    $result = [pscustomobject]@{ Bytes = 0L; Files = 0; Errors = 0 }
    if ([string]::IsNullOrWhiteSpace($Path) -or -not (Test-Path -LiteralPath $Path)) { return $result }
    $item = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    if ($null -eq $item) { return $result }
    if (-not $item.PSIsContainer) {
        $result.Bytes = [long]$item.Length
        $result.Files = 1
        return $result
    }

    $stack = New-Object System.Collections.Stack
    $stack.Push($item.FullName)
    while ($stack.Count -gt 0) {
        $directory = [string]$stack.Pop()
        try {
            $entries = [System.IO.Directory]::EnumerateFileSystemEntries($directory)
        } catch {
            $result.Errors++
            continue
        }
        foreach ($entry in $entries) {
            try {
                $attributes = [System.IO.File]::GetAttributes($entry)
                if (($attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { continue }
                if (($attributes -band [System.IO.FileAttributes]::Directory) -ne 0) {
                    $stack.Push($entry)
                } else {
                    $info = New-Object System.IO.FileInfo($entry)
                    $result.Bytes += $info.Length
                    $result.Files++
                }
            } catch {
                $result.Errors++
            }
        }
    }
    return $result
}

function Get-T4WLeafSafeName {
    param([string]$Path, [int]$Index)
    $leaf = [System.IO.Path]::GetFileName($Path.TrimEnd('\'))
    if ([string]::IsNullOrWhiteSpace($leaf)) { $leaf = 'item' }
    foreach ($char in [System.IO.Path]::GetInvalidFileNameChars()) {
        $leaf = $leaf.Replace([string]$char, '_')
    }
    if ($leaf.Length -gt 70) { $leaf = $leaf.Substring(0, 70) }
    return ('{0:D3}_{1}' -f $Index, $leaf)
}

function Write-T4WQuarantineManifest {
    param([string]$BatchPath, $Manifest)
    $path = Join-Path $BatchPath 'manifest.json'
    $json = ConvertTo-Json -InputObject $Manifest -Depth 20
    $temp = $path + '.tmp'
    [System.IO.File]::WriteAllText($temp, $json, (New-Object System.Text.UTF8Encoding($false)))
    Move-Item -LiteralPath $temp -Destination $path -Force
}

function New-T4WQuarantineBatch {
    param(
        [string]$Source,
        [object[]]$Entries
    )

    $roots = Get-T4WAllowedQuarantineRoots
    $accepted = @()
    $rejected = @()
    $seen = @{}

    $normalizedEntries = @()
    foreach ($entry in @($Entries)) {
        if ($null -eq $entry) { continue }
        $path = [string]$entry.Path
        if ([string]::IsNullOrWhiteSpace($path)) { continue }
        try { $full = [System.IO.Path]::GetFullPath($path).TrimEnd('\') } catch { continue }
        if ($seen.ContainsKey($full.ToLowerInvariant())) { continue }
        $seen[$full.ToLowerInvariant()] = $true

        if (-not (Test-T4WQuarantinePath -Path $full)) {
            $rejected += $full
            continue
        }
        $isDirectory = (Get-Item -LiteralPath $full -Force).PSIsContainer
        $size = 0L
        if ($null -ne $entry.PSObject.Properties['SizeBytes']) { $size = [long]$entry.SizeBytes }
        if ($size -le 0) {
            $sizeInfo = Get-T4WPathSize -Path $full
            $size = [long]$sizeInfo.Bytes
        }
        $normalizedEntries += [pscustomobject]@{
            Path        = $full
            Kind        = if ($isDirectory) { 'Directory' } else { 'File' }
            SizeBytes   = $size
            Reason      = if ($null -ne $entry.PSObject.Properties['Reason']) { [string]$entry.Reason } else { '' }
            Confidence  = if ($null -ne $entry.PSObject.Properties['Confidence']) { [string]$entry.Confidence } else { '' }
        }
    }

    foreach ($entry in @($normalizedEntries | Sort-Object { $_.Path.Length })) {
        $ancestorSelected = $false
        foreach ($already in @($accepted)) {
            if ($already.Kind -eq 'Directory' -and (Test-T4WPathInsideRoot -Path $entry.Path -Root $already.Path)) {
                $ancestorSelected = $true
                break
            }
        }
        if (-not $ancestorSelected) { $accepted += $entry }
    }

    if ($accepted.Count -eq 0) {
        return [pscustomobject]@{
            BatchId = $null; Source = $Source; BatchPath = $null
            Moved = 0; Bytes = 0L; Failed = @(); Rejected = @($rejected); BatchRemoved = $true
        }
    }

    $root = Join-Path $script:T4WDataDir 'Quarantine'
    if (-not (Test-Path -LiteralPath $root)) { New-Item -ItemType Directory -Path $root -Force | Out-Null }
    $batchId = (Get-Date).ToString('yyyyMMdd-HHmmss') + '-' + ([guid]::NewGuid().ToString('N').Substring(0, 6))
    $batchPath = Join-Path $root $batchId
    $payloadPath = Join-Path $batchPath 'payload'
    New-Item -ItemType Directory -Path $payloadPath -Force | Out-Null

    $manifest = [ordered]@{
        Version   = 1
        BatchId   = $batchId
        CreatedAt = (Get-Date).ToString('o')
        Source    = $Source
        Entries   = @()
    }
    Write-T4WQuarantineManifest -BatchPath $batchPath -Manifest $manifest

    $moved = 0
    $bytes = 0L
    $failed = @()
    $index = 0
    foreach ($entry in $accepted) {
        $storedName = Get-T4WLeafSafeName -Path $entry.Path -Index $index
        $destination = Join-Path $payloadPath $storedName
        $status = 'Stored'
        $errorMessage = ''
        try {
            if ($entry.Kind -eq 'Directory') {
                [System.IO.Directory]::Move($entry.Path, $destination)
            } else {
                [System.IO.File]::Move($entry.Path, $destination)
            }
            $moved++
            $bytes += [long]$entry.SizeBytes
        } catch {
            $status = 'Failed'
            $errorMessage = $_.Exception.Message
            $failed += [pscustomobject]@{ Path = $entry.Path; Error = $errorMessage }
        }

        $record = [ordered]@{
            Index        = $index
            OriginalPath = $entry.Path
            StoredName   = $storedName
            Kind         = $entry.Kind
            SizeBytes    = [long]$entry.SizeBytes
            Reason       = $entry.Reason
            Confidence   = $entry.Confidence
            Status       = $status
            MovedAt      = (Get-Date).ToString('o')
            Error        = $errorMessage
        }
        $manifest.Entries = @($manifest.Entries) + @([pscustomobject]$record)
        Write-T4WQuarantineManifest -BatchPath $batchPath -Manifest $manifest
        $index++
    }

    if ($moved -eq 0) {
        try { Remove-Item -LiteralPath $batchPath -Recurse -Force -ErrorAction SilentlyContinue } catch { }
        return [pscustomobject]@{
            BatchId = $null; Source = $Source; BatchPath = $null
            Moved = 0; Bytes = 0L; Failed = @($failed); Rejected = @($rejected); BatchRemoved = $true
        }
    }

    Write-T4WLog ('Quarantined ' + $moved + ' item(s) from ' + $Source + ' into ' + $batchId + '.')
    return [pscustomobject]@{
        BatchId     = $batchId
        Source      = $Source
        BatchPath   = $batchPath
        Moved       = $moved
        Bytes       = $bytes
        Failed      = @($failed)
        Rejected    = @($rejected)
        BatchRemoved = $false
    }
}

function Get-T4WQuarantineBatches {
    $root = Join-Path $script:T4WDataDir 'Quarantine'
    if (-not (Test-Path -LiteralPath $root)) { return @() }

    $batches = @()
    foreach ($directory in @(Get-ChildItem -LiteralPath $root -Directory -Force -ErrorAction SilentlyContinue)) {
        $manifestPath = Join-Path $directory.FullName 'manifest.json'
        if (-not (Test-Path -LiteralPath $manifestPath)) { continue }
        try {
            $manifest = ConvertFrom-Json -InputObject ([System.IO.File]::ReadAllText($manifestPath))
        } catch {
            Write-T4WLog ('WARN quarantine manifest unreadable at ' + $manifestPath)
            continue
        }
        $stored = @($manifest.Entries | Where-Object { [string]$_.Status -eq 'Stored' })
        $bytes = 0L
        foreach ($entry in $stored) { $bytes += [long]$entry.SizeBytes }
        $created = $null
        try { $created = [datetime]::Parse([string]$manifest.CreatedAt) } catch { }
        $batches += [pscustomobject]@{
            BatchId     = [string]$manifest.BatchId
            Source      = [string]$manifest.Source
            CreatedAt   = $created
            Path        = $directory.FullName
            Manifest    = $manifest
            Entries     = @($manifest.Entries)
            StoredCount = $stored.Count
            TotalCount  = @($manifest.Entries).Count
            Bytes       = $bytes
        }
    }
    return @($batches | Sort-Object CreatedAt -Descending)
}

function Restore-T4WQuarantineBatch {
    param($Batch)

    if ($null -eq $Batch -or [string]::IsNullOrWhiteSpace([string]$Batch.Path)) {
        throw 'The quarantine batch was not found.'
    }
    $manifestPath = Join-Path $Batch.Path 'manifest.json'
    if (-not (Test-Path -LiteralPath $manifestPath)) {
        throw 'The quarantine manifest is missing.'
    }
    $manifest = ConvertFrom-Json -InputObject ([System.IO.File]::ReadAllText($manifestPath))
    $restored = 0
    $failed = @()

    foreach ($entry in @($manifest.Entries)) {
        if ([string]$entry.Status -ne 'Stored') { continue }
        $storedPath = Join-Path (Join-Path $Batch.Path 'payload') ([string]$entry.StoredName)
        if (-not (Test-Path -LiteralPath $storedPath)) {
            $entry.Status = 'Missing'
            $failed += [pscustomobject]@{ Path = [string]$entry.OriginalPath; Error = 'Quarantined copy is missing.' }
            continue
        }
        $original = [string]$entry.OriginalPath
        if (-not (Test-T4WQuarantineDestination -Path $original)) {
            $failed += [pscustomobject]@{ Path = $original; Error = 'The original location is not allowed or protected.' }
            continue
        }
        if (Test-Path -LiteralPath $original) {
            $failed += [pscustomobject]@{ Path = $original; Error = 'An item already exists at this location.' }
            continue
        }
        try {
            $parent = Split-Path -Parent $original
            if (-not (Test-Path -LiteralPath $parent)) {
                New-Item -ItemType Directory -Path $parent -Force | Out-Null
            }
            if ([string]$entry.Kind -eq 'Directory') {
                [System.IO.Directory]::Move($storedPath, $original)
            } else {
                [System.IO.File]::Move($storedPath, $original)
            }
            $entry.Status = 'Restored'
            $entry | Add-Member -NotePropertyName RestoredAt -NotePropertyValue (Get-Date).ToString('o') -Force
            $restored++
        } catch {
            $failed += [pscustomobject]@{ Path = $original; Error = $_.Exception.Message }
        }
        Write-T4WQuarantineManifest -BatchPath $Batch.Path -Manifest $manifest
    }

    $remaining = @($manifest.Entries | Where-Object { [string]$_.Status -eq 'Stored' })
    $removed = $false
    if ($remaining.Count -eq 0) {
        try {
            Remove-Item -LiteralPath $Batch.Path -Recurse -Force -ErrorAction Stop
            $removed = $true
        } catch { }
    }
    Write-T4WLog ('Restored ' + $restored + ' quarantined item(s); ' + $failed.Count + ' failed.')
    return [pscustomobject]@{ Restored = $restored; Failed = @($failed); BatchRemoved = $removed }
}

function Remove-T4WQuarantineBatch {
    param($Batch)
    if ($null -eq $Batch -or [string]::IsNullOrWhiteSpace([string]$Batch.Path)) {
        throw 'The quarantine batch was not found.'
    }
    $root = Join-Path $script:T4WDataDir 'Quarantine'
    if (-not (Test-T4WPathInsideRoot -Path $Batch.Path -Root $root)) {
        throw 'The quarantine batch path is outside the quarantine folder.'
    }
    Remove-Item -LiteralPath $Batch.Path -Recurse -Force -ErrorAction Stop
    Write-T4WLog ('Permanently deleted quarantine batch ' + $Batch.BatchId + '.')
}

function Get-T4WQuarantineSummary {
    $batches = @(Get-T4WQuarantineBatches)
    $items = 0
    $bytes = 0L
    foreach ($batch in $batches) {
        $items += [int]$batch.StoredCount
        $bytes += [long]$batch.Bytes
    }
    return [pscustomobject]@{ Batches = $batches.Count; Items = $items; Bytes = $bytes }
}
