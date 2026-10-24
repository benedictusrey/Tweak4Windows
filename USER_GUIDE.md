# Tweak4Windows user guide

For downloads and a quick introduction, start with [README.md](README.md). This guide explains the controls, recovery behavior, and limits of version 1.0.0.

## What it does

- **Dashboard** presents a transparent 0-1000 system index, live CPU and memory traces, security posture, attention items, top memory, and maintenance entry points.
- **Specs** is a read-only inventory of Windows, firmware, processor, memory modules, graphics, displays, storage, network adapters, audio, power, and security features.
- **Cleanup** scans allowlisted temporary files and caches, shows file counts and sizes, and deletes only after a danger confirmation with an acknowledgment checkbox.
- **Uninstall** lists installed programs, runs their official uninstallers, manages Windows app packages, and scans completed uninstalls for leftover folders and Start menu shortcuts.
- **Startup** lists Run/RunOnce entries and Startup folder shortcuts, with exact backups for every disabled entry.
- **Tweaks** provides 41 settings across the taskbar, Start menu, File Explorer, appearance, privacy, performance, system behavior, and the right-click menu.
- **Tools** manages the quarantine, reverts tracked changes, restarts Explorer, creates a restore point, opens the local data folder, and copies a diagnostic report.
- **About** explains the feature set and safety model, links to the developer profile, displays the full MIT license, and shows the running version.

## Safety first

Tweak4Windows separates three kinds of actions:

| Kind | Examples | How it is protected |
|---|---|---|
| Reversible | Tweaks, startup entries | The exact original registry value, key tree, service configuration, or shortcut is saved before the change and restored on toggle-back or **Revert all** |
| Recoverable | Leftover folders and shortcuts, Windows app data | Moved into `%LOCALAPPDATA%\Tweak4Windows\Quarantine` with a manifest; can be restored or deleted later |
| Irreversible | Cleaning caches, emptying the Recycle Bin, removing Windows apps, running a vendor uninstaller, deleting a quarantine batch | A plain-language warning shows what will happen; destructive cleanup, app removal, and quarantine deletion additionally require ticking an acknowledgment checkbox before the action button becomes available |

![Danger confirmation with acknowledgment](assets/preview-danger.png)

Nothing is cleaned automatically. The Dashboard and Specs pages are read-only. Opening Cleanup only shows categories; you must run a scan, review the results, select categories, and confirm. The app never deletes user documents, Downloads, cookies, browsing history, saved passwords, or registry keys as part of cleanup.

## Requirements and start

- Windows 10 version 2004 (build 19041) or newer, or Windows 11.
- Windows PowerShell 5.1 and .NET Framework 4.8, both included with supported Windows versions.
- Administrator rights only for items marked **Admin**, for removing provisioned Windows app copies, for TPM details, and for Tools such as creating a restore point.
- The app is portable. Its files stay in the app folder; state, backups, logs, and quarantine live in `%LOCALAPPDATA%\Tweak4Windows`.

Start it in either way:

- Double-click **Tweak4Windows.exe**. This is the recommended portable launch: the WinExe keeps the shell window hidden and opens the WPF app.
- Double-click **Start Tweak4Windows.cmd** if you prefer a script entry point. It starts the same EXE when it is present, so normal use stays silent. Running it with arguments is for diagnostics and deliberately opens a console.

Keep the EXE with the rest of the folder. The portable release is distributed as one ZIP containing the EXE and its application files; it is not a single self-extracting executable. See [PORTABLE.md](PORTABLE.md) for why, and for antivirus guidance.

The header shows the detected Windows edition and build and whether the app is running as a standard user or administrator. Click **Standard user** (or an Admin-badged action) to restart elevated. The same icon is used by the title bar, taskbar, notification area, header, About page, and EXE; the app sets an explicit AppUserModelID so Windows treats it as Tweak4Windows rather than the PowerShell host.

> If you elevate with a different administrator account, per-user settings, state, and quarantine belong to that account. Elevating with the same Windows account keeps everything in one place.

## The interface

The sidebar has three sections:

- **System**: Dashboard, Specs, Cleanup, Uninstall, Startup.
- **Tweaks**: All tweaks plus taskbar, Start and search, File Explorer, appearance, privacy, performance, system, and context-menu categories.
- **Utilities**: Tools and About.

The header search finds tweaks by name, description, category, and tags. Ctrl+F focuses the search field; Esc clears it. F5 refreshes Windows state; on the Dashboard it takes new readings, and on Specs it refreshes the inventory. Every list page has its own search field. Keyboard navigation works for navigation, switches, checkboxes, and dialogs.

A notification-area icon is available while the app is running. Its menu can reopen the window, open the About page, or exit. Closing the main window exits the app and removes the tray icon; minimizing leaves it in place.

Motion is deliberately restrained: a page change fades and shifts its content by a few pixels, the first measured Dashboard score counts up from zero, and dialogs fade into place. These cues are skipped when Windows is configured to reduce animation, and they are disabled for screenshots and interface tests.

## Dashboard and the system index

The Dashboard is built around a **0-1000 weighted health index**. It is a diagnostic heuristic, not a hardware benchmark and not Microsoft's retired Windows Experience Index. It does not run a CPU, GPU, or disk benchmark, and it never uploads a score.

The index has four groups and eleven checks:

| Group | Weight | Check | Weight | Source |
|---|---:|---|---:|---|
| Performance | 250 | Processor load | 100 | Win32_Processor |
| | | Memory headroom | 80 | GlobalMemoryStatusEx |
| | | System drive free space | 70 | DriveInfo |
| Stability | 300 | Critical events, last 7 days | 150 | System and Application event logs |
| | | Unexpected shutdowns, last 30 days | 150 | Kernel-Power event 41 |
| Security | 250 | Antivirus protection | 90 | Windows Security Center |
| | | Firewall profiles | 80 | Windows Firewall policy |
| | | User Account Control | 40 | EnableLUA policy |
| | | Secure Boot | 40 | Secure Boot policy store |
| Maintenance | 200 | Pending restart | 100 | CBS and Windows Update flags |
| | | Storage health | 100 | Windows Storage provider |

Each check receives a 0-1 score. The overall score is the weighted mean over the checks that could be measured, scaled to 1000. If a check is unavailable, it is excluded and **coverage** is shown; the reading is marked partial when coverage is below 100 percent. A partial score is a narrower reading, not a fabricated one.

The main thresholds are:

- **Performance:** processor load is full score at 20 percent or less and loses most points above 85 percent; memory is full score with 30 percent or more available; the system drive is full score with 25 percent or more free, with absolute low-space caps below 5 and 10 GB.
- **Stability:** no critical events or no unexpected shutdowns scores full; several critical events or three or more unexpected shutdowns score close to zero.
- **Security:** active antivirus, firewall on for every profile, UAC on, and Secure Boot on score full. A registered antivirus that is off receives partial credit; missing and disabled states lose points.
- **Maintenance:** no pending restart scores full; a pending restart receives partial credit. Healthy storage scores full; warning and unhealthy states lower the reading.

Grades are **Excellent** (900+), **Good** (800+), **Fair** (700+), **Needs attention** (600+), and **At risk** below 600. They are bands on the same index, not separate tests.

The Dashboard also contains:

- **Live performance:** a 60-second dual trace. CPU is the solid amber line and physical memory in use is the dashed bone line; samples arrive every two seconds while the page is visible. Uptime, process count, available memory, and free system-drive space sit below the trace.
- **Security posture:** antivirus, firewall, Secure Boot, UAC, and TPM states reported by Windows. These checks are read-only, and TPM details require an elevated session.
- **Worth a look:** measured checks that lowered the index, with the points at risk and a practical next step. It is an explanation, not an automatic fix list.
- **Top memory:** the largest working sets at the moment.
- **Maintenance:** entry points to Cleanup, Startup, Uninstall, and tracked tweaks.

The score is recomputed when you open the Dashboard, when you press **Recheck index**, and about every 30 seconds while the page is visible. Live traces update every two seconds independently. Rechecks use a recent window from the live trace for processor load, rather than one instantaneous spike, and the first calibrated reading uses the median of the first few samples. A sustained high CPU reading can lower the index without meaning the PC is failing; use the trace to see whether the load is sustained.

![Dashboard live traces and attention items](assets/preview-dashboard-live.png)

The same instrument panel in the light theme:

![Dashboard in the light theme](assets/preview-dashboard-light.png)

## Specifications

![Specifications summary](assets/preview-specs-summary.png)

Specs is a read-only equipment inventory. It is organized into five tabs:

- **Summary:** machine, Windows, processor, memory, graphics, system drive, firmware, and boot facts.
- **Hardware:** processor details, memory modules and slots, graphics adapters and displays, audio devices, battery, and ACPI thermal zones when the firmware exposes them.
- **Storage:** physical disks, media and bus type, Windows Storage health, firmware, volumes, free space, and capacity.
- **Network:** physical adapters, link speed, IPv4 and IPv6 addresses, gateway, DNS, DHCP, and a MAC address that stays hidden by default.
- **Security:** antivirus products, firewall profiles, Secure Boot, UAC, TPM, and virtualization-based security status when the edition exposes it.

![Specifications hardware](assets/preview-specs-hardware.png)

![Specifications storage](assets/preview-specs-storage.png)

![Specifications security](assets/preview-specs-security.png)

Privacy and reliability choices:

- **Device identifiers are hidden by default.** Serial numbers, the hardware UUID, and MAC addresses require **Show identifiers** in this session. **Copy specs** follows the same switch; with it off, the copied report omits identifiers.
- **Unavailable data stays unavailable.** Queries that Windows does not expose are shown as unavailable or with a short reason; the app does not estimate a serial number or invent a sensor reading.
- **TPM details require elevation.** The status row says so instead of treating restricted access as a security failure.
- **Temperatures and fan speeds are not faked.** Windows does not provide a standard, reliable sensor API across hardware. If the firmware exposes an ACPI thermal zone, it is labeled as such. Otherwise the page explains that vendor sensor drivers would be required and that Tweak4Windows does not install a kernel driver.
- **Copy specs** produces a plain-text report for the clipboard. It is not uploaded.

The inventory uses CIM/WMI, the Windows Storage provider, Windows Security Center, the event log, the registry, and the system drive APIs. Each source is queried defensively and cached briefly; **Refresh** rebuilds the snapshot.

## Cleanup

![Cleanup page after a scan](assets/preview-cleanup.png)

Cleanup is preview-first and allowlisted. The page defines every target; it does not accept arbitrary folders from the user.

1. Choose a file age: **1 hour**, **24 hours**, **7 days**, **30 days**, or **Everything**. The age filter applies to time-based file categories such as temporary files, crash reports, system dumps, and prefetch data.
2. Click **Scan**. The scan reads every cleanup category it can access and reports item counts and sizes; it does not delete anything. Admin-only categories are shown as **admin required** when the app is not elevated.
3. Review the category ledger. Categories that are safe and useful by default start selected; advanced and dangerous ones do not.
4. Click **Clean selected**. A danger dialog lists the categories, total size, and permanent-deletion warning. The acknowledgment checkbox must be ticked before **Delete permanently** becomes available.
5. The page re-scans after cleaning and reports what was freed.

### Categories

| Category | Initial selection | Rights | What it removes |
|---|---|---|---|
| Temporary files | Selected | Standard | Files in your `%TEMP%` folder, with the chosen age limit |
| Windows temporary files | Off | Admin | `%SystemRoot%\Temp` |
| Browser caches | Selected | Standard | Cache, code cache, GPU cache, shader cache, and service-worker cache folders for Edge, Chrome, Brave, Vivaldi, Chromium, Opera, and Firefox. Cookies, history, passwords, and bookmarks are not touched |
| Crash reports and error reports | Selected | Standard | Windows Error Reporting archives and app crash dumps in your profile |
| Thumbnail and icon caches | Selected | Standard | `thumbcache_*.db` and `iconcache_*.db`; Windows rebuilds them |
| Graphics shader caches | Selected | Standard | DirectX, NVIDIA DXCache, and AMD DxCache shader caches |
| System crash dumps | Off | Admin, Advanced | Kernel minidumps and `MEMORY.DMP`; these are useful for crash analysis |
| Prefetch data | Off | Admin, Advanced | Windows launch traces; the first launch after cleaning may be slower |
| Recycle Bin | Off | Standard, Danger | Permanently empties all Recycle Bin contents for this account. This bypasses the Recycle Bin's normal recovery |
| Windows Update download cache | Off | Admin, Advanced | Stops Windows Update and BITS, clears `SoftwareDistribution\Download`, and restarts the services that were running. Installed updates are not removed |

Details and limits:

- **Locked files are skipped**, not forced. This is normal for files in use.
- If thumbnail or icon cache files are locked and **Restart File Explorer when caches are locked** is selected, the app offers to restart Explorer and retries those caches. Open folder windows close.
- Close browsers before cleaning browser caches for the best result. Cache files in use may be skipped.
- The scanner ignores reparse points and junctions and enforces a safety limit on file count and run time. A very large temp folder can take a while on the first scan; the UI reports a partial scan as **some skipped** rather than failing.
- The Windows Update category may cause Windows to download an update again. Installed updates stay installed.
- Cleanup is not part of the tweak rollback system. Deleted temporary files and caches cannot be restored by Tweak4Windows. The Recycle Bin category is called out as a danger for that reason.

## Uninstall

![Installed programs](assets/preview-uninstall.png)

The Uninstall page has three tabs.

### Programs

The program list is read from the Windows uninstall registry entries for all users and the current user, including 32-bit entries. It shows the display name, publisher, version, reported size, and an **Admin** badge when the uninstaller will need elevation.

- **Search installed programs** filters by name, publisher, version, and install location.
- **Updates and system components** reveals entries normally hidden from the list.
- **Details** shows the publisher, version, install size, install location, source, and the exact uninstall command.
- **Uninstall** shows that command before running it. The app starts the software vendor's own uninstaller through `cmd.exe`; it does not delete program files itself. Commands registered for all users request elevation through UAC when the app is not already elevated; per-user commands run in the current session.
- When the vendor uninstaller exits, the app rechecks the installed list. If the program is gone, it records the uninstall in a short history and offers to scan for leftovers. If the program remains listed, no leftover scan is offered; the vendor may need a reboot or may not have completed the removal.

The app cannot guarantee what a third-party uninstaller does. Review the vendor command if you are unsure, and use a restore point or backup for important systems.

### Windows apps

![Windows apps tab](assets/preview-apps.png)

This tab lists installed Appx/MSIX packages for the current account with friendly names from the Start menu and package manifests.

- **Show protected** reveals packages that are protected from removal. Protected checkboxes stay disabled.
- **Select suggested** selects a curated set of optional consumer apps such as Weather, News, Solitaire, Clipchamp, Teams consumer, Get Help, People, Office Hub, Your Phone, Maps, media apps, Feedback Hub, Skype, and Xbox components. It is a convenience, not a recommendation to remove everything; review the selection.
- **Also remove provisioned copies for new accounts** is available only when elevated. It removes the system-wide provisioned package, not just the current account's copy.
- Removing apps requires a danger dialog and acknowledgment. **Windows app removal is not handled by Tweak4Windows rollback**; reinstall from Microsoft Store if needed.

Protected packages include the Store, App Installer, shell and search experience hosts, account and lock components, UI/XAML and runtime libraries, Edge, media and image codec extensions, and Application Compatibility Enhancements. The app also refuses packages Windows marks non-removable. Dependencies are not removed automatically. If package data remains under `%LOCALAPPDATA%\Packages`, the app offers to move it into quarantine rather than delete it immediately.

### Leftovers

![Sample leftover scan](assets/preview-leftovers-scan.png)

After a completed uninstall, the Leftovers tab keeps a short history of recent uninstalls. Choose one and **Scan leftovers** to search for matching folders and Start menu shortcuts.

- Search roots: Program Files, Program Files (x86), ProgramData, Local AppData, Roaming AppData, LocalLow, and the user and all-users Start menus. Program Files and ProgramData matches need an elevated app.
- Scans are depth-limited, skip reparse points, protected system folders, the app's own data folder, and the program's original install location.
- Each candidate shows its path, size, reason, and a **High match** or **Medium match** confidence.
- A high match requires the full product phrase or a strong product word in the folder or shortcut name. A publisher-only match is always Medium, because a vendor folder does not prove ownership by the uninstalled product.
- Only high-confidence, accessible candidates are selected initially. Review every row before continuing.
- **Quarantine selected** moves the chosen files and folders into the app's quarantine. Nothing is permanently deleted. Restore or permanently delete the batch later from Tools > Quarantine.

**Registry leftovers are intentionally not deleted automatically.** A name match in the registry is not proof that a key belongs to the removed product, and deleting the wrong key can break another application or Windows itself. The scanner also cannot identify data folders whose names do not resemble the product. Use a restore point and the software vendor's documentation for registry cleanup.

## Startup

![Startup page](assets/preview-startup.png)

Startup lists entries from:

- `HKCU` and `HKLM` Run and RunOnce keys, in both 64-bit and 32-bit registry views.
- The current user's and all users' Startup folders.
- `.lnk` shortcut targets are resolved for display when possible.

The page groups active and disabled entries, identifies shortcuts, and shows whether an entry belongs to the current user or all users. Search filters the active list.

- **Disable** records the exact registry value or moves the shortcut into a backup folder under `%LOCALAPPDATA%\Tweak4Windows\StartupBackups`, then removes the active entry. The backup is what makes re-enabling exact.
- **Enable** restores the saved value or shortcut from the backup.
- **Security software entries are read-only.** The app does not disable Defender, antivirus, firewall, or similar protection.
- Entries owned by all users need an elevated app and are disabled in a standard-user session.
- Windows/system commands may require an extra confirmation.

This is not a full Autoruns replacement: it covers Run/RunOnce values and Startup folder shortcuts, not scheduled tasks, services, drivers, or logon scripts. Those remain in Windows tools such as Task Scheduler and Services. Disabling an entry does not uninstall the underlying application.

## Tools and quarantine

![Tools page quarantine manager](assets/preview-tools-quarantine.png)

Tools provides:

- **Restart File Explorer** so taskbar, Explorer, and context-menu changes appear immediately.
- **Create a restore point** through Windows System Protection. Requires elevation and System Protection enabled for the system drive.
- **Revert all tracked changes** using the saved baselines for every tweak the app has changed, newest first.
- **Open the data folder** containing `state.json`, `actions.log`, startup backups, and quarantine.
- **Copy a system report** with the Windows build, tweak states, and recent log lines for troubleshooting. The report is copied to the clipboard only; it is not uploaded.
- **Refresh every state** re-reads settings from Windows. The same page includes the quarantine manager.

Each quarantine batch shows its source, item count, size, date, and storage path. **Restore** moves items back to their original locations without overwriting existing files; anything that cannot be restored stays in quarantine. **Delete permanently** shows a danger dialog and requires an acknowledgment before the stored copies are removed.

## About page

![About page with the safety model and MIT license](assets/preview-about.png)

The About page is the release's reference card. It uses the same icon as the title bar, taskbar, tray, and EXE, and it explains:

- **What the app does** in six short feature notes, from exact rollback and the measured Dashboard to preview-first cleanup, uninstall quarantine, startup management, and local specs.
- **The safety model:** exact snapshots before writes, explicit acknowledgment for dangerous actions, quarantine instead of immediate deletion, and no background service, updater, telemetry, or network calls. It also states the boundaries plainly: Tweak4Windows does not disable Microsoft Defender, Windows Update, User Account Control, Secure Boot, or network access.
- **Who built it:** Benedictus RH @benedictusrey, linked to [github.com/benedictusrey](https://github.com/benedictusrey).
- **The license:** the full MIT text is shipped in `LICENSE` and displayed in the app, with the copyright line for 2026.

The page is in **Utilities > About** and is also reachable from the tray menu and from Tools. It is read-only; nothing on the page changes Windows state.

## The tweak catalog

41 tweaks are included. Some are specific to one Windows version or a minimum build; the rest work on both Windows 11 and Windows 10 subject to the minimum build above.

### Taskbar

- Left-align the taskbar (Windows 11; Restart)
- Hide the Widgets button (Windows 11; Restart)
- Hide the Task view button (Restart)
- Add End task to taskbar menus (Windows 11 build 22631+; Restart)
- Show seconds in the clock (Restart)
- Hide News and interests (Windows 10; Restart)
- Hide the Cortana button (Windows 10; Restart)
- Hide the taskbar search box (Windows 10; Restart)

### Start and search

- Turn off Start recommendations (Windows 11)
- Hide recently added apps
- Hide most used apps
- Stop tracking recent files
- Turn off Search highlights
- Remove web results from Start search (policy; sign-out for full effect)

### File Explorer

- Show file extensions (Restart)
- Show hidden files (Restart)
- Show protected operating system files (Advanced; Restart; show hidden files first)
- Use compact spacing (Restart)
- Open folder windows in separate processes
- Open File Explorer to This PC
- Turn off sync provider notifications
- Hide recent and frequent items in Home (Windows 11 22H2+)

### Appearance

- Dark mode
- Transparency effects
- Window animations (sign-out for all apps)
- Accent color on title bars

### Privacy

- Turn off the advertising ID
- Turn off suggestions and ads (Advanced)
- Turn off tailored experiences
- Stop feedback requests
- Turn off typing personalization (sign-out for all apps)
- Turn off activity history (Admin)
- Minimize diagnostic data (Admin; Advanced; Windows Home still sends required data)
- Disable the telemetry service (Admin; Advanced; DiagTrack)

### Performance

- Turn off background apps
- Skip the startup app delay (next sign-in)
- Turn off background recording (Game DVR)

### System

- Enable long file paths (Admin; Advanced; sign-out; apps must also support it)
- Turn off mouse acceleration (sign-out recommended)
- Enable clipboard history

### Context menu

- Use the classic context menu (Windows 11; Restart)

## Tweak rollback model

Before the first change to a tweak, Tweak4Windows saves:

- Each registry value's existence, type, and data.
- The complete value and subkey tree of keys declared by the tweak (the classic context menu handler key).
- Each affected service's start type, delayed-start flag, and running or stopped state.

The baseline is written to `%LOCALAPPDATA%\Tweak4Windows\state.json` before any write. State writes use a temporary file and move, so a crash should not leave a half-written JSON file. A readable action log is kept at `%LOCALAPPDATA%\Tweak4Windows\actions.log`.

After each change, the app re-reads Windows state. If verification fails, it restores the saved baseline and reports the error. If a rollback itself fails, the saved baseline stays in place so it can be retried.

If the current state already matches the saved state from the opposite direction, toggling back restores that exact state and removes the tracked entry. **Revert all changes** does the same for every tracked tweak, newest first. It does not reset Windows to factory defaults and does not touch settings the app never changed.

Settings changed outside Tweak4Windows are shown accurately but are not tracked. The baseline represents the state at the time of the app's own change.

### Advanced, admin, and danger badges

- **Admin** means elevation is required. The app asks before restarting elevated; it never quietly requests elevation.
- **Advanced** means the action has broader consequences or is harder to understand; it asks for confirmation and shows what will be written.
- **Restart** means File Explorer must restart for the change to appear. The prompt can be declined; the change is already saved and can be applied later from Tools.
- **Win 11** and **Win 10** mark version-specific items.
- **Danger** appears in cleanup dialogs and irreversible operations, always with a specific warning and, for destructive actions, an acknowledgment checkbox.

### What is deliberately not included

Tweak4Windows does not provide a registry cleaner, automatic deletion of registry leftovers, cookie/password/history cleaning, a shredder, bulk removal of all built-in apps, or switches that disable Windows Defender, UAC, Windows Update, or security services. It does not remove scheduled tasks in bulk or modify Windows installation images, and it does not install a kernel sensor driver. These omissions are intentional safety choices, not missing buttons.

## Portable EXE, package integrity, and antivirus

The portable release contains `Tweak4Windows.exe` plus the readable application files. The EXE is a small .NET Framework WinExe compiled with the C# compiler included in Windows. It starts the local PowerShell application and passes through arguments; it does not pack or hide the scripts.

- **Build it locally:** run `Build-Portable.ps1`. It writes `Tweak4Windows.exe` and a versioned portable ZIP under `dist\`.
- **Verify the package:** run `Verify-Package.ps1` inside the extracted folder. It checks every file against `SHA256SUMS.txt`.
- **Arguments still work:** `Tweak4Windows.exe -SelfTest` opens a diagnostic console, just like the CMD launcher.
- **Signing is supported:** `Build-Portable.ps1 -CertificateThumbprint <thumbprint>` signs the EXE and refuses to package an invalid signature.

No free packaging method can guarantee that every antivirus product or SmartScreen reputation service will accept an unsigned binary. A newly compiled unsigned EXE has no publisher reputation, even when its behavior is benign. The design avoids the usual high-risk packaging patterns: no packer, no obfuscation, no embedded payload, no self-extraction, no persistence, no background service, local operation, and stable version metadata. The source is visible and the package includes checksums.

Do not disable antivirus or add a permanent exclusion just to run the app. If a scanner flags the package, verify the hash, submit the file to the vendor as a false positive, and use signed releases for distribution. Microsoft's file submission page is https://www.microsoft.com/en-us/wdsi/filesubmission. Free or reduced-cost code-signing programs for eligible open-source projects exist, including the SignPath Foundation and Certum's open-source program; eligibility and identity requirements apply. A self-signed certificate does not build trust on other PCs. See [PORTABLE.md](PORTABLE.md) for the full rationale and build details.

## Local data and privacy

- State: `%LOCALAPPDATA%\Tweak4Windows\state.json`
- Action log: `%LOCALAPPDATA%\Tweak4Windows\actions.log`
- Startup backups: `%LOCALAPPDATA%\Tweak4Windows\StartupBackups`
- Quarantine: `%LOCALAPPDATA%\Tweak4Windows\Quarantine`
- Preferences such as theme, last view, cleanup age, category selection, recent uninstalls, and list filters are stored in the same state file.

Tweak4Windows performs its own inventory and maintenance locally, collects no telemetry, and does not upload reports. Vendor uninstallers follow their own network behavior. **Copy report** and **Copy specs** place text on the clipboard only when you click them. The health index is computed locally from Windows metrics, event counts, and security policy; it is never sent anywhere. The state file contains registry paths, values, and service configuration needed to undo changes and stays in your local profile. The only external navigation is the About page's developer-profile link; it opens in your default browser only when you click it.

## Files

```
Tweak4Windows.exe           Portable launcher (built locally)
Start Tweak4Windows.cmd     Script entry point; starts the EXE when present
Tweak4Windows.ps1           Entry point, diagnostics, startup
Tweak4Windows.xaml          WPF shell and visual styles
TweakCatalog.ps1            Declarative catalog of all 41 tweaks
Build-Portable.ps1          Compiles the launcher and creates the portable ZIP
Verify-Package.ps1          Verifies SHA-256 hashes in the portable package
PORTABLE.md                 Build architecture and antivirus guidance
LICENSE                     MIT license (Copyright 2026 Benedictus RH)
lib\Engine.ps1              Registry/service snapshots, rollback, state, tools
lib\Operations.ps1          Shared paths, quarantine, matching, formatting
lib\Health.ps1              CPU, memory, disk, uptime, and process metrics
lib\HealthIndex.ps1         Weighted health index, security posture, event checks
lib\Specs.ps1               Hardware and Windows inventory, spec report
lib\Cleanup.ps1             Allowlisted cleaner and compiled native scanner
lib\Startup.ps1             Run/RunOnce and Startup folder manager
lib\Uninstall.ps1           Program and Appx enumeration, removal, leftovers
lib\Interface.ps1           Navigation, search, themes, dialogs, tray, rendering
lib\Pages.Overview.ps1      Dashboard page implementation
lib\Pages.Specs.ps1         Specifications page
lib\Pages.Cleanup.ps1       Cleanup page
lib\Pages.Uninstall.ps1     Uninstall page and its three tabs
lib\Pages.Startup.ps1       Startup page
lib\Pages.About.ps1         About page, developer link, MIT license display
launcher\Tweak4WindowsLauncher.cs   Transparent C# launcher source
launcher\app.manifest       asInvoker manifest, DPI awareness, supported OS
assets\Tweak4Windows.ico    Multi-resolution app icon (EXE and notification area)
assets\Tweak4Windows-256.png  Icon image for the window, header, and About page
assets\preview-*.png        Documentation screenshots
dist\                       Portable folder and ZIP output
Win11ContextMenu.ps1/.cmd   Original standalone context-menu tool (still works)
README.md                   Introduction and download instructions
```

The original `Win11ContextMenu` scripts remain alongside the app. The same functionality is built into the Context menu category, so the standalone files are optional.

## Diagnostics

The launcher passes arguments through when given. Use a visible console for diagnostics:

```powershell
.\Start Tweak4Windows.cmd -SelfTest
```

```powershell
.\Start Tweak4Windows.cmd -UiSelfTest
```

Or run the script directly:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File .\Tweak4Windows.ps1 -SelfTest
```

`-SelfTest` covers catalog validation and live state reads, isolated registry rollback, synthetic cleanup and native-scanner tests, quarantine move/restore, startup registry and shortcut disable/restore, program and Appx enumeration, leftover matching, health metrics, deterministic health-index weighting and coverage, the live health index, security posture, hardware inventory, and report identifier privacy.

`-UiSelfTest` covers every page and tweak category including About, panel visibility, navigation counts, search matches and empty state, Dashboard score and trace rendering, every Specs tab, status-bar reset on navigation, theme resource switching, row state consistency, brand icon loading in the header and About page, the About version/license/developer link, and window icon loading.

Neither test deletes personal files or changes real tweaks. Both read hardware and security state; the self-test uses temporary data and registry locations for its write tests. Diagnostics exit with 0 when all checks pass and 1 when any check fails.

For a UI preview without opening a visible window:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File .\Tweak4Windows.ps1 -RenderShot .\preview.png -RenderTheme dark -RenderView overview
```

`-RenderTheme` accepts `dark` or `light`. `-RenderView` accepts `overview` (the Dashboard), `specs`, `all`, a category id such as `taskbar` or `privacy`, or `cleanup`, `uninstall`, `startup`, `tools`, and `about`. Rendering writes a PNG and may initialize local app state; use -DataDir with a temporary folder to keep preview state separate.

## Troubleshooting

**The Dashboard index is low.** Open **Worth a look** and review the checks that lost points. Unexpected shutdowns, low free space, disabled protection, pending restarts, and storage warnings are independent signals. The index is a heuristic; it does not mean Windows is broken.

**The index says partial coverage.** A required source was unavailable, such as the event log, Windows Security Center, or Secure Boot state. Unavailable checks are excluded rather than scored as failures. Coverage shows how much of the 1000-point model was measurable.

**The live trace is empty or short.** It starts collecting when the Dashboard is opened and holds 60 seconds of two-second samples. It resets when you leave the page. The index can be rechecked without waiting for the trace.

**The score changes between visits.** Processor load and memory headroom are live readings. Stability events, pending restart, and security posture change less often. Open **How it is scored** for the weights and sources.

**TPM or Specs details are unavailable.** TPM data often requires an elevated session. Some security classes, sensor classes, and vendor-specific fields are not exposed on every Windows edition or PC. Unavailable is shown as unavailable; the app does not guess.

**There are no temperatures or fan speeds in Specs.** Windows does not offer a standard, reliable hardware sensor interface across vendors. Tweak4Windows reads ACPI thermal zones only when the firmware exposes them and does not install a sensor driver.

**A serial number or MAC address is hidden.** Turn on **Show identifiers** on the Specs page. The setting is session-only; copy specs omits identifiers while it is off.

**The portable EXE says application files are missing.** Extract the complete ZIP and keep `Tweak4Windows.exe` beside `Tweak4Windows.ps1`, `Tweak4Windows.xaml`, `lib`, and `assets`. The EXE cannot run alone by design.

**Windows or antivirus flags the portable EXE.** Verify `SHA256SUMS.txt` with `Verify-Package.ps1`, use a trusted download source, and submit a false-positive report with the SHA-256. Signing is the durable fix for publisher reputation; see [PORTABLE.md](PORTABLE.md). Do not disable security software or add exclusions.

**Cleanup takes a long time or reports "some skipped".** The first scan can walk hundreds of thousands of temp files. The scanner is compiled for speed but enforces safety limits and skips locked or inaccessible files. Choose a shorter age window, close browsers, or clean a smaller selection first. "Some skipped" is normal and does not mean the clean failed.

**Cleanup says a category needs administrator rights.** Restart the app elevated from the notice on the page. Standard-user categories continue to work without elevation.

**The Recycle Bin cannot be restored after cleanup.** Emptying the Recycle Bin is permanent by design. It is not selected by default, and the danger dialog names it explicitly.

**A vendor uninstaller does nothing.** Some programs use Windows Installer or a separate maintenance tool and ignore their registered command. Run the program's own repair/uninstall entry in Settings > Apps, or contact the vendor. Tweak4Windows does not force-delete program files.

**A program remains in the list after uninstalling.** The vendor may not have removed its registry entry yet, or Windows may need a sign-out. Refresh the list; if it remains, the app will not offer a leftover scan because the removal is not confirmed.

**A Windows app is protected or cannot be removed.** The app blocks Store, shell, runtime, codec, and dependency packages on purpose. Use **Show protected** to see why an item is disabled, and remove optional apps from Settings if you need a path the app does not provide.

**The leftover scan finds nothing or only medium matches.** Folder names may not resemble the product, or the folders may sit outside the scanned roots. Medium matches are not selected automatically because a publisher name alone is weak evidence. Registry leftovers are never deleted automatically.

**I quarantined the wrong folder.** Open Tools > Quarantine and choose **Restore**. Existing files are not overwritten; a failed restore leaves the item in quarantine so you can inspect the error.

**A startup entry is protected or needs admin.** Security software is intentionally read-only. Entries owned by all users require an elevated app. This manager does not cover scheduled tasks or services; use Task Scheduler or Services for those.

**Create restore point fails.** Check that System Protection is enabled for the system drive and that the app is elevated. Windows limits how often checkpoints can be created; a recent checkpoint can cause a skip rather than an app error.

**A tweak does not look different.** Some settings are read when a UI surface opens, and some need a sign-out. Use the Restart prompt for Explorer-related items, or Tools > Restart File Explorer. Taskbar, context menu, clock seconds, and Explorer view changes commonly need that restart.

**Revert all reports a failure.** The dialog lists the individual tweaks and errors. Admin-owned changes require an elevated session. The same information is in `actions.log`.

**The state file is damaged.** The app copies it aside as `state.json.broken.<timestamp>` and starts fresh. Changes already applied to Windows remain; use the switches or Revert all for any tracked entries that are still present.

## Windows 10 and Windows 11

Windows 11 detection uses the build number (22000 and newer). Windows 11-specific tweaks include the modern taskbar layout and the classic context menu; Windows 10-specific tweaks include News and interests, Cortana, the taskbar search box, and the older feed setting. Some Dashboard checks and Specs fields also depend on the Windows edition and build. Secure Boot, TPM, VBS, and ACPI thermal data are reported only when Windows exposes them.

Windows 10 build 19041 or newer is supported. Some Windows 10 installations may not include Bahnschrift or Cascadia Mono; the interface falls back to Segoe UI and Consolas automatically and remains functional.

## License and credits

Tweak4Windows is released under the MIT License. Copyright (c) 2026 Benedictus RH. The full permission and warranty text ships in [LICENSE](LICENSE) and is displayed in the app's About page.

Developed by [Benedictus RH @benedictusrey](https://github.com/benedictusrey). The application is readable PowerShell and WPF, and the portable launcher source is included in the package.

## Notes and limitations

- This is a settings, maintenance, and inventory tool, not an image debloater. It does not remove built-in apps in bulk, modify installation media, or strip Windows components.
- The system index is a weighted health heuristic. It is not a benchmark, not a prediction of game performance, and not Microsoft's retired Windows Experience Index.
- Hardware sensor coverage is intentionally limited to what Windows exposes reliably. Temperatures and fan speeds are not read without a vendor sensor driver.
- Cleanup targets are fixed by the app. There is no "add any folder" option, by design.
- Browser cache cleaning does not touch cookies, history, passwords, sessions, or bookmarks.
- Windows app removal and vendor uninstalls are outside the tweak rollback system. Windows app data can be quarantined, but removed packages must be reinstalled from Microsoft Store.
- The startup manager covers Run/RunOnce values and Startup folder shortcuts, not scheduled tasks, services, drivers, or logon scripts.
- Registry leftovers from uninstalls are reported as unsupported for automatic deletion. A name match is not proof of ownership.
- The portable EXE is unsigned by default. No free packaging method guarantees a clean antivirus or SmartScreen reputation; see [PORTABLE.md](PORTABLE.md).
- Windows updates can change defaults or remove legacy surfaces. The app reports current registry and hardware state faithfully even if a future build changes a field.
- Use a restore point or backup for system-wide changes you are unsure about, and review every warning before confirming.

Tweak4Windows is provided as-is. It changes Windows settings and removes selected files only when you explicitly confirm; you remain responsible for reviewing and applying those actions.
