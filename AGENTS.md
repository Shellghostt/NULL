# NULL project rules

Read docs/architecture.md, docs/toolchains.md and docs/threat-model.md before implementation. Keep changes focused and use PRs. The owner authorized public source, MIT licensing, current-file cleanup, versioned preview downloads and merging the release-preparation PR after checks. Retain Git history; remove merged branches so only main remains. The owner now authorizes the final 1.0.0 launch and reports the human audit complete. Finish technical validation, publish the normal release, merge its PR after checks and remove the release branch. Keep audit provenance owner-confirmed; do not invent an audit report.

## Environment and commands

On this Windows machine, source D:\PROJECTS\Null\scripts\dev-env.ps1 first. Downloads/caches belong on D:. Do not change global PATH or unrelated SDK/user state. Reuse approved pinned tools; ask before dependency/version additions outside docs/toolchains.md and committed manifests.

Core: dart pub get --enforce-lockfile, dart run build_runner build, dart analyze, dart test from packages/core. App: flutter pub get --enforce-lockfile, flutter analyze, flutter test; native desktop integration and release builds from app. Server: npm ci, cargo fmt --check, cargo clippy --locked --target wasm32-unknown-unknown -- -D warnings, npm run build, npm test from server.

## Data and platform safety

Never use real passwords, recovery material, tokens, signing keys or secrets in source, tests, logs or screenshots. Never seed, copy, clear or uninstall a working vault for validation. Never run Flutter drive against dev.shellghost.null_vault or dev.shellghost.null_vault.release: cleanup may uninstall its data.

Android integration uses scripts/test-android-integration.ps1 with the isolated NULL_M6_FIXTURE=true / dev.shellghost.null_vault.m6test identity. Performance uses scripts/test-android-performance.ps1 with NULL_M7_FIXTURE=true / dev.shellghost.null_vault.m7test. Verify exact APK identity before installing and retain --keep-app-running. These stable fixture namespaces preserve existing device setup. Do not change the owner's selected autofill provider. Store aggregate performance output locally only.

Use the authorized physical phone. Minimum-OS emulator acceptance remains deferred; the manual CI android_emulator input retains it. If only the GitHub emulator check remains, stop the local watcher without cancelling the remote job and let the owner report the result.

Signing files stay outside Git under D:\Developer\NULL\private\android-release, with a protected local duplicate in android-release-backup. Never regenerate the pinned identity or print/decrypt its values into output. Only packaging/android-release.json is public. Use the protected build helper; independent recovery acceptance is pending. The private owner-setup dialog must not be recorded or run with real grants during tests.

## Security and scope

Use established crypto libraries and documented contracts; no custom primitives/auth protocols. Write crypto/sync tests before behavior changes. No SQL/body/credential logging, exception detail shown to users or application telemetry. Preserve encrypted pending edits on failures. Memory-only sync sessions clear on lock/exit; do not add persistent credential-store libraries.

Workers Free and D1 Free only. Never upgrade subscriptions, enable paid features or raise CPU allowances as a fallback. Keep requests, chunks, pages, staging and rate-limit writes bounded; measure deployed resource use.

Use the project security-review skill for relevant changes; it does not replace independent review. Use vault-ui for interface changes. Preserve approved phone widgets, no yellow phone accents, desktop layout, accessible sizing, secret masking and lock behavior.

Keep private validation evidence under ignored .local/. Public documentation describes current features and actual limitations. Never describe unrun/failed checks as passing. PyPI remains deferred until a legitimate Python companion exists; do not reserve a placeholder.