#Requires -Version 5.1
<#
.SYNOPSIS
    Verifies the SHA-256 hashes in this portable Tweak4Windows package.
.DESCRIPTION
    Reads SHA256SUMS.txt beside this script, hashes every listed file, and
    reports any missing or changed file. Exit code 0 means every listed file
    matched. This script does not contact the network.
#>
[CmdletBinding()]
param()

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$sumsPath = Join-Path $root 'SHA256SUMS.txt'
if (-not (Test-Path -LiteralPath $sumsPath)) {
    Write-Host 'SHA256SUMS.txt was not found next to this script.' -ForegroundColor Red
    exit 1
}

$lines = @(Get-Content -LiteralPath $sumsPath)
$checked = 0
$failed = 0
foreach ($line in $lines) {
    if ([string]::IsNullOrWhiteSpace($line)) { continue }
    $match = [regex]::Match($line.Trim(), '^([0-9a-fA-F]{64})\s{2}(.+)$')
    if (-not $match.Success) {
        Write-Host ('Unrecognized checksum line: ' + $line) -ForegroundColor Red
        $failed++
        continue
    }
    $expected = $match.Groups[1].Value.ToLowerInvariant()
    $relative = $match.Groups[2].Value.Replace('/', [System.IO.Path]::DirectorySeparatorChar)
    $path = Join-Path $root $relative
    if (-not (Test-Path -LiteralPath $path)) {
        Write-Host ('MISSING  ' + $relative) -ForegroundColor Red
        $failed++
        continue
    }
    try {
        $actual = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($actual -eq $expected) {
            Write-Host ('OK       ' + $relative) -ForegroundColor Green
            $checked++
        } else {
            Write-Host ('MISMATCH ' + $relative) -ForegroundColor Red
            $failed++
        }
    } catch {
        Write-Host ('ERROR    ' + $relative + ': ' + $_.Exception.Message) -ForegroundColor Red
        $failed++
    }
}

Write-Host ''
if ($failed -eq 0) {
    Write-Host ('All ' + $checked + ' listed file(s) verified.') -ForegroundColor Green
    exit 0
}
Write-Host ([string]$failed + ' file(s) failed verification; do not run this copy.') -ForegroundColor Red
exit 1
