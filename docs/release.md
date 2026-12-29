# Release preparation

Release acceptance is in progress. No production release is authorized or certified by the existence of these build definitions. The current 0.7.0 preview remains synthetic-data-only. Do not tag/publish v1.0 until the gates below have actual evidence.

## Required acceptance

- Independent crypto, sync and Android autofill review, with findings addressed.
- Supported-platform runtime checks, including the deferred Android 10 emulator and biometric enrollment-change acceptance.
- Backup restoration into an independent empty installation and reopen verification.
- Confirmed Android package ID `dev.shellghost.null_vault.release`, production signing identity and secure recovery copies of the keystore.
- Windows installer install/upgrade/uninstall checks in a separate test account, preserving vault data.
- Linux AppImage startup and native-library loading on Ubuntu 24.04, without relying on the build checkout.
- Third-party notices, artifact checksums and explicit owner approval for publication.

Routine CI and generated self-review do not replace independent review. Missing evidence is a blocker, not a passed check.

## Android

Release builds no longer fall back to the debug key. Supply `NULL_SIGNING_STORE_FILE`, `NULL_SIGNING_STORE_PASSWORD`, `NULL_SIGNING_KEY_ALIAS` and `NULL_SIGNING_KEY_PASSWORD` through a private local process or CI secret store. Never put values in command arguments, code, tests, logs, screenshots or chat. Do not run Gradle with environment dumps or secret-bearing debug output.

The owner requested automated setup. A long-lived signing identity was created with Java keytool outside the repository at `D:\Developer\NULL\private\android-release\NULL-release.p12`. Its random password is protected with Windows DPAPI for the current account; directory permissions grant access only to that account and SYSTEM. A verified encrypted local copy is in `D:\Developer\NULL\private\android-release-backup`. No private values are committed or emitted. The public certificate pin is in `packaging/android-release.json`.

After signing, use the installed Android `apksigner verify --verbose --print-certs` to verify the APK and compare its public certificate fingerprint to the intended identity. Publish only verified outputs and hashes. A new production certificate cannot update the existing debug-signed package in place. Do not uninstall the owner's preview to work around that mismatch; verify an encrypted backup and test the transition separately.

`scripts/build-android-release.ps1` automatically unlocks that password under the owner's Windows account, disables the Gradle daemon/configuration cache, builds the APK, verifies its signature against the keystore and public certificate pin, and saves the APK/checksum under `.local/android-release`. It restores the prior process environment afterward. Password strings exist temporarily in managed runtime/process memory; no complete memory-erasure guarantee is made. An interactive fallback is available for manually managed keystores, and must only be used in a private local terminal. The helper does not install or publish the APK.

Do not regenerate the identity: future updates require the same key. The initializer refuses to replace the pinned identity. Keep the private folders protected and out of source control. DPAPI is bound to this Windows account; the local duplicate is not a tested cross-machine/disaster-recovery backup. Establish and verify an independent recovery method before public release.

The `.release` application installs alongside the preview. The signed 0.7.0 app passed signature/pin verification and first-launch checks on the owner's Samsung phone, showing the empty setup screen with privacy protection available. The old app is labelled NULL preview and was updated in place without clearing its data. No production vault was seeded, copied or deleted for testing. Full backup/restore acceptance in the new namespace remains pending; follow [sync-v1.md](sync-v1.md) to join an existing sync account on an empty installation.

## Windows and Linux

Approved tools are Inno Setup 7.1.1 and appimagetool 1.9.1, pinned with official GitHub asset hashes in `packaging/toolchain.json`. Verified downloads are in `D:\Developer\NULL\release-tools`; Inno Setup's Authenticode signature was valid. After automatic approval review blocked installer execution, the owner installed Inno Setup 7.1.1 manually at `C:\Program Files\Inno Setup 7`. Its compiler version and signature were verified. No paid signing service or subscription is enabled.

Compile `packaging/windows/null.iss` with explicit `BundleDir`, `OutputDir` and `AppVersion` preprocessor definitions, using `--no-ide-signtools` to avoid implicit local signing settings. It is per-user, targets Windows 11 x64, packages the full runtime, and intentionally does not delete vault/application-support data during uninstall. The branded 0.7.0 preview installer compiled successfully. `scripts/test-windows-installer.ps1` passed a scoped install, fixture version upgrade, uninstall and public user-file retention rehearsal in a unique ignored directory; it refuses existing NULL registrations and never launches the app or opens a vault. This does not replace separate-account vault-preservation acceptance. The installer remains unsigned unless an explicitly approved signing identity is configured; do not present it as signed.

For Linux, preserve the complete Flutter bundle at the AppDir root (`null_vault`, `data/`, `lib/`) and add the desktop entry, original app icon and AppRun. Do not relocate native assets away from their expected relative paths. Set AppRun/executable permissions. Pin the AppImage runtime before building; do not allow an unrecorded latest-runtime download. Verify the final AppImage on a clean supported environment, including sodium/SQLite loading. The portable tar.gz rehearsal from portable packaging is not an AppImage acceptance result.

`scripts/build-appimage.sh` verifies the tool SHA-256 and derives its runtime from the embedded prefix of that exact approved AppImage, avoiding an unpinned runtime download. The branded 0.7.0 preview was rebuilt with the approved identity; regular bundle files matched after extraction and an isolated 10-second Xvfb launch passed. The local WSL build is supplementary and does not replace clean Ubuntu 24.04 release acceptance. Staging and local evidence are not release assets.

## Distribution

Generate SHA-256 checksums from the final signed artifacts, retain third-party notices, and prepare a draft GitHub release for review before publication. Keep private keys, databases and local evidence out of uploaded artifacts. GitHub PRs are reviewed/merged by the owner.

PyPI is deferred: NULL is currently Flutter/Dart/Rust and has no Python distribution. Do not reserve a placeholder name or publish an empty package. A useful Python companion would need its own agreed scope and packaging before registration.
