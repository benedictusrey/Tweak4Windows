#Requires -Version 5.1
<#
.SYNOPSIS
    Builds the Tweak4Windows portable launcher and ZIP package.

.DESCRIPTION
    Compiles a small, transparent .NET Framework WinExe with the C# compiler
    included with Windows. The launcher starts the readable PowerShell app in
    the same folder; it does not pack, encrypt, or self-extract the scripts.

    The build is unsigned by default. Pass -CertificateThumbprint to sign the
    EXE with an Authenticode certificate already installed on this PC.

.PARAMETER SkipZip
    Build the EXE but do not create the portable ZIP.

.PARAMETER OutputDirectory
    Destination for the versioned portable folder and ZIP.

.PARAMETER CertificateThumbprint
    Optional thumbprint of a code-signing certificate in the current user or
    local machine certificate store. Signing is the durable way to establish
    publisher reputation across PCs.

.PARAMETER TimestampServer
    RFC 3161 timestamp server used with -CertificateThumbprint.

.EXAMPLE
    .\Build-Portable.ps1
#>
[CmdletBinding()]
param(
    [switch]$SkipZip,
    [string]$OutputDirectory = '',
    [string]$CertificateThumbprint = '',
    [string]$TimestampServer = 'http://timestamp.digicert.com'
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$root = $PSScriptRoot
$enginePath = Join-Path $root 'lib\Engine.ps1'
$launcherSource = Join-Path $root 'launcher\Tweak4WindowsLauncher.cs'
$manifestPath = Join-Path $root 'launcher\app.manifest'
$iconPath = Join-Path $root 'assets\Tweak4Windows.ico'
$exePath = Join-Path $root 'Tweak4Windows.exe'

$version = '1.0.0'
try {
    $engineText = Get-Content -LiteralPath $enginePath -Raw
    $versionMatch = [regex]::Match($engineText, "\`$script:T4WVersion\s*=\s*'([^']+)'")
    if ($versionMatch.Success) { $version = $versionMatch.Groups[1].Value }
} catch {
    throw ('Could not read the application version: ' + $_.Exception.Message)
}
if ($version -notmatch '^\d+\.\d+\.\d+$') {
    throw ('The application version "' + $version + '" is not a three-part version.')
}

$cscCandidates = @(
    (Join-Path $env:SystemRoot 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'),
    (Join-Path $env:SystemRoot 'Microsoft.NET\Framework\v4.0.30319\csc.exe')
)
$csc = $cscCandidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
if ([string]::IsNullOrWhiteSpace([string]$csc)) {
    throw 'The built-in .NET Framework C# compiler (csc.exe) was not found.'
}
foreach ($required in @($launcherSource, $manifestPath, $iconPath, (Join-Path $root 'LICENSE'), (Join-Path $root 'Tweak4Windows.ps1'), (Join-Path $root 'Tweak4Windows.xaml'))) {
    if (-not (Test-Path -LiteralPath $required)) { throw ('Required build input is missing: ' + $required) }
}

$tempRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('Tweak4WindowsBuild_' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tempRoot -Force | Out-Null
$versionSource = Join-Path $tempRoot 'LauncherVersionInfo.cs'
$assemblyVersion = $version + '.0'
$versionText = @'
using System.Reflection;

[assembly: AssemblyTitle("Tweak4Windows portable launcher")]
[assembly: AssemblyDescription("Portable launcher for the local Tweak4Windows utility")]
[assembly: AssemblyProduct("Tweak4Windows")]
[assembly: AssemblyCompany("Benedictus RH")]
[assembly: AssemblyCopyright("Copyright (c) 2026 Benedictus RH")]
[assembly: AssemblyVersion("__VERSION__")]
[assembly: AssemblyFileVersion("__VERSION__")]
[assembly: AssemblyInformationalVersion("__INFORMATIONAL__")]
'@
$versionText = $versionText.Replace('__VERSION__', $assemblyVersion).Replace('__INFORMATIONAL__', $version)
[System.IO.File]::WriteAllText($versionSource, $versionText, (New-Object System.Text.UTF8Encoding($false)))

Write-Host ('Building Tweak4Windows ' + $version + ' launcher...')
Write-Host ('  Compiler: ' + $csc)
$compileArguments = @(
    '/nologo',
    '/target:winexe',
    '/platform:anycpu',
    '/optimize+',
    '/debug-',
    ('/out:"' + $exePath + '"'),
    ('/win32icon:"' + $iconPath + '"'),
    ('/win32manifest:"' + $manifestPath + '"'),
    ('"' + $launcherSource + '"'),
    ('"' + $versionSource + '"')
)
$compileOutput = & $csc $compileArguments 2>&1
if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $exePath)) {
    throw ('Launcher compilation failed.' + [Environment]::NewLine + (($compileOutput | Out-String).Trim()))
}
Write-Host ('  EXE: ' + $exePath)

if (-not [string]::IsNullOrWhiteSpace($CertificateThumbprint)) {
    Write-Host 'Signing the launcher...'
    $normalizedThumbprint = ($CertificateThumbprint -replace '\s', '').ToUpperInvariant()
    $certificate = $null
    foreach ($storePath in @('Cert:\CurrentUser\My', 'Cert:\LocalMachine\My')) {
        try {
            $candidate = Get-ChildItem -Path $storePath -ErrorAction SilentlyContinue |
                Where-Object { $_.Thumbprint -eq $normalizedThumbprint } | Select-Object -First 1
            if ($null -ne $candidate) { $certificate = $candidate; break }
        } catch { }
    }
    if ($null -eq $certificate) { throw ('Code-signing certificate not found: ' + $CertificateThumbprint) }
    $signature = Set-AuthenticodeSignature -FilePath $exePath -Certificate $certificate -TimestampServer $TimestampServer
    if ($signature.Status -ne 'Valid') {
        throw ('Authenticode signing did not complete: ' + $signature.Status + ' - ' + $signature.StatusMessage)
    }
    Write-Host ('  Signed with ' + $certificate.Subject)
} else {
    Write-Host '  Not signed. See README.md for the unsigned-build tradeoff and signing options.'
}

$sourceFiles = @(
    'Tweak4Windows.ps1',
    'Tweak4Windows.xaml',
    'TweakCatalog.ps1',
    'LICENSE',
    'README.md',
    'PORTABLE.md',
    'USER_GUIDE.md',
    'CONTRIBUTING.md',
    'SECURITY.md',
    'PRIVACY.md',
    'CHANGELOG.md',
    'Build-Portable.ps1',
    'Verify-Package.ps1',
    'Start Tweak4Windows.cmd',
    'Win11ContextMenu.ps1',
    'Win11ContextMenu.cmd'
)
foreach ($library in @(Get-ChildItem -LiteralPath (Join-Path $root 'lib') -Filter '*.ps1' -File | Sort-Object Name)) {
    $sourceFiles += ('lib\' + $library.Name)
}
$sourceFiles += 'launcher\Tweak4WindowsLauncher.cs'
$sourceFiles += 'launcher\app.manifest'

if (-not $SkipZip) {
    if ([string]::IsNullOrWhiteSpace($OutputDirectory)) { $OutputDirectory = Join-Path $root 'dist' }
    if (-not (Test-Path -LiteralPath $OutputDirectory)) { New-Item -ItemType Directory -Path $OutputDirectory -Force | Out-Null }
    $packageName = 'Tweak4Windows-' + $version + '-portable'
    $packageDir = Join-Path $OutputDirectory $packageName
    $zipPath = Join-Path $OutputDirectory ($packageName + '.zip')
    if (Test-Path -LiteralPath $packageDir) { Remove-Item -LiteralPath $packageDir -Recurse -Force }
    if (Test-Path -LiteralPath $zipPath) { Remove-Item -LiteralPath $zipPath -Force }
    New-Item -ItemType Directory -Path $packageDir -Force | Out-Null

    Copy-Item -LiteralPath $exePath -Destination (Join-Path $packageDir 'Tweak4Windows.exe')
    foreach ($relative in $sourceFiles) {
        $sourcePath = Join-Path $root $relative
        if (-not (Test-Path -LiteralPath $sourcePath)) { throw ('Package input is missing: ' + $relative) }
        $destination = Join-Path $packageDir $relative
        $destinationDirectory = Split-Path -Parent $destination
        if (-not (Test-Path -LiteralPath $destinationDirectory)) { New-Item -ItemType Directory -Path $destinationDirectory -Force | Out-Null }
        Copy-Item -LiteralPath $sourcePath -Destination $destination -Force
    }
    $iconDestination = Join-Path $packageDir 'assets'
    if (-not (Test-Path -LiteralPath $iconDestination)) { New-Item -ItemType Directory -Path $iconDestination -Force | Out-Null }
    Copy-Item -LiteralPath $iconPath -Destination (Join-Path $iconDestination 'Tweak4Windows.ico') -Force
    foreach ($image in @(Get-ChildItem -LiteralPath (Join-Path $root 'assets') -Filter '*.png' -File | Sort-Object Name)) {
        Copy-Item -LiteralPath $image.FullName -Destination (Join-Path $iconDestination $image.Name) -Force
    }
    Copy-Item -LiteralPath (Join-Path $root 'assets\banner') -Destination (Join-Path $iconDestination 'banner') -Recurse -Force

    $buildInfo = @(
        ('Tweak4Windows ' + $version + ' portable build'),
        ('Built: ' + (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')),
        ('Compiler: ' + $csc),
        ('Launcher signed: ' + $(if ([string]::IsNullOrWhiteSpace($CertificateThumbprint)) { 'no' } else { 'yes' })),
        '',
        'This package is a folder, not an installer. Double-click Tweak4Windows.exe.',
        'The EXE is a small launcher for the readable PowerShell files beside it.',
        'License: MIT. See LICENSE for the full terms.',
        'No packer, obfuscation, background service, persistence, or network access is used.',
        '',
        'Verify SHA256SUMS.txt before running a downloaded copy.',
        'Windows SmartScreen may still warn because the EXE is unsigned. Do not disable security software.',
        'False positives can be reported to Microsoft at https://www.microsoft.com/en-us/wdsi/filesubmission',
        'and to your antivirus vendor. Authenticode signing is the durable publisher-reputation path.'
    ) -join [Environment]::NewLine
    [System.IO.File]::WriteAllText((Join-Path $packageDir 'BUILD-INFO.txt'), $buildInfo, (New-Object System.Text.UTF8Encoding($false)))

    $hashLines = @()
    foreach ($file in @(Get-ChildItem -LiteralPath $packageDir -Recurse -File | Sort-Object FullName)) {
        if ($file.Name -eq 'SHA256SUMS.txt') { continue }
        $hash = Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256
        $relative = $file.FullName.Substring($packageDir.Length + 1)
        $hashLines += ($hash.Hash.ToLowerInvariant() + '  ' + $relative.Replace('\', '/'))
    }
    [System.IO.File]::WriteAllText((Join-Path $packageDir 'SHA256SUMS.txt'), (($hashLines -join [Environment]::NewLine) + [Environment]::NewLine), (New-Object System.Text.UTF8Encoding($false)))

    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [System.IO.Compression.ZipFile]::CreateFromDirectory($packageDir, $zipPath, [System.IO.Compression.CompressionLevel]::Optimal, $false)
    $zipHash = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash
    Write-Host ('  Package: ' + $packageDir)
    Write-Host ('  ZIP:     ' + $zipPath)
    Write-Host ('  SHA256:  ' + $zipHash)
}

Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
Write-Host 'Portable build complete.'
