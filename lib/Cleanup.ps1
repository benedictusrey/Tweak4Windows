# Cleanup.ps1 - part of Tweak4Windows
# Allowlisted cleanup of temporary files and caches. Every target is defined
# by this module; no arbitrary user paths are accepted by the cleaner.

$script:T4WCleanupNativeAvailable = $false
try {
    Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Text.RegularExpressions;

public class T4WCleanupScanResult {
    public long Files;
    public long Bytes;
    public long Skipped;
    public bool Truncated;
    public string Error;
}

public static class T4WCleanupNative {
    public static T4WCleanupScanResult Process(string root, DateTime cutoffUtc, string[] patterns, bool delete, int maxFiles, int timeoutMs) {
        var result = new T4WCleanupScanResult();
        result.Error = "";
        if (string.IsNullOrEmpty(root) || !Directory.Exists(root)) { return result; }

        var regexes = new List<Regex>();
        if (patterns != null) {
            foreach (var pattern in patterns) {
                if (string.IsNullOrEmpty(pattern)) { continue; }
                string escaped = Regex.Escape(pattern);
                escaped = escaped.Replace("\\*", ".*").Replace("\\?", ".");
                regexes.Add(new Regex("^" + escaped + "$", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant));
            }
        }

        var dirs = new List<DirectoryInfo>();
        var stack = new Stack<DirectoryInfo>();
        try {
            var rootInfo = new DirectoryInfo(root);
            if ((rootInfo.Attributes & FileAttributes.ReparsePoint) != 0) { return result; }
            stack.Push(rootInfo);
        } catch (Exception ex) {
            result.Error = ex.Message;
            result.Skipped++;
            return result;
        }

        var watch = Stopwatch.StartNew();
        long processed = 0;
        bool stop = false;
        while (stack.Count > 0 && !stop) {
            var dir = stack.Pop();
            try {
                if ((dir.Attributes & FileAttributes.ReparsePoint) != 0) { continue; }
            } catch {
                result.Skipped++;
                continue;
            }

            try {
                foreach (var file in dir.EnumerateFiles()) {
                    processed++;
                    if ((processed % 256) == 0 && watch.ElapsedMilliseconds > timeoutMs) {
                        result.Truncated = true;
                        stop = true;
                        break;
                    }
                    if (processed > maxFiles) {
                        result.Truncated = true;
                        stop = true;
                        break;
                    }

                    bool match = true;
                    if (regexes.Count > 0) {
                        match = false;
                        foreach (var regex in regexes) {
                            if (regex.IsMatch(file.Name)) { match = true; break; }
                        }
                    }
                    if (!match) { continue; }
                    if (cutoffUtc > DateTime.MinValue && file.LastWriteTimeUtc >= cutoffUtc) { continue; }

                    long length = 0;
                    try { length = file.Length; } catch { result.Skipped++; continue; }
                    if (delete) {
                        try {
                            file.Delete();
                        } catch (Exception ex) {
                            result.Skipped++;
                            if (result.Error.Length == 0) { result.Error = ex.Message; }
                            continue;
                        }
                    }
                    result.Files++;
                    result.Bytes += length;
                }
            } catch (Exception ex) {
                result.Skipped++;
                if (result.Error.Length == 0) { result.Error = ex.Message; }
            }
            if (stop) { break; }

            try {
                foreach (var sub in dir.EnumerateDirectories()) {
                    try {
                        if ((sub.Attributes & FileAttributes.ReparsePoint) != 0) { continue; }
                        stack.Push(sub);
                        if (delete) { dirs.Add(sub); }
                    } catch {
                        result.Skipped++;
                    }
                }
            } catch (Exception ex) {
                result.Skipped++;
                if (result.Error.Length == 0) { result.Error = ex.Message; }
            }
        }

        if (delete) {
            dirs.Sort((a, b) => b.FullName.Length.CompareTo(a.FullName.Length));
            foreach (var dir in dirs) {
                try {
                    using (var enumerator = Directory.EnumerateFileSystemEntries(dir.FullName).GetEnumerator()) {
                        if (!enumerator.MoveNext()) { Directory.Delete(dir.FullName, false); }
                    }
                } catch { }
            }
        }

        if (result.Truncated && result.Error.Length == 0) {
            result.Error = "Scan stopped early at the safety limit.";
        }
        return result;
    }
}
'@ -ErrorAction Stop | Out-Null
} catch { }
if ('T4WCleanupNative' -as [type]) { $script:T4WCleanupNativeAvailable = $true }

function New-T4WCleanupCategory {
    param(
        [string]$Id,
        [string]$Name,
        [string]$Description,
        [ValidateSet('Files', 'RecycleBin', 'WindowsUpdateCache')][string]$Kind = 'Files',
        [string[]]$Roots = @(),
        [string[]]$LiteralFiles = @(),
        [string[]]$Patterns = @(),
        [switch]$AgeApplies,
        [switch]$Admin,
        [switch]$Advanced,
        [switch]$Danger,
        [switch]$RestartExplorer,
        [switch]$DefaultSelected,
        [string]$Notes = ''
    )
    return [pscustomobject]@{
        Id              = $Id
        Name            = $Name
        Description     = $Description
        Kind            = $Kind
        Roots           = @($Roots)
        LiteralFiles    = @($LiteralFiles)
        Patterns        = @($Patterns)
        AgeApplies      = [bool]$AgeApplies
        Admin           = [bool]$Admin
        Advanced        = [bool]$Advanced
        Danger          = [bool]$Danger
        RestartExplorer = [bool]$RestartExplorer
        DefaultSelected = [bool]$DefaultSelected
        Notes           = $Notes
    }
}

function Get-T4WCleanupCategories {
    $chromiumCaches = @(
        'Cache', 'Code Cache', 'GPUCache', 'DawnCache', 'GrShaderCache',
        'ShaderCache', 'Service Worker\CacheStorage'
    )

    $browserRoots = @()
    foreach ($base in @(
        (Join-Path $env:LOCALAPPDATA 'Microsoft\Edge\User Data'),
        (Join-Path $env:LOCALAPPDATA 'Google\Chrome\User Data'),
        (Join-Path $env:LOCALAPPDATA 'BraveSoftware\Brave-Browser\User Data'),
        (Join-Path $env:LOCALAPPDATA 'Vivaldi\User Data'),
        (Join-Path $env:LOCALAPPDATA 'Chromium\User Data')
    )) {
        foreach ($cacheName in $chromiumCaches) {
            $browserRoots += (Join-Path $base ('*\' + $cacheName))
        }
    }
    foreach ($opera in @(
        (Join-Path $env:LOCALAPPDATA 'Opera Software\Opera Stable\Cache'),
        (Join-Path $env:LOCALAPPDATA 'Opera Software\Opera GX Stable\Cache')
    )) {
        $browserRoots += $opera
    }
    $browserRoots += (Join-Path $env:LOCALAPPDATA 'Mozilla\Firefox\Profiles\*\cache2')

    return @(
        (New-T4WCleanupCategory -Id 'user-temp' -Name 'Temporary files' -DefaultSelected -AgeApplies `
            -Description 'Files left behind in your account temp folder. Files still in use are skipped.' `
            -Roots @('%TEMP%')),

        (New-T4WCleanupCategory -Id 'windows-temp' -Name 'Windows temporary files' -Admin -AgeApplies `
            -Description 'System temp files in the Windows folder. Requires administrator rights.' `
            -Roots @('%SystemRoot%\Temp')),

        (New-T4WCleanupCategory -Id 'browser-cache' -Name 'Browser caches' -DefaultSelected `
            -Description 'Cached web content for Edge, Chrome, Firefox, and other Chromium browsers. Cookies, history, and passwords are not touched. Close browsers for the best result.' `
            -Roots $browserRoots),

        (New-T4WCleanupCategory -Id 'error-reports' -Name 'Crash reports and error reports' -DefaultSelected -AgeApplies `
            -Description 'Windows Error Reporting archives and app crash dumps in your profile.' `
            -Roots @(
                '%LOCALAPPDATA%\CrashDumps',
                '%LOCALAPPDATA%\Microsoft\Windows\WER\ReportArchive',
                '%LOCALAPPDATA%\Microsoft\Windows\WER\ReportQueue',
                '%LOCALAPPDATA%\Microsoft\Windows\WER\Temp'
            )),

        (New-T4WCleanupCategory -Id 'thumbnails' -Name 'Thumbnail and icon caches' -DefaultSelected -RestartExplorer `
            -Description 'Explorer thumbnail and icon cache databases. Windows rebuilds them as needed; locked files may need a shell restart.' `
            -Roots @('%LOCALAPPDATA%\Microsoft\Windows\Explorer') `
            -Patterns @('thumbcache_*.db', 'iconcache_*.db')),

        (New-T4WCleanupCategory -Id 'directx-cache' -Name 'Graphics shader caches' -DefaultSelected `
            -Description 'DirectX and GPU shader caches. Games and apps rebuild them when needed.' `
            -Roots @(
                '%LOCALAPPDATA%\D3DSCache',
                '%LOCALAPPDATA%\NVIDIA\DXCache',
                '%LOCALAPPDATA%\AMD\DxCache'
            )),

        (New-T4WCleanupCategory -Id 'system-dumps' -Name 'System crash dumps' -Admin -Advanced -AgeApplies `
            -Description 'Kernel minidumps and the full memory dump. These can be needed to diagnose crashes.' `
            -Roots @('%SystemRoot%\Minidump') -LiteralFiles @('%SystemRoot%\MEMORY.DMP') `
            -Notes 'Removing crash dumps makes future crash analysis harder.'),

        (New-T4WCleanupCategory -Id 'prefetch' -Name 'Prefetch data' -Admin -Advanced -AgeApplies `
            -Description 'Windows application launch traces. Windows rebuilds them; the first launch after cleaning may be slower.' `
            -Roots @('%SystemRoot%\Prefetch')),

        (New-T4WCleanupCategory -Id 'recycle-bin' -Name 'Recycle Bin' -Kind RecycleBin -Danger `
            -Description 'Permanently empties all Recycle Bin contents for this account. Files in the Recycle Bin cannot be recovered afterwards.'),

        (New-T4WCleanupCategory -Id 'windows-update' -Name 'Windows Update download cache' -Kind WindowsUpdateCache -Admin -Advanced `
            -Description 'Stops Windows Update and BITS, clears downloaded update files, then restarts the services. Pending downloads may be fetched again.' `
            -Roots @('%SystemRoot%\SoftwareDistribution\Download') `
            -Notes 'Windows may need to download updates again. Installed updates are not removed.')
    )
}

function Get-T4WCleanupCategoryMap {
    $map = @{}
    foreach ($category in @(Get-T4WCleanupCategories)) { $map[$category.Id] = $category }
    return $map
}

function Resolve-T4WCleanupTargets {
    param($Category)

    $roots = @()
    $files = @()
    $seenRoots = @{}
    $seenFiles = @{}

    foreach ($spec in @($Category.Roots)) {
        if ([string]::IsNullOrWhiteSpace($spec)) { continue }
        $expanded = [Environment]::ExpandEnvironmentVariables([string]$spec)
        if ([string]::IsNullOrWhiteSpace($expanded)) { continue }
        $items = @()
        try {
            if ($expanded -match '[\*\?]') {
                $items = @(Get-Item -Path $expanded -Force -ErrorAction SilentlyContinue)
            } elseif (Test-Path -LiteralPath $expanded) {
                $items = @(Get-Item -LiteralPath $expanded -Force -ErrorAction SilentlyContinue)
            }
        } catch { }
        foreach ($item in $items) {
            if ($null -eq $item) { continue }
            if ($item.PSIsContainer) {
                try { $full = [System.IO.Path]::GetFullPath($item.FullName).TrimEnd('\') } catch { continue }
                $parsed = [System.IO.Path]::GetPathRoot($full)
                if ($full -eq $parsed.TrimEnd('\')) { continue }
                $key = $full.ToLowerInvariant()
                if (-not $seenRoots.ContainsKey($key)) {
                    $seenRoots[$key] = $true
                    $roots += $full
                }
            } else {
                try { $full = [System.IO.Path]::GetFullPath($item.FullName) } catch { continue }
                $key = $full.ToLowerInvariant()
                if (-not $seenFiles.ContainsKey($key)) {
                    $seenFiles[$key] = $true
                    $files += $full
                }
            }
        }
    }

    foreach ($spec in @($Category.LiteralFiles)) {
        if ([string]::IsNullOrWhiteSpace($spec)) { continue }
        $expanded = [Environment]::ExpandEnvironmentVariables([string]$spec)
        $items = @()
        try {
            if ($expanded -match '[\*\?]') {
                $items = @(Get-Item -Path $expanded -Force -ErrorAction SilentlyContinue)
            } elseif (Test-Path -LiteralPath $expanded) {
                $items = @(Get-Item -LiteralPath $expanded -Force -ErrorAction SilentlyContinue)
            }
        } catch { }
        foreach ($item in $items) {
            if ($null -eq $item -or $item.PSIsContainer) { continue }
            try { $full = [System.IO.Path]::GetFullPath($item.FullName) } catch { continue }
            $key = $full.ToLowerInvariant()
            if (-not $seenFiles.ContainsKey($key)) {
                $seenFiles[$key] = $true
                $files += $full
            }
        }
    }

    return [pscustomobject]@{ Roots = @($roots); Files = @($files) }
}

function Test-T4WCleanupFileMatch {
    param([System.IO.FileInfo]$File, [string[]]$Patterns, [datetime]$CutoffUtc)
    if ($CutoffUtc -gt [datetime]::MinValue -and $File.LastWriteTimeUtc -ge $CutoffUtc) { return $false }
    if (@($Patterns).Count -gt 0) {
        $matched = $false
        foreach ($pattern in @($Patterns)) {
            if ($File.Name -like $pattern) { $matched = $true; break }
        }
        if (-not $matched) { return $false }
    }
    return $true
}

function Invoke-T4WCleanupFileTargets {
    param(
        $Targets,
        [string[]]$Patterns = @(),
        [int]$AgeHours = 0,
        [switch]$Delete
    )

    $cutoff = if ($AgeHours -gt 0) {
        [datetime]::UtcNow.AddHours(-1 * $AgeHours)
    } else {
        [datetime]::MinValue
    }

    if ($script:T4WCleanupNativeAvailable) {
        $nativeFiles = 0L
        $nativeBytes = 0L
        $nativeSkipped = 0L
        $nativeErrors = @()
        $patternArray = @($Patterns | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } | ForEach-Object { [string]$_ })
        $timeout = if ($Delete) { 180000 } else { 60000 }

        foreach ($root in @($Targets.Roots)) {
            if (-not (Test-Path -LiteralPath $root)) { continue }
            try {
                $nativeResult = [T4WCleanupNative]::Process([string]$root, $cutoff, [string[]]$patternArray, [bool]$Delete.IsPresent, 2000000, $timeout)
                $nativeFiles += [long]$nativeResult.Files
                $nativeBytes += [long]$nativeResult.Bytes
                $nativeSkipped += [long]$nativeResult.Skipped
                if (-not [string]::IsNullOrWhiteSpace([string]$nativeResult.Error) -and $nativeErrors.Count -lt 8) {
                    $nativeErrors += ([string]$root + ': ' + [string]$nativeResult.Error)
                }
            } catch {
                if ($nativeErrors.Count -lt 8) { $nativeErrors += ([string]$root + ': ' + $_.Exception.Message) }
            }
        }

        $literalPatterns = @($patternArray)
        foreach ($literal in @($Targets.Files)) {
            try {
                if (-not (Test-Path -LiteralPath $literal)) { continue }
                $literalName = [System.IO.Path]::GetFileName($literal)
                if ($literalPatterns.Count -gt 0) {
                    $nameMatch = $false
                    foreach ($pattern in $literalPatterns) { if ($literalName -like $pattern) { $nameMatch = $true; break } }
                    if (-not $nameMatch) { continue }
                }
                $file = New-Object System.IO.FileInfo($literal)
                if ($cutoff -gt [datetime]::MinValue -and $file.LastWriteTimeUtc -ge $cutoff) { continue }
                $length = [long]$file.Length
                if ($Delete) {
                    [System.IO.File]::Delete($literal)
                }
                $nativeFiles++
                $nativeBytes += $length
            } catch {
                $nativeSkipped++
                if ($nativeErrors.Count -lt 8) { $nativeErrors += ('Skipped ' + $literal + ': ' + $_.Exception.Message) }
            }
        }

        return [pscustomobject]@{
            Files   = $nativeFiles
            Bytes   = $nativeBytes
            Skipped = $nativeSkipped
            Errors  = @($nativeErrors)
        }
    }

    $fileCount = 0
    $bytes = 0L
    $skipped = 0
    $errors = @()
    $directories = @()

    foreach ($root in @($Targets.Roots)) {
        if (-not (Test-Path -LiteralPath $root)) { continue }
        $stack = New-Object System.Collections.Stack
        $stack.Push($root)
        while ($stack.Count -gt 0) {
            $directory = [string]$stack.Pop()
            try {
                $directoryInfo = New-Object System.IO.DirectoryInfo($directory)
                if (($directoryInfo.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { continue }
            } catch {
                $skipped++
                if ($errors.Count -lt 8) { $errors += ('Could not inspect ' + $directory) }
                continue
            }

            try {
                foreach ($filePath in [System.IO.Directory]::EnumerateFiles($directory)) {
                    try {
                        $file = New-Object System.IO.FileInfo($filePath)
                        if (-not (Test-T4WCleanupFileMatch -File $file -Patterns $Patterns -CutoffUtc $cutoff)) { continue }
                        $length = [long]$file.Length
                        if ($Delete) {
                            [System.IO.File]::Delete($filePath)
                            $fileCount++
                            $bytes += $length
                        } else {
                            $fileCount++
                            $bytes += $length
                        }
                    } catch {
                        $skipped++
                        if ($errors.Count -lt 8) { $errors += ('Skipped ' + $filePath + ': ' + $_.Exception.Message) }
                    }
                }
            } catch {
                $skipped++
                if ($errors.Count -lt 8) { $errors += ('Could not list ' + $directory) }
            }

            try {
                foreach ($subdirectory in [System.IO.Directory]::EnumerateDirectories($directory)) {
                    try {
                        $attributes = [System.IO.File]::GetAttributes($subdirectory)
                        if (($attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { continue }
                        $stack.Push($subdirectory)
                        if ($Delete) { $directories += $subdirectory }
                    } catch { }
                }
            } catch { }
        }
    }

    foreach ($literal in @($Targets.Files)) {
        try {
            if (-not (Test-Path -LiteralPath $literal)) { continue }
            $file = New-Object System.IO.FileInfo($literal)
            if (-not (Test-T4WCleanupFileMatch -File $file -Patterns $Patterns -CutoffUtc $cutoff)) { continue }
            $length = [long]$file.Length
            if ($Delete) {
                [System.IO.File]::Delete($literal)
                $fileCount++
                $bytes += $length
            } else {
                $fileCount++
                $bytes += $length
            }
        } catch {
            $skipped++
            if ($errors.Count -lt 8) { $errors += ('Skipped ' + $literal + ': ' + $_.Exception.Message) }
        }
    }

    if ($Delete -and $directories.Count -gt 0) {
        foreach ($directory in @($directories | Sort-Object { $_.Length } -Descending)) {
            try {
                if ([System.IO.Directory]::EnumerateFileSystemEntries($directory).GetEnumerator().MoveNext()) { continue }
                [System.IO.Directory]::Delete($directory, $false)
            } catch { }
        }
    }

    return [pscustomobject]@{
        Files   = $fileCount
        Bytes   = $bytes
        Skipped = $skipped
        Errors  = @($errors)
    }
}

function Measure-T4WRecycleBin {
    $count = 0
    $bytes = 0L
    $errors = @()
    $shell = $null
    try {
        $shell = New-Object -ComObject Shell.Application
        $bin = $shell.Namespace(10)
        if ($null -ne $bin) {
            foreach ($item in @($bin.Items())) {
                $count++
                try {
                    $size = [long]$item.Size
                    if ($size -le 0) {
                        try { $size = [long]$item.ExtendedProperty('Size') } catch { }
                    }
                    if ($size -gt 0) { $bytes += $size }
                } catch { }
            }
        }
    } catch {
        $errors += $_.Exception.Message
    } finally {
        if ($null -ne $shell) {
            try { [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($shell) } catch { }
        }
    }
    return [pscustomobject]@{ Files = $count; Bytes = $bytes; Errors = @($errors) }
}

function Get-T4WCleanupScan {
    param(
        [object[]]$Categories = @(Get-T4WCleanupCategories),
        [int]$AgeHours = 24
    )

    $results = @()
    foreach ($category in @($Categories)) {
        $errorText = ''
        $fileCount = 0
        $bytes = 0L
        $skipped = 0
        try {
            switch ([string]$category.Kind) {
                'RecycleBin' {
                    $bin = Measure-T4WRecycleBin
                    $fileCount = [int]$bin.Files
                    $bytes = [long]$bin.Bytes
                    if (@($bin.Errors).Count -gt 0) { $errorText = [string]$bin.Errors[0] }
                }
                'WindowsUpdateCache' {
                    $targets = Resolve-T4WCleanupTargets -Category $category
                    $measure = Invoke-T4WCleanupFileTargets -Targets $targets -AgeHours 0
                    $fileCount = [int]$measure.Files
                    $bytes = [long]$measure.Bytes
                    $skipped = [int]$measure.Skipped
                    if (@($measure.Errors).Count -gt 0) { $errorText = [string]$measure.Errors[0] }
                }
                default {
                    $targets = Resolve-T4WCleanupTargets -Category $category
                    $ageForCategory = if ([bool]$category.AgeApplies) { $AgeHours } else { 0 }
                    $measure = Invoke-T4WCleanupFileTargets -Targets $targets -Patterns @($category.Patterns) -AgeHours $ageForCategory
                    $fileCount = [int]$measure.Files
                    $bytes = [long]$measure.Bytes
                    $skipped = [int]$measure.Skipped
                    if (@($measure.Errors).Count -gt 0) { $errorText = [string]$measure.Errors[0] }
                }
            }
        } catch {
            $errorText = $_.Exception.Message
        }

        $results += [pscustomobject]@{
            Id          = [string]$category.Id
            Name        = [string]$category.Name
            Description = [string]$category.Description
            Kind        = [string]$category.Kind
            FileCount   = $fileCount
            Bytes       = $bytes
            Skipped     = $skipped
            Error       = $errorText
            Admin       = [bool]$category.Admin
            Advanced    = [bool]$category.Advanced
            Danger      = [bool]$category.Danger
            RestartExplorer = [bool]$category.RestartExplorer
            DefaultSelected = [bool]$category.DefaultSelected
            Notes       = [string]$category.Notes
            AgeApplies  = [bool]$category.AgeApplies
            Category    = $category
        }
    }
    return @($results)
}

function Invoke-T4WCleanup {
    param(
        [object[]]$Categories,
        [int]$AgeHours = 24,
        [switch]$RestartExplorer
    )

    if (@($Categories).Count -eq 0) {
        throw 'No cleanup categories were selected.'
    }

    $results = @()
    $totalFiles = 0
    $totalBytes = 0L
    $totalSkipped = 0
    $allErrors = @()
    $shellRestarted = $false

    $thumbnailCategory = @($Categories | Where-Object { [string]$_.Id -eq 'thumbnails' }) | Select-Object -First 1
    $normalCategories = @($Categories | Where-Object { [string]$_.Id -ne 'thumbnails' })

    $processCategory = {
        param($category, [switch]$ForceRestartCheck)
        if ([bool]$category.Admin -and -not $script:T4WIsAdmin) {
            return [pscustomobject]@{ Id = $category.Id; Files = 0; Bytes = 0L; Skipped = 0; Error = 'Administrator rights required.' }
        }
        switch ([string]$category.Kind) {
            'RecycleBin' {
                $before = Measure-T4WRecycleBin
                try {
                    Clear-RecycleBin -Force -ErrorAction Stop
                    return [pscustomobject]@{ Id = $category.Id; Files = [int]$before.Files; Bytes = [long]$before.Bytes; Skipped = 0; Error = '' }
                } catch {
                    return [pscustomobject]@{ Id = $category.Id; Files = 0; Bytes = 0L; Skipped = 0; Error = $_.Exception.Message }
                }
            }
            'WindowsUpdateCache' {
                if (-not $script:T4WIsAdmin) {
                    return [pscustomobject]@{ Id = $category.Id; Files = 0; Bytes = 0L; Skipped = 0; Error = 'Administrator rights required.' }
                }
                $services = @()
                foreach ($name in @('wuauserv', 'bits')) {
                    try {
                        $service = Get-Service -Name $name -ErrorAction Stop
                        $services += [pscustomobject]@{ Name = $name; WasRunning = ($service.Status -eq 'Running') }
                        if ($service.Status -eq 'Running') {
                            Stop-Service -Name $name -Force -ErrorAction Stop
                        }
                    } catch {
                        Write-T4WLog ('WARN cleanup could not stop service ' + $name + ': ' + $_.Exception.Message)
                    }
                }
                try {
                    $targets = Resolve-T4WCleanupTargets -Category $category
                    $deleted = Invoke-T4WCleanupFileTargets -Targets $targets -AgeHours 0 -Delete
                    $errorText = if (@($deleted.Errors).Count -gt 0) { [string]$deleted.Errors[0] } else { '' }
                    return [pscustomobject]@{ Id = $category.Id; Files = [int]$deleted.Files; Bytes = [long]$deleted.Bytes; Skipped = [int]$deleted.Skipped; Error = $errorText }
                } catch {
                    return [pscustomobject]@{ Id = $category.Id; Files = 0; Bytes = 0L; Skipped = 0; Error = $_.Exception.Message }
                } finally {
                    foreach ($service in @($services)) {
                        if ([bool]$service.WasRunning) {
                            try { Start-Service -Name ([string]$service.Name) -ErrorAction Stop } catch { }
                        }
                    }
                }
            }
            default {
                $targets = Resolve-T4WCleanupTargets -Category $category
                $ageForCategory = if ([bool]$category.AgeApplies) { $AgeHours } else { 0 }
                $deleted = Invoke-T4WCleanupFileTargets -Targets $targets -Patterns @($category.Patterns) -AgeHours $ageForCategory -Delete
                $errorText = if (@($deleted.Errors).Count -gt 0) { [string]$deleted.Errors[0] } else { '' }
                return [pscustomobject]@{ Id = $category.Id; Files = [int]$deleted.Files; Bytes = [long]$deleted.Bytes; Skipped = [int]$deleted.Skipped; Error = $errorText }
            }
        }
    }

    foreach ($category in $normalCategories) {
        $result = & $processCategory $category
        $results += $result
        $totalFiles += [int]$result.Files
        $totalBytes += [long]$result.Bytes
        $totalSkipped += [int]$result.Skipped
        if (-not [string]::IsNullOrWhiteSpace([string]$result.Error)) { $allErrors += ([string]$category.Name + ': ' + [string]$result.Error) }
    }

    if ($null -ne $thumbnailCategory) {
        $result = & $processCategory $thumbnailCategory
        $results += $result
        $totalFiles += [int]$result.Files
        $totalBytes += [long]$result.Bytes
        $thumbnailSkipped = [int]$result.Skipped
        if (-not [string]::IsNullOrWhiteSpace([string]$result.Error)) { $allErrors += ([string]$thumbnailCategory.Name + ': ' + [string]$result.Error) }

        if ($RestartExplorer -and $thumbnailSkipped -gt 0) {
            $restart = Restart-T4WExplorer
            if ([bool]$restart.Success) {
                $shellRestarted = $true
                $retry = & $processCategory $thumbnailCategory
                $totalFiles += [int]$retry.Files
                $totalBytes += [long]$retry.Bytes
                $thumbnailSkipped = [int]$retry.Skipped
                if (-not [string]::IsNullOrWhiteSpace([string]$retry.Error)) { $allErrors += ([string]$thumbnailCategory.Name + ' after restart: ' + [string]$retry.Error) }
            } else {
                $allErrors += ('Explorer restart failed: ' + [string]$restart.Message)
            }
        }
        $totalSkipped += $thumbnailSkipped
    }

    if ($totalBytes -gt 0) {
        Set-T4WPref -Name 'LastCleanupAt' -Value ((Get-Date).ToString('o'))
        Set-T4WPref -Name 'LastCleanupBytes' -Value ([long]$totalBytes)
        [void](Save-T4WState)
    }

    Write-T4WLog ('Cleanup deleted ' + $totalFiles + ' file(s), ' + $totalBytes + ' bytes; skipped ' + $totalSkipped + '; explorerRestarted=' + $shellRestarted + '.')
    return [pscustomobject]@{
        Results          = @($results)
        Files            = $totalFiles
        Bytes            = $totalBytes
        Skipped          = $totalSkipped
        Errors           = @($allErrors)
        ExplorerRestarted = $shellRestarted
    }
}
