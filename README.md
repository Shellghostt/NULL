<p align="center"><img src="design/branding/null-app-icon.png" width="88" alt="NULL logo"></p>

<h1 align="center">NULL</h1>
<p align="center">An offline-first encrypted vault for Android, Windows and Linux.<br>Local by default. Optional sync on your own Cloudflare Free account.</p>

<p align="center">
  <img src="design/interface/flutter-previews/phone-dark.png" width="170" alt="NULL phone widget home">
  <img src="design/interface/flutter-previews/desktop-dark.png" width="640" alt="NULL desktop vault">
</p>

<p align="center"><img src="docs/media/video-placeholder.svg" width="520" alt="Video walkthrough coming soon"></p>
<!-- Replace the placeholder above with your uploaded video when ready. -->

Screens use synthetic data. [Light/dark gallery](design/interface/README.md)

## Features

Logins, secure notes, API/SSH key text, nested folders, tags, favourites and search. Local password generation, TOTP, encrypted backups and Chrome/Bitwarden CSV import. Optional offline sync with conflict review and device management. Android biometric unlock and authenticated autofill. Light/dark themes and desktop keyboard shortcuts.

[Security and platform information](docs/release.md) · [Report a vulnerability](SECURITY.md)

## Downloads

**Version: `1.0.0` · Build: `8`**

| Platform | Compiled package |
| --- | --- |
| Android 10+ · arm64 | [NULL-1.0.0-android-arm64.apk](https://github.com/Shellghostt/NULL/releases/download/v1.0.0/NULL-1.0.0-android-arm64.apk) |
| Windows 11 · x64 | [NULL-1.0.0-windows-x64-setup.exe](https://github.com/Shellghostt/NULL/releases/download/v1.0.0/NULL-1.0.0-windows-x64-setup.exe) — unsigned installer |
| Ubuntu 24.04 · x64 | [NULL-1.0.0-linux-x86_64.AppImage](https://github.com/Shellghostt/NULL/releases/download/v1.0.0/NULL-1.0.0-linux-x86_64.AppImage) |

[SHA-256 checksums](https://github.com/Shellghostt/NULL/releases/download/v1.0.0/SHA256SUMS) · [Release notes](https://github.com/Shellghostt/NULL/releases/tag/v1.0.0)

Install the matching package; on Linux, allow execution with `chmod +x`. Create a vault with a 15+ character master password, save its recovery key, then add items. Verify an encrypted backup before upgrading. Android's signed `.release` app installs separately from the debug preview; never clear your old vault to switch.

## Guides

[All features and daily use](docs/user-guide.md) · [Cloudflare Free setup](docs/cloudflare.md) · [Backups and upgrades](docs/backup-and-upgrades.md) · [Build from source](docs/setup.md)

Original source: [MIT](LICENSE). [Third-party notices](THIRD_PARTY_NOTICES.md) · [Contributing](CONTRIBUTING.md) · [Report a vulnerability privately](SECURITY.md).
