# NULL development setup

## Windows tools and preview

The local SDKs and caches are on D:. In a fresh PowerShell terminal:

```powershell
Set-Location D:\PROJECTS\Null
. .\scripts\dev-env.ps1
flutter doctor -v
Set-Location packages\core
dart pub get --enforce-lockfile
dart run build_runner build
dart test --reporter expanded
Set-Location ..\..\app
flutter pub get --enforce-lockfile
flutter run -d windows
```

The window should show **NULL**, **Setup ready**, and a notice that password storage is unavailable. A failed native check shows a generic retry message, never exception contents. Close the window to quit. The public probe uses the platform application-support directory; no user vault is created.

Additional checks from app/:

```powershell
flutter analyze
flutter test --reporter expanded
flutter test integration_test/foundation_test.dart -d windows
flutter build windows --release
flutter build apk --debug --target-platform android-arm64
```

The Windows release bundle is under app/build/windows/x64/runner/Release; keep its DLLs and data directory beside null_vault.exe. The Android preview is app/build/app/outputs/flutter-apk/app-debug.apk; install only as a development preview on a test Android 10+ device. It is debug-signed. There is no release signing setup.

Do not run simultaneous Flutter builds for different platforms in the same checkout: native-asset builds share generated files. Use separate checkouts in CI or run platform builds sequentially locally.

## Core

packages/core is plain Dart with FFI dependencies, not Flutter. The committed generated Drift file can be regenerated with `dart run build_runner build`. Pin dependencies using the committed lockfile; do not override test_api. Milestone 0's database stores a public marker only and must never be reused as an unencrypted vault.

## Local Worker and D1

Use Node 22.22.3, Rust 1.100.1 with wasm32-unknown-unknown, and worker-build 0.9.0. The PowerShell environment script locates the installed tools. From server/:

```powershell
npm ci --no-audit --no-fund
cargo fmt --check
cargo clippy --locked --target wasm32-unknown-unknown -- -D warnings
npm run build
npm test
npm run db:local
npm run dev
```

Visit http://127.0.0.1:8787/health. Expected response after local migrations:

```json
{"status":"ok","database":"ready"}
```

Tests create isolated temporary D1 state and start loopback-only Workers. They cover migrated storage, missing storage, unknown APIs, and rejected health mutations. Production account, vault, session, and sync schemas do not exist.

wrangler.jsonc intentionally contains an all-zero synthetic database ID and disables workers.dev, preview URLs, and observability. Do not deploy it as-is. No real tokens belong in .dev.vars, fixtures, logs, or commits. If later cloud access is authorized, use the provider's external credential storage and a separate development database/configuration.

## Linux and CI

CI targets Ubuntu 24.04 x64 and Windows 2022 runners, plus Android 10+ output compiled with API 36. Install clang, CMake, Ninja, pkg-config, GTK 3 development headers, and Xvfb on Linux. Use Flutter 3.50.4 and the repository Rust/Node pins.

Per user preference, routine PR CI builds Android and runtime tests use the authorized phone. Android 10 emulator validation is deferred. The workflow's manual `android_emulator` input enables the retained emulator checks when requested later; a green routine Android job establishes build/core/app checks, not emulator runtime acceptance.

Local WSL Ubuntu 26.04 is supplementary validation. Its SDK/cache live under /mnt/d/Developer/NULL; temporary files use ~/.cache/null-foundation-tmp inside the Ubuntu VHD, which is also physically on D:. This provides Linux FIFO support required by GNU Make. Windows and Linux must use separate Flutter SDKs and separate package/native-asset caches. Do not point Linux at the Windows SDK or share a .dart_tool directory across running builds. Copy this checkout to a Linux build directory or use a separate Git worktree for Linux checks.

From a Linux checkout with tools on PATH, run core generation/analysis/tests, app analysis/widget tests, `xvfb-run -a flutter test integration_test/foundation_test.dart -d linux`, and `flutter build linux --release`. CI runs the corresponding checks and retains preview artifacts briefly.

The local WSL helper checks an isolated snapshot. After committing, prepare and run it from PowerShell at the repository root:

```powershell
git archive --format=tar --output=D:\Developer\NULL\linux-source.tar HEAD
wsl -d Ubuntu -- bash /mnt/d/PROJECTS/Null/scripts/check-linux-local.sh
```

It requires the Linux Flutter SDK and Linux native packages installed during setup; it does not use or modify the Windows app build directory. The helper validates the archived commit, not later uncommitted edits.

## External acceptance gates

Private source is hosted at https://github.com/Shellghostt/NULL. Each milestone uses its own branch and PR against main; merging requires explicit user approval. CI runs on PRs and main, with manual dispatch available. Treat the current PR's checks as the authoritative hosted result, not the existence of a workflow file.

Milestone 1 routine CI and the Cloudflare smoke check passed; temporary cloud resources were removed. Milestone 2 is now authorized on its own branch. Dependent milestone PRs may target the preceding milestone branch until it merges, then retarget main. Never merge without explicit approval. Android emulator execution remains deferred.

## Milestone 2 preview

Run `flutter run -d windows` from app, or install the normal arm64 debug APK on the authorized phone. The updated preview version is 0.2.0+2. Test APKs use the same development application ID: reinstall the normal APK after an integration test so tapping NULL opens the app rather than the test runner. Preserve app data; do not uninstall or clear storage to update.

Create a synthetic master password (at least 15 characters), save the generated recovery key outside the app, acknowledge it, then unlock. This preview stores encrypted items locally. Use the phone widgets or desktop sidebar to browse; use New item for logins, notes, API/SSH text and folders. Editing supports tags and favourites. Search stays in unlocked memory. Ctrl+K searches, Ctrl+N creates an item, and Ctrl+L locks on desktop.

Settings switches light/dark mode. Five minutes of inactivity or Android backgrounding locks the vault. Where desktop session notifications are unavailable, Settings explains the manual-lock requirement. Android blocks capture before secret input. Recovery restore, backups, sync, autofill and biometrics remain deferred. Use only synthetic data until the release review and backup-restoration gates pass.

Core tests are `dart test --reporter expanded` in packages/core. App tests are `flutter test --reporter expanded`. Desktop native checks use `flutter test integration_test -d windows` or `xvfb-run -a flutter test integration_test -d linux`. Phone integration requires an isolated application ID and `--keep-app-running`; follow [the Android procedure](android-v1.md). Flutter drive can uninstall its target during cleanup, including its data. Never target the normal phone installation with that command.
