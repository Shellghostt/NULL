<p align="center"><img src="design/branding/null-app-icon.png" width="88" alt="NULL logo"></p>

<h1 align="center">NULL</h1>
<p align="center">An offline-first encrypted vault for Android, Windows and Linux.<br>Local by default. Optional sync on your own Cloudflare Free account.</p>

<p align="center">
  <img src="design/interface/flutter-previews/phone-dark.png" width="170" alt="NULL phone widget home">
  <img src="design/interface/flutter-previews/desktop-dark.png" width="640" alt="NULL desktop vault">
</p>

<p align="center"><a href="docs/media/null-cloudflare-quickstart.mp4"><img src="docs/media/cloudflare-poster.png" width="520" alt="Watch the narrated Cloudflare setup walkthrough"></a><br><a href="docs/media/null-cloudflare-quickstart.mp4">▶ Watch: connect NULL to Cloudflare Free — 2m48s</a></p>

Screens use synthetic data. [Light/dark gallery](design/interface/README.md) · [Video transcript](docs/media/cloudflare-walkthrough.md) · [Captions](docs/media/null-cloudflare-quickstart.vtt)

## Features

Logins, secure notes, API/SSH key text, nested folders, tags, favourites and search. Local password generation, TOTP, encrypted backups and Chrome/Bitwarden CSV import. Optional offline sync with conflict review and device management. Android biometric unlock and authenticated autofill. Light/dark themes and desktop keyboard shortcuts.

**Development preview: synthetic data only.** Independent security review and final release acceptance remain open. [Status and limitations](docs/release.md).

## Downloads

**Package version: `0.7.0-preview.1` · App version: `0.7.0+7`**

| Platform | Compiled package |
| --- | --- |
| Android 10+ · arm64 | [NULL-0.7.0-preview.1-android-arm64.apk](https://github.com/Shellghostt/NULL/releases/download/v0.7.0-preview.1/NULL-0.7.0-preview.1-android-arm64.apk) |
| Windows 11 · x64 | [NULL-0.7.0-preview.1-windows-x64-setup.exe](https://github.com/Shellghostt/NULL/releases/download/v0.7.0-preview.1/NULL-0.7.0-preview.1-windows-x64-setup.exe) — unsigned preview |
| Ubuntu 24.04 · x64 | [NULL-0.7.0-preview.1-linux-x86_64.AppImage](https://github.com/Shellghostt/NULL/releases/download/v0.7.0-preview.1/NULL-0.7.0-preview.1-linux-x86_64.AppImage) |

[SHA-256 checksums](https://github.com/Shellghostt/NULL/releases/download/v0.7.0-preview.1/SHA256SUMS) · [Release notes](https://github.com/Shellghostt/NULL/releases/tag/v0.7.0-preview.1)

Install the matching package; on Linux, allow execution with `chmod +x`. Create a vault with a 15+ character master password, save its recovery key, then add synthetic items. Verify an encrypted backup before upgrading. Android's signed `.release` app installs separately from the debug preview; never clear your old vault to switch.

## Guides

[All features and daily use](docs/user-guide.md) · [Cloudflare Free setup](docs/cloudflare.md) · [Backups and upgrades](docs/backup-and-upgrades.md) · [Build from source](docs/setup.md)

Original source: [MIT](LICENSE). [Third-party notices](THIRD_PARTY_NOTICES.md) · [Contributing](CONTRIBUTING.md) · [Report a vulnerability privately](SECURITY.md).
