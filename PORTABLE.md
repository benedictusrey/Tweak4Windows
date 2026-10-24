# Portable build and antivirus notes

Tweak4Windows is a folder-based portable app. `Tweak4Windows.exe` is a small launcher for the readable PowerShell application beside it. The release is packaged as a ZIP so the EXE and its application files stay together; it is not an installer and does not self-extract. Version 1.0.0 uses the new Tweak4Windows icon for the title bar, taskbar, tray, header, About page, and the EXE itself.

## What the launcher does

- Starts the Windows PowerShell 5.1 that is included with Windows.
- Passes `-STA -File Tweak4Windows.ps1` and any arguments you supplied.
- Shows the application. With no arguments it does not open a console window.
- Requests only the normal user token (`asInvoker`); administrator rights are requested later, only when you choose an Admin action.
- Leaves the app running in the notification area with Open, About, and Exit actions; the tray icon is disposed when the app closes.
- Has no background service, startup task, driver, network client, telemetry, or updater.

`Start Tweak4Windows.cmd` is kept for script-based use. With no arguments it starts `Tweak4Windows.exe` when it is present, so the normal launch remains silent. Arguments are for diagnostics and intentionally keep a console visible.

It does **not** pack, encrypt, obfuscate, or download the PowerShell code. You can open every `.ps1` and `.xaml` file in the ZIP and read it. The C# launcher source and its manifest are included in the package.

The release is MIT licensed. The full text is in `LICENSE` beside the EXE, and the in-app About page displays the same copyright and permission notice. Tweak4Windows was developed by Benedictus RH @benedictusrey; the About page links to https://github.com/benedictusrey.

## Why there is no single-file self-extracting EXE

A true one-file build would have to unpack scripts to disk or host them inside a binary. Packing or extracting scripts can complicate inspection and may attract heuristic detections. The chosen folder layout is deliberately boring: a tiny native launcher, visible source files, and no embedded payload. This keeps the launcher and scripts available for inspection.

## There is no guarantee

No free packaging technique can guarantee that every antivirus product and every SmartScreen reputation service will accept a new unsigned binary. Reputation is partly historical and publisher-based. A fresh binary with no signing history can be flagged even when its behavior is benign.

Do not disable antivirus, add a permanent exclusion, or bypass a corporate security control to run Tweak4Windows. If your security software blocks it, verify the download and report a suspected false positive.

## What you can do

1. **Use a release ZIP from a source you trust.** Keep the folder intact; do not copy only the EXE.
2. **Verify the hashes.** In the package folder run:

   ```powershell
   powershell.exe -NoProfile -File .\Verify-Package.ps1
   ```

   Every file listed in `SHA256SUMS.txt` should report OK. Compare the ZIP hash with the release checksum before extraction. The internal verifier checks listed files, not extra files or code safety.
3. **Check the file properties.** The EXE reports version 1.0.0, a product name, a description, and the multi-resolution Tweak4Windows icon. An unsigned file shows no trusted publisher.
4. **Submit a false positive.** Microsoft accepts files at https://www.microsoft.com/en-us/wdsi/filesubmission. Antivirus vendors also publish false-positive submission forms. Include the exact file hash and a short explanation that the EXE launches a locally stored PowerShell UI.
5. **Sign the launcher for repeat distribution.** Authenticode signing is the durable publisher-reputation path. Certificate providers and open-source signing programs have their own eligibility, identity, and pricing requirements. A self-signed certificate is not trusted on other PCs and does not build reputation.

## Signing the build

`Build-Portable.ps1` can sign the EXE with an installed code-signing certificate:

```powershell
.\Build-Portable.ps1 -CertificateThumbprint '0123456789ABCDEF0123456789ABCDEF01234567'
```

The thumbprint must belong to a code-signing certificate in `Cert:\CurrentUser\My` or `Cert:\LocalMachine\My`. The script uses a timestamp server and refuses to package a signature that is not valid. The default unsigned build is useful for local use and review, but signing requires a certificate you control.

## Building locally

The build uses `csc.exe` from the .NET Framework already installed on Windows:

```powershell
.\Build-Portable.ps1
```

Outputs:

- `Tweak4Windows.exe` in the project root.
- `dist\Tweak4Windows-<version>-portable\` with the launcher, application files, LICENSE, icons, and screenshots.
- `dist\Tweak4Windows-<version>-portable.zip` with the same folder and SHA-256 checksums.

The app can be built from the included source; byte-for-byte reproducibility is not claimed. No third-party compiler, download, or paid packer is required.

For detection reports, see [SECURITY.md](SECURITY.md). For build validation and pull requests, see [CONTRIBUTING.md](CONTRIBUTING.md).
