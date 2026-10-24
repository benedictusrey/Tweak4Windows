# Contributing to Tweak4Windows

Contributions are welcome, whether you are fixing a bug, improving an explanation, checking accessibility, or proposing a Windows setting. Small, focused changes are easiest to review.

## Report a problem

Search [existing issues](https://github.com/benedictusrey/Tweak4Windows/issues) first. If the problem has not been reported, include:

- App version and how you launched it.
- Windows version, build, edition, and whether the app was elevated.
- Steps to reproduce, what you expected, and what happened.
- Relevant error text or a screenshot with personal information removed.

Review diagnostic reports and logs before posting. Remove usernames, device identifiers, network details, and unrelated paths. Follow [SECURITY.md](SECURITY.md) for vulnerabilities or suspected malicious downloads.

## Suggest an improvement

Explain the problem the change would solve and the Windows versions it affects. For new tweaks, describe the underlying setting, required privileges, restart behavior, and how the exact previous state can be restored. Discuss broad changes in an issue before investing in an implementation.

## Work on the code

1. Fork the repository and create a branch for one change.
2. Use Windows PowerShell 5.1 as the compatibility baseline. The UI uses WPF; the small launcher is C#.
3. Keep system operations in the appropriate `lib` module and tweak definitions in `TweakCatalog.ps1`.
4. Update the relevant documentation when behavior changes.
5. Open a pull request explaining the problem, resulting behavior, validation, and any limitations.

Preserve the app's safeguards: save original state before tracked changes, check privileges, keep destructive operations explicit, and preserve quarantine recovery. Avoid broad deletion targets, automatic registry cleanup, telemetry, or new dependencies without discussion.

## Validate changes

Run these commands from the repository root in a Windows test environment:

```powershell
powershell.exe -NoProfile -STA -File .\Tweak4Windows.ps1 -SelfTest
powershell.exe -NoProfile -STA -File .\Tweak4Windows.ps1 -UiSelfTest
.\Build-Portable.ps1
powershell.exe -NoProfile -File .\dist\Tweak4Windows-1.0.0-portable\Verify-Package.ps1
```

The engine self-test writes to temporary folders and a dedicated HKCU test key, then cleans up. It also reads live inventory and security information, so results can depend on the machine. UI checks require a Windows desktop environment. Follow local execution policy rather than disabling organization controls.

For a setting change, also test apply and restore in a disposable VM or suitable test account. For UI changes, inspect both themes and relevant window sizes. Report what you tested and what you could not test; a passing self-test alone does not establish compatibility with every Windows build.

Do not commit `dist`, local logs, personal reports, credentials, or machine-specific state. Release binaries belong in GitHub Releases.

## Community and license

Be constructive, respect differing experience levels, and focus feedback on the work. By submitting a contribution, you agree that your contribution may be distributed under the project's [MIT License](LICENSE). Only contribute material you have the right to share.
