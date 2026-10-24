# Privacy and local data

Tweak4Windows performs its own system inventory, monitoring, tweak, and cleanup work locally. It has no built-in telemetry, account login, cloud sync, advertising, or automatic updater.

## What the app reads

The app reads Windows settings, hardware and OS information, selected event logs, security status, process memory usage, installed programs, supported Windows app packages, startup entries, and supported cleanup locations. Availability depends on Windows and your privileges.

Specs hides serial numbers, the hardware UUID, and MAC addresses by default. **Show identifiers** reveals them for the current session; **Copy specs** follows that choice. Other fields can still identify your device or network, so review any report before sharing it.

## What the app stores

Local state lives in `%LOCALAPPDATA%\Tweak4Windows`, including settings, tracked-change backups, action logs, and quarantined items. Quarantine can contain files you chose to move, including application data. Treat it as personal data.

The portable application files stay in the extracted app folder. Running under a different administrator account uses that account's per-user settings and local data folder.

## What leaves your computer

The app does not upload reports automatically. Copying a report puts it on your clipboard; sharing it in an issue or elsewhere is your choice. Opening the developer link uses your browser and its normal network behavior. Registered vendor uninstallers may use the network according to their own policies.

## Remove the app and its data

Restore any tracked changes, disabled startup entries, or quarantined files you want to keep before removing the app. Close it, then delete the extracted application folder. You may also delete `%LOCALAPPDATA%\Tweak4Windows` after reviewing its contents.

Deleting backups or quarantine removes those recovery options. Deleting the app does not automatically undo settings, reinstall removed apps, or restore cleaned files.
