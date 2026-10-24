# Changelog

## 1.0.0

Initial public release of Tweak4Windows for Windows 10 and 11.

- Dashboard with live CPU and memory activity, security status, maintenance findings, and a weighted system index with measurement coverage.
- Read-only hardware and Windows inventory, with device identifiers hidden by default.
- Preview-first cleanup of supported temporary files and caches.
- Registered program uninstallers, supported Windows app removal, and leftover review with quarantine.
- Startup management for Run/RunOnce entries and Startup folder shortcuts, with backups.
- 41 Windows settings with tracked-state rollback.
- Tools for quarantine recovery, reverting tracked tweaks, restarting Explorer, creating a restore point, and copying diagnostics.
- Dark and light themes, search, keyboard navigation, app branding, a tray menu, and an About page.
- A portable C# launcher, readable PowerShell/WPF sources, package checksums, and an MIT license.

Cleanup deletion and uninstall actions can be permanent. The system index is a diagnostic heuristic, and individual features depend on the Windows build and available privileges. See [README.md](README.md) for a starting point and [USER_GUIDE.md](USER_GUIDE.md) for details.
