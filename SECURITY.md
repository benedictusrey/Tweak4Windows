# Security and antivirus guidance

Tweak4Windows changes Windows settings and includes cleanup and uninstall tools. Its safeguards reduce accidental changes, but no system utility can promise complete safety. Read confirmations, keep backups, and run with administrator rights only when needed.

## Supported reports

Security fixes currently focus on the latest published release. Reports affecting older releases are welcome, but maintainers may ask you to check the current version. There is no guaranteed response time or long-term support commitment.

## Report a vulnerability

If GitHub offers **Report a vulnerability** on this repository's Security tab, use that private reporting route. Do not post exploit details, credentials, personal data, or sensitive logs in a public issue.

If private reporting is unavailable, open an issue asking the maintainer to arrange a private channel, without including sensitive details. Acknowledge the affected version and general area only. No separate security email address is advertised by this project.

A useful private report includes the affected version, Windows build, required privileges, reproduction steps, expected impact, and a minimal example. Please allow time for assessment and a fix before sharing exploit details publicly.

## Antivirus or SmartScreen warnings

The launcher starts readable PowerShell scripts beside it. The default build is unsigned, and the app can change registry settings, manage startup entries, remove selected files, and invoke uninstallers. New binaries and these behaviors may trigger reputation or heuristic warnings.

A detection may be a false positive. It may also indicate a modified download or a real issue. Open-source availability, a matching checksum, or a clean scan is not a guarantee of safety.

If a file is blocked:

1. Keep antivirus protection enabled and leave the file blocked while investigating.
2. Confirm that you downloaded it from [this repository's Releases](https://github.com/benedictusrey/Tweak4Windows/releases).
3. Calculate its SHA-256 hash and compare it with the release checksum. A mismatch means you should not run that copy.
4. Record the app version, filename, SHA-256, antivirus product and version, detection name, and date. Report those details in an issue, with personal information removed.
5. Submit a suspected false positive to the detecting vendor. Microsoft provides a [file submission portal](https://www.microsoft.com/en-us/wdsi/filesubmission).

Do not disable antivirus, create blanket exclusions, or bypass workplace security controls to run the app. Avoid uploading personal logs or private files to public scanning services.

## Verification limits

The release checksum covers the downloadable ZIP. Inside the package, `Verify-Package.ps1` checks files listed in `SHA256SUMS.txt`. The internal manifest does not reject extra, unlisted files, and neither check replaces source review or antivirus protection. Use a newly extracted folder for verification.

Checksums published alongside downloads help establish consistency with that release. Authenticode signing can identify a publisher when a trusted certificate is used; unsigned builds have no such publisher assurance. See [PORTABLE.md](PORTABLE.md) for the build and signing process.
