# NULL: Milestone 0 preparation

The displayed app name is **NULL**. Use `null_vault` for Dart package names.
The revised build plan is in [plan.md](plan.md).

## Task list after version approval

1. Initialize a local Git repository and add ignore rules before introducing build output.
2. Add AGENTS.md, initial threat model, pinned toolchains, and documented build commands.
3. Install the reviewed frontend-design skill at revision `41bbe19d1a1a7eaab5e7bb9050a417e5c6cffc8f`; create the project security-review skill. Defer vault-ui until mockup approval.
4. Scaffold Android, Windows, and Linux targets with the visible name NULL; keep the app an empty shell.
5. Add native libsodium loading and SQLite persistence smoke checks using synthetic data only. Do not implement vault crypto or sync yet.
6. Scaffold the Rust Worker/D1 health check and a local integration check.
7. Add CI for Android, Windows, Linux, core checks, and Worker validation. Pin third-party actions to reviewed commit SHAs.
8. Run available checks; provide real output and instructions. A deployed Worker/D1 check needs an authorized Cloudflare development account. Remote CI needs a repository remote. Keep these checks blocked until available.
9. Commit passing Milestone 0 work and stop for review. Do not claim completion with required checks blocked.

## Version selection

The following versions were verified against official release or package metadata. Flutter dependency resolution passed in a scratch project on D: with 118 packages downloaded, including all listed Dart dependencies together with flutter_test. Native builds must still confirm runtime compatibility; successful resolution is not a build or security test.

| Component | Selected version | Use |
| --- | --- | --- |
| Flutter | 3.50.4, revision fd84ba6db81a704a5cc59ea539c3ecc244c930b3 | App toolchain |
| Dart | 3.14.4, bundled with Flutter | Core and app |
| Rust | 1.100.1 | Worker toolchain |
| Node.js | 22.22.3, already installed | Worker tooling |
| npm | 10.9.8, already installed | Worker tooling |
| JDK | Temurin 17.0.21+9, already installed on D: | Android builds |
| Android SDK platform | android-36 | Compile and target SDK |
| Android build-tools | 36.0.0 | Android builds |
| Android NDK | 28.2.13676358 | Flutter/native builds |
| Android CMake | 3.22.1 | Native build support |
| Android command-line tools | 24.0 | SDK management; previous 12.0 preserved |
| Android CLI | 1.1.17205650 | Current SDK manager replacement |
| Android platform-tools | 37.0.1, already installed | adb |
| GNU Make | 4.4.1 | sodium Android builds on Windows |
| Windows CMake / Ninja | 3.31.6-msvc6 / 1.12.1 | Bundled with Microsoft C++ Build Tools |
| Wrangler | 4.177.0 | Worker tooling |
| worker / worker-build | 0.9.0 / 0.9.0 | Rust Worker |
| sodium | 4.1.5+3 | Milestone 0 native smoke check |
| flutter_lints | 6.0.0 | App checks |
| test | 1.32.0 | Core checks; matches Flutter's pinned test_api |
| flutter_riverpod | 3.5.0 | Introduce with stateful UI |
| go_router | 18.2.1 | Introduce with navigation |
| drift / drift_dev | 2.36.0 / 2.36.0 | Storage smoke check and local vault |
| build_runner | 2.17.2 | Drift generation |
| path_provider | 2.1.7 | App storage location |
| path | 1.9.1 | Storage paths |

Flutter's pinned Android template uses Gradle 9.5.0, Android Gradle Plugin 9.3.1, and Kotlin plugin 2.4.20. Set Android's minimum SDK to 29 for the plan's Android 10+ support policy. Template defaults are not proof of a successful build.

The initial dependency probe rejected test 1.34.0: it requires test_api 0.7.16, while this Flutter SDK pins test_api 0.7.14. Select test 1.32.0, which uses 0.7.14. Keep the SDK pin intact; do not add dependency overrides to force an incompatible combination.

The reproducible dependency probe and its resolved lockfile are under `D:\Developer\NULL\dependency-probe`. These are download/compatibility artifacts outside the application repository; they do not implement vault functionality.

Microsoft Visual Studio Build Tools 2022 is also required for Windows builds. The downloaded, Microsoft-signed bootstrapper has file version 17.14.38010.16. The complete offline layout identifies product version 17.14.47+38010.16 and passed Microsoft's VerifyLayout operation with no problems. An actual installation's resolved tool versions must still be recorded after installation; a verified layout is not an installed compiler.

The worker-build 0.9.0 installation uses its upstream Cargo.lock via `cargo install --locked`. Cargo reports that the upstream lockfile contains yanked serde/serde_core/serde_derive 1.0.229 and pin-project-lite 0.2.17 releases. This is a tooling dependency warning, not evidence by itself of a security vulnerability. Review the upstream lockfile before adopting the Worker build process for release artifacts; no dependency overrides were used during setup.

## Local prerequisites and D: storage

- Existing Android SDK: `D:\Android\Sdk`.
- Existing working JDK: `D:\Java\jdk-17.0.21+9`.
- Android CLI state/downloads: `D:\Android\user-home`; AVD location: `D:\Android\avd`. Existing Android user cache on C: was preserved.
- New toolchains/downloads: `D:\Developer\NULL`.
- Gradle cache: reuse `D:\Android\gradle-home`.
- Pub, Cargo, Rustup, npm, and temporary build/download paths: under `D:\Developer\NULL`.
- Existing Git and Node installations on C: are reused, not duplicated.
- Microsoft installers may require system-managed files on C: even when their layout, component cache, and main installation use D:.

From the repository root, load process-local tool paths with:

```powershell
. .\scripts\dev-env.ps1
flutter --version
rustc --version
java -version
flutter doctor -v
```

This script does not modify global environment variables. Tool downloads and installation status must be checked before claiming readiness.

Microsoft C++ Build Tools requires an administrator session. After its offline layout has downloaded, open PowerShell as Administrator and run:

```powershell
& 'D:\PROJECTS\Null\scripts\install-windows-build-tools.ps1'
```

The installer uses the downloaded layout, targets D: for its main installation, shared components, and package cache, and does not restart Windows automatically. Microsoft may still install system-managed components on C:.

## Completed prerequisite checks

- Flutter 3.50.4 / Dart 3.14.4 extracted on D: after official SHA256 verification; version command passes.
- Flutter Android and Windows platform artifact precache command passes. Tool analytics disabled.
- Rust 1.100.1, Cargo 1.100.1, rustfmt, clippy, and wasm32-unknown-unknown installed under D: after rustup installer checksum verification.
- Wrangler 4.177.0 and GNU Make 4.4.1 version commands pass.
- Gradle 9.5.0 extracted under `D:\Android\gradle` after official SHA256 verification; runs with the existing D: JDK.
- Pinned Dart dependencies resolve and download successfully. Rust Worker dependencies also resolve and fetch into the D: Cargo cache.
- worker-build 0.9.0 compiled successfully against the installed Windows toolchain and is installed under `D:\Developer\NULL\cargo\bin`, together with worker-codegen. Its version command passes.
- Reviewed frontend-design skill installed project-locally at the recorded revision; skill validator passes. It is available on the next turn.
- Both PowerShell setup scripts pass syntax validation. The environment script was exercised against the installed tools.
- C++ offline layout download and verification pass. Installation requires an administrator session.
- Microsoft C++ Build Tools 2022 17.14.47 installation subsequently completed at `D:\Developer\NULL\vs-buildtools`. Flutter recognizes its Windows SDK and compiler installation.

- Android SDK 36, build-tools 36.0.0, NDK 28.2.13676358, CMake 3.22.1, and command-line tools 24.0 installed. Flutter doctor reports the Android toolchain ready and SDK licenses accepted.
- The new command-line tools delegate SDK management to Android CLI. Prefer `android --no-metrics --sdk=D:\Android\Sdk sdk list` over invoking the deprecated sdkmanager wrapper directly. Android CLI binaries and embedded bundles have been relocated to the D: Android user home; no unrelated Android user cache was moved.
- Dart and Worker dependency fetches also pass in offline mode, using the downloaded caches and scratch lockfiles.

The final `flutter doctor -v` check reports **No issues found**, with both Android and Visual Studio toolchains passing. Full output is saved at `D:\Developer\NULL\logs\flutter-doctor.txt`.

These are prerequisite checks, not application tests or successful app builds. Milestone 0 itself is not complete: app/server scaffolding, native smoke tests, CI, deployed checks, and the milestone commit remain outstanding.

## Milestone 0 additions within the approved toolchains

The app shell uses Flutter base widgets rather than adding the template's separate material_ui dependency. Flutter's SDK-bundled integration_test package provides packaged runtime smoke checks. Riverpod and go_router remain deferred until stateful UI/navigation is needed.

CI actions were verified against their published release metadata and pinned by full commit SHA: checkout v7.0.1, setup-node v7.2.0, setup-java v6.3.0, upload-artifact v7.0.2, and flutter-action v2.24.0. Their exact pins are in .github/workflows/ci.yml. worker-build selected wasm-bindgen 0.2.130, wasm-opt 133, and esbuild 0.28.2 during the local build. These are build-tool transitive downloads, not new application APIs.

Supplementary Linux checks use Flutter 3.50.4 in the existing Ubuntu 26.04 WSL distribution (VHD on D:) with separate D: SDK, cache, and source snapshot paths. This does not replace the Ubuntu 24.04 CI gate.

## Sources

- Flutter releases: https://storage.googleapis.com/flutter_infra_release/releases/releases_windows.json
- Dart packages: https://pub.dev/api/packages/ (queried for each package above)
- Rust release: https://github.com/rust-lang/rust/releases/tag/1.100.1
- Rust Worker packages: https://crates.io/crates/worker and https://crates.io/crates/worker-build
- Wrangler: https://registry.npmjs.org/wrangler/4.177.0
- Flutter Android defaults: https://github.com/flutter/flutter/blob/fd84ba6db81a704a5cc59ea539c3ecc244c930b3/packages/flutter_tools/lib/src/android/gradle_utils.dart
- Windows setup: https://docs.flutter.dev/platform-integration/windows/setup
- Microsoft installer parameters: https://learn.microsoft.com/en-us/visualstudio/install/use-command-line-parameters-to-install-visual-studio
- sodium native prerequisites: https://pub.dev/packages/sodium
