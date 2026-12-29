# Tweak4Windows

![Tweak4Windows: a portable Windows toolkit with Dashboard, Specs, Cleanup, Uninstall, Startup, Tweaks, and Tools](assets/banner/Tweak4Windows_Hero.png)

[![Latest release](https://img.shields.io/github/v/release/benedictusrey/Tweak4Windows?style=flat-square&label=Release&color=0078d4)](https://github.com/benedictusrey/Tweak4Windows/releases/latest) [![Windows 10 and 11](https://img.shields.io/badge/Platform-Windows%2010%20%7C%2011-2b3140?style=flat-square)](#get-started) [![License](https://img.shields.io/github/license/benedictusrey/Tweak4Windows?style=flat-square&label=License&color=2b3140)](LICENSE) [![Sponsor on Buy Me a Coffee](https://img.shields.io/badge/Sponsor-Buy%20Me%20a%20Coffee-2b3140?style=flat-square&logo=githubsponsors&logoColor=ea4aaa)](https://buymeacoffee.com/benedictusrey)

**Understand your PC, adjust Windows, and review maintenance tasks in one portable app.**

Tweak4Windows brings 41 reversible settings, system monitoring, hardware information, and everyday maintenance tools to Windows 10 and 11. It runs locally using Windows PowerShell and WPF, with readable source code and no installer, telemetry, or background service.

[Download the latest release](https://github.com/benedictusrey/Tweak4Windows/releases/latest) · [User guide](USER_GUIDE.md) · [Contribute](CONTRIBUTING.md) · [Security and antivirus](SECURITY.md)

## Get started

1. Download **Tweak4Windows-1.0.0-portable.zip** from [Releases](https://github.com/benedictusrey/Tweak4Windows/releases).
2. Extract the entire ZIP to a folder. Keep the launcher, scripts, libraries, and assets together.
3. Open **Tweak4Windows.exe**. Start as a standard user; the app requests elevation when you choose an action that needs it.
4. Explore Dashboard and Specs, then review individual settings or scan cleanup categories before making changes.

Requires Windows 10 version 2004 (build 19041) or newer, or Windows 11, with Windows PowerShell 5.1 and .NET Framework 4.8. Availability of individual settings depends on the Windows build and edition. Windows compatibility does not extend Microsoft's support lifecycle.

The EXE is a small launcher for the scripts beside it. The release is a portable folder, so copying only the EXE will not work. You can also use **Start Tweak4Windows.cmd**.

## What you can do

![Tweak4Windows feature overview showing all eight pages](assets/banner/Tweak4Windows_Highlights.png)

| Page | What it helps you do |
|---|---|
| **Dashboard** | Review CPU and memory activity, security status, maintenance findings, and a locally calculated system index. |
| **Specs** | Inspect Windows, processor, memory, graphics, storage, network, firmware, and security information. Device identifiers are hidden by default. |
| **Cleanup** | Scan supported temporary files and caches, review sizes and categories, then confirm what to remove. |
| **Uninstall** | Launch registered program uninstallers, manage supported Windows apps, and review leftover folders for quarantine. |
| **Startup** | Disable or restore supported Run/RunOnce entries and Startup folder shortcuts, with backups. |
| **Tweaks** | Adjust 41 settings across the taskbar, Start and search, File Explorer, appearance, privacy, performance, system behavior, and context menu. |
| **Tools** | Restore quarantined items, revert tracked changes, restart Explorer, create a restore point, and copy diagnostics. |
| **About** | Find the app version, developer information, safety model, and MIT license. |

Dark and light themes, search, keyboard navigation, and a tray menu are included. The [user guide](USER_GUIDE.md) covers each page and the complete tweak catalog.

## Changes stay under your control

Tweak4Windows is designed to make changes visible and deliberate. It saves the previous state before applying tracked tweaks, previews cleanup results, and asks for confirmation before destructive actions.

| Action | Recovery |
|---|---|
| Tracked tweaks and disabled startup entries | Restore the recorded original state using the relevant control; **Revert all** handles tracked tweaks. |
| Items moved to quarantine | Restore through **Tools > Quarantine**, while the quarantine data remains available. |
| Cache deletion, emptying the Recycle Bin, app removal, vendor uninstallers, or deleting quarantine | These actions can be permanent. Tweak rollback does not undo them. |

The banners illustrate the app's safeguards; they do not mean every operation is reversible. Review each confirmation and keep a backup before significant system changes. Restore points depend on Windows System Protection and are not a substitute for a file backup.

The **0–1000 system index** summarizes available performance, stability, security, and maintenance checks. It is a diagnostic heuristic, not a hardware benchmark or a guarantee of system health. Missing checks reduce the reported coverage.

## Privacy and local data

The app's own inventory, tweak, and maintenance functions run locally and do not send telemetry. Opening the developer link launches your browser; third-party uninstallers follow their own behavior and privacy policies.

Settings, backups, logs, and quarantine are stored in `%LOCALAPPDATA%\Tweak4Windows`. Keep that folder if you need to restore tracked changes or quarantined files. Review copied reports before sharing them. Read [PRIVACY.md](PRIVACY.md) for details.

## Antivirus and download verification

New or unsigned Windows applications can receive antivirus or SmartScreen warnings. Tweak4Windows launches PowerShell and can modify Windows settings, which may attract heuristic detections. A warning may be a false positive, but it should be investigated.

**Open source makes inspection possible; it does not guarantee that a program or download is completely safe.** Keep security protection enabled, use this repository's release assets, and compare the ZIP's SHA-256 hash with the published checksum file:

```powershell
Get-FileHash -LiteralPath .\Tweak4Windows-1.0.0-portable.zip -Algorithm SHA256
```

After extracting, verify the package contents from its folder:

```powershell
powershell.exe -NoProfile -File .\Verify-Package.ps1
```

Checksums help detect changed files; they do not establish that code is harmless. If execution policy or organization policy blocks scripts, follow your administrator's guidance. See [SECURITY.md](SECURITY.md) for reporting a detection and [PORTABLE.md](PORTABLE.md) for packaging and signing details.

## Build from source

Clone this repository on Windows and run the included build script from its root:

```powershell
git clone https://github.com/benedictusrey/Tweak4Windows.git
Set-Location Tweak4Windows
.\Build-Portable.ps1
```

The script uses the .NET Framework C# compiler included with Windows. It creates the launcher and a portable ZIP under `dist`, including a file checksum manifest. No third-party packer is needed. See [PORTABLE.md](PORTABLE.md) for the folder layout, diagnostics, and optional Authenticode signing.

## Contribute

Bug reports, clearer documentation, accessibility improvements, and carefully scoped code changes are welcome. You can contribute without writing code: explain a Windows compatibility issue, improve an instruction, or suggest a safer workflow.

Read [CONTRIBUTING.md](CONTRIBUTING.md) before opening an issue or pull request. Please keep discussions respectful and include enough detail to reproduce problems. Security-sensitive reports follow [SECURITY.md](SECURITY.md).

## License

Developed by [Benedictus RH (@benedictusrey)](https://github.com/benedictusrey). Released under the [MIT License](LICENSE), which permits use, modification, and redistribution while retaining the copyright and license notice. The software is provided as-is, without warranty.

Tweak4Windows is an independent community project and is not affiliated with Microsoft.
