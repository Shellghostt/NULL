# NULL 1.0.0 release verification

The owner authorized the 1.0.0 launch and confirmed that the human security audit is complete. The audit report is not published here; this is owner-provided acceptance, not an assistant-issued audit certification. Automated checks do not replace that review.

## Verification scope

| Area | Evidence / status |
| --- | --- |
| Human security audit | Owner confirmed complete on 2026-12-29; report held outside this repository. |
| Android signing recovery | Existing pinned key copied to a physical USB drive, copied back and used to sign/verify a public marker under Linux without Windows DPAPI. Owner confirmed separate offline password preservation. |
| Android identity | `dev.shellghost.null_vault.release`, same certificate as the signed preview; version 1.0.0/build 8. Final build/install verification is recorded with the release artifacts. |
| Backup restore | Native acceptance now verifies restore into empty storage, shutdown, reopen and item/TOTP preservation. Current CI results are authoritative. |
| Windows installer | Isolated install/upgrade/uninstall checks verify an encrypted synthetic user vault remains unchanged and can reopen. Hosted Windows validation uses a clean account separate from the owner's PC. |
| Ubuntu 24.04 | Release AppImage comes from Ubuntu 24.04 CI, with native integration, extracted bundle comparison and isolated startup checks. |
| Android 10 | The manual workflow enables minimum-OS emulator acceptance; record the actual result before marking this check passed. |
| Biometric enrollment change | Physical-device test requires an actual owner-performed enrollment change, invalidated-key rejection and password fallback. Key deletion alone is not equivalent evidence. |

Detailed validation evidence stays in ignored local storage. Missing or failed checks must not be described as passed. Release notes and CI identify the verified source revision.

## Signing and recovery

Only the public certificate pin in `packaging/android-release.json` belongs in Git. The production PKCS12 key and Windows-DPAPI password file stay outside source control. Never regenerate the identity: existing installations require the same signer for updates.

`scripts/build-android-release.ps1` unlocks the local password privately, disables the Gradle daemon/configuration cache, builds the versioned APK and verifies its signature against the public pin. It restores process environment variables afterward. Managed-memory erasure cannot be guaranteed.

`scripts/backup-signing-key.ps1` requires a physical USB drive, copies the encrypted key without replacing it, verifies the USB copy's private-key functionality in Linux and shows the password only in a private masked local window. Keep that password separately from the USB. The recovery test is a functional check of the copied identity, not a guarantee against loss of every recovery copy. Never upload private signing material or the password with releases.

The signed Android app and debug preview have different IDs. Preserve both installations' data. Use an independently verified encrypted backup or join the same cloud vault from an empty installation; never uninstall a working vault to force a transition.

## Packaging and limits

Supported targets are Android 10+ arm64, Windows 11 x64 and Ubuntu 24.04 x64. Windows installers are **unsigned**; no paid signing service is enabled. OS warnings are expected for an unsigned Windows package. Do not present it as Authenticode-signed.

Package the complete desktop runtime, including `data/`, native libraries and license notices. Inno Setup 7.1.1 and appimagetool 1.9.1 are pinned in `packaging/toolchain.json`. AppImage packaging derives the runtime from the verified tool rather than downloading an unpinned runtime. Retain packaging notices and the supplied runtime/library source inputs.

The release manifest is `packaging/release.json`. `scripts/prepare-release-downloads.ps1` assembles explicitly named artifacts and SHA-256 manifests. Use the verified Ubuntu 24.04 artifact for Linux distribution. A local newer-WSL build supplements validation but is not its replacement.

Known limits remain: managed strings and clipboard history cannot be reliably erased; remote revocation cannot erase offline copies; sync is not a backup; desktop capture protection is not promised. No security audit eliminates every risk. Read [the threat model](threat-model.md) and [backup procedures](backup-and-upgrades.md).

Cloud services stay on Workers Free and D1 Free. PyPI registration remains deferred because NULL currently has no legitimate Python distribution.
