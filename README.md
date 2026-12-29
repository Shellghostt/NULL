<p align="center"><img src="design/branding/null-app-icon.png" width="96" alt="NULL logo"></p>

# NULL

An offline-first personal password manager for **Android, Windows and Linux**, with encrypted local storage and optional self-hosted sync on **Cloudflare Workers Free + D1 Free**.

**Development preview — 0.7.0+7. Use synthetic data only.** Independent security review and final platform/recovery acceptance remain open. A signed preview is not an independently audited release. See [release status](docs/release.md).

[User guide](docs/user-guide.md) · [Cloudflare setup](docs/cloudflare.md) · [Build from source](docs/setup.md) · [Security](SECURITY.md) · [MIT license](LICENSE)

## Features

| Feature | What you can do |
| --- | --- |
| Local vault | Work offline without an account; store logins, notes, API keys and SSH key text. |
| Organization | Nested folders, tags, favourites and search while unlocked. |
| Password tools | Generate passwords locally and explicitly reveal/copy fields. |
| TOTP | Store supported TOTP settings and view rotating verification codes. |
| Backups | Export encrypted `.nullbackup` archives and restore into an empty installation. |
| CSV import | Preview Chrome/Bitwarden CSV, inspect duplicates/skipped rows and confirm selected items. |
| Optional sync | Sync offline edits, review conflicts and manage devices through your own single-owner server. |
| Android biometrics | Per-use protected Keystore operation with master-password fallback. |
| Android autofill | Authenticate and approve the destination app or exact HTTPS website host. |
| Interface | Phone widget home, desktop three panes, light/dark themes, keyboard shortcuts and reduced motion. |
| Privacy | No application telemetry, encrypted sensitive metadata, Android screenshot protection and memory-only sync sessions. |

NULL does not provide hosted accounts. Desktop browser extensions, passkeys and SSH-agent integration are outside this version.

## Get the app

There is **no stable public release yet**. Future approved packages will appear under [Releases](https://github.com/Shellghostt/NULL/releases). For now, build from source or download temporary preview artifacts from a successful [Actions run](https://github.com/Shellghostt/NULL/actions). Artifacts expire and downloading may require a GitHub login.

| Platform | Installation |
| --- | --- |
| Android 10+ arm64 | Install the reviewed APK. Local signed preview: `dev.shellghost.null_vault.release`. Routine CI: debug-signed `dev.shellghost.null_vault`. These are separate installations. |
| Windows 11 x64 | Extract the complete CI runtime and run `null_vault.exe`; keep its DLLs and `data/` beside it. The local Inno installer remains an unsigned preview. |
| Ubuntu 24.04 x64 | Download the AppImage, run `chmod +x ./NULL-*-preview.AppImage`, then launch it from a graphical desktop with required native libraries. See [Linux setup](docs/setup.md#linux-and-ci). |

Compare packages against their accompanying SHA-256 manifests. Checksums establish byte identity, not independent safety. Verify an encrypted backup before upgrades; never uninstall or clear a working vault to update it.

## First use

1. Create a local vault with a master password of at least **15 characters**.
2. Save and acknowledge its recovery key. The key is not a backup of the records.
3. Choose **New item**, select a type, enter synthetic data and save.
4. Browse with phone widgets or desktop navigation; add folders, tags and favourites.
5. Open **Settings → Backup and data tools**, export an encrypted backup and verify restoration in a separate empty installation.
6. Optionally follow [Cloudflare setup](docs/cloudflare.md), then open **Settings → Cloud sync and devices**.

Android backgrounding and five minutes of inactivity lock the vault. Lock/exit clears cloud sessions; sign in again to resume sync. Keep the master password available even with biometrics enabled.

| Desktop shortcut | Action |
| --- | --- |
| `Ctrl+K` | Search |
| `Ctrl+N` | New item |
| `Ctrl+L` | Lock |

Read the [complete user guide](docs/user-guide.md) for all features, recovery and troubleshooting.

## Interface

Synthetic-data Flutter renders from interface validation, before the final logo:

| Phone | Desktop |
| --- | --- |
| ![Phone home](design/milestone-2/flutter-previews/phone-dark.png) | ![Desktop vault](design/milestone-2/flutter-previews/desktop-dark.png) |

[Light/dark gallery](design/milestone-2/README.md) · [Brand assets](design/branding/README.md)

## Cloudflare walkthrough

[Watch the short narrated video](docs/media/null-cloudflare-quickstart.mp4) · [Captions](docs/media/null-cloudflare-quickstart.vtt) · [Transcript](docs/media/cloudflare-walkthrough.md)

The video uses explanatory graphics and placeholders, with no credentials or real account footage. The [full guide](docs/cloudflare.md) covers deployment, D1 migrations, the one-time owner setup grant and connecting devices. Cloudflare receives encrypted records and necessary sync/authentication metadata, not your plaintext master password, recovery key or vault key.

## Build and contribute

Install the pinned toolchains in [setup](docs/setup.md), then:

```sh
git clone https://github.com/Shellghostt/NULL.git
cd NULL/packages/core
dart pub get --enforce-lockfile
dart run build_runner build
dart test
cd ../../app
flutter pub get --enforce-lockfile
flutter run -d windows
```

Choose `linux` on a configured Linux desktop or a test Android device ID. `scripts/dev-env.ps1` is specific to the developer's D: layout; other machines need their own environment. Never run integration drivers against a working vault.

Read [CONTRIBUTING.md](CONTRIBUTING.md), [SECURITY.md](SECURITY.md), the [threat model](docs/threat-model.md) and [architecture plan](docs/plan.md). Submit changes through PRs and use synthetic data only.

## License

Original project source is under the [MIT license](LICENSE), copyright Aditya and NULL contributors. Dependencies and fonts retain their own licenses; see [third-party notices](THIRD_PARTY_NOTICES.md). No security warranty or exclusive rights to third-party names/marks are implied.
