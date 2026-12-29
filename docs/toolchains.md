# Pinned toolchains

Use committed lockfiles. Do not substitute incompatible versions or dependency overrides. Install/download tools from their official sources; the existing developer machine stores SDKs/caches on D: through `scripts/dev-env.ps1`.

| Tool | Version |
| --- | --- |
| Flutter | 3.50.4, revision `fd84ba6db81a704a5cc59ea539c3ecc244c930b3` |
| Dart | 3.14.4, bundled with Flutter |
| Rust | 1.100.1 with wasm32-unknown-unknown, rustfmt and clippy |
| Node / npm | 22.22.3 / 10.9.8 |
| JDK | Temurin 17.0.21+9 |
| Android SDK / build-tools | API 36 / 36.0.0 |
| Android NDK / CMake | 28.2.13676358 / 3.22.1 |
| Android command-line tools / platform-tools | 24.0 / 37.0.1 |
| Gradle / Android Gradle Plugin / Kotlin | 9.5.0 / 9.3.1 / 2.4.20 |
| GNU Make | 4.4.1 |
| Visual Studio Build Tools | 2022, 17.14.47 |
| worker-build / worker crate | 0.9.0 / 0.9.0 |
| Wrangler | 4.177.0 |
| Inno Setup / appimagetool | 7.1.1 / 1.9.1; hashes in packaging/toolchain.json |

Exact Dart dependencies are in `app/pubspec.yaml`, `packages/core/pubspec.yaml` and their lockfiles. Rust/JavaScript dependencies are pinned under `server/`. The selected test package 1.32.0 matches Flutter's test_api pin; do not force newer test_api through overrides.

Linux builds need clang, CMake, Ninja, pkg-config, GTK 3 development headers and Xvfb for headless validation. Keep Linux and Windows SDK/package build caches separate. See [setup](setup.md).

Upstream `worker-build` lockfile warnings include yanked serde/serde_core/serde_derive 1.0.229 and pin-project-lite 0.2.17 tooling releases. These warnings alone are not a vulnerability finding; review the resolved tool supply chain before final release.

Official sources: [Flutter archive](https://docs.flutter.dev/install/archive), [Dart packages](https://pub.dev), [Rust releases](https://github.com/rust-lang/rust/releases), [Worker](https://crates.io/crates/worker), [Wrangler](https://www.npmjs.com/package/wrangler), [Android SDK](https://developer.android.com/tools), [Windows toolchain](https://docs.flutter.dev/platform-integration/windows/setup).
