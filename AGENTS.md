# NULL project rules

Latest owner authorization: prepare public documentation and MIT licensing, make the GitHub repository public, merge M8 into main after required checks pass, and remove merged milestone branches so only main remains. This authorizes source publication/merge, not a production release or removal of release gates. The owner-setup helper is a private local administrator UI; never run it during recordings or emit its raw grant.

Read docs/plan.md and docs/milestone-0.md before implementation. Work on the approved milestone only; report checks, commit, and stop for user review. Do not push, create remote resources, or publish releases without authorization.

Current user steering: Milestones 1–7 were merged by the owner. Milestone 8 release preparation is authorized on milestone/8-release. Inno Setup 7.1.1 and appimagetool 1.9.1 are approved, subject to the free-only requirement; pins are in packaging/toolchain.json. The owner manually installed Inno Setup at C:\Program Files\Inno Setup 7 after automated installer execution was blocked. Compiler version/signature and tool download hashes were verified. Preview installer/AppImage builds exist locally; full release acceptance remains pending. The owner selected dev.shellghost.null_vault.release as the production Android package ID; keep debug/fixtures separate. The owner authorized automated signing setup. A production key and DPAPI-protected password exist outside the repo in D:\Developer\NULL\private\android-release, with an encrypted local backup in android-release-backup. Only the public certificate pin is tracked (packaging/android-release.json). Never regenerate/overwrite that identity or expose private values; use the automated build helper. Cross-machine recovery acceptance is still pending. The owner chose memory-only sync sessions; do not add secure-storage packages or OS credential-store libraries. Approved M4 direct dependencies: serde 1.0.230 and serde_json 1.0.157, already resolved in Cargo.lock. Every milestone requires its own branch and PR; the owner handles merges. Never commit directly to main. Keep updates brief and do not describe pending or failed checks as passed. Keep new milestone reports/evidence local (ignored .local/) rather than uploading them to GitHub; consolidate public documentation at full release. Publication requires explicit approval after release gates pass.

Latest validation preference: use the user's authorized phone for Android runtime tests. Milestone 5 phone sync validation subsequently passed. Defer the GitHub Android emulator run until later. Routine PR CI builds Android without starting an emulator; manual workflow_dispatch with android_emulator=true retains that check. Android 10 emulator acceptance remains deferred, not passed. Cloudflare foundation checks passed and temporary resources were removed.

Never run Flutter drive against the normal phone app: its cleanup can uninstall the app and delete its data. Phone integration runs must build with `--dart-define=NULL_M6_FIXTURE=true`, assert the APK application ID is exactly `dev.shellghost.null_vault.m6test` before installation, and use `--keep-app-running`. See docs/android-v1.md. Never seed, delete, or copy a normal app vault for testing. Disposable CI emulators are separate from the owner's phone.

Milestone 7 performance uses the separate `NULL_M7_FIXTURE=true` / `dev.shellghost.null_vault.m7test` profile APK through scripts/test-android-m7.ps1. Verify its identity before installation; retain --keep-app-running. Do not change the owner's normal vault or the M6 autofill provider. Benchmark outputs contain aggregate timings/counts only and stay in .local/.

If only the GitHub Android emulator check is still running, stop the local shell watcher without cancelling the remote job; the owner will report its result. Release planning includes the owner's request to register on PyPI after the project is finished. Determine a legitimate Python distribution/companion and name then; do not publish or reserve a placeholder package now.

The owner requires free tier only for NULL. Use Cloudflare Workers Free/D1 Free;
never upgrade a subscription, enable paid features, or raise CPU allowances as
a fallback. Keep requests, pages, uploads and rate-limit writes bounded, measure
actual deployed resource usage, and preserve encrypted pending edits on quotas.

## Layout and commands

- app/: Flutter shell and Android/Windows/Linux runners.
- packages/core/: Flutter-independent Dart models, native library adapters, and later vault/sync logic.
- server/: Rust Worker, D1 migrations, Node built-in integration tests.
- docs/: plan, threat model, setup, milestone evidence.
- design/: mockups and tokens when design work is approved.

On this Windows machine, source `. ./scripts/dev-env.ps1` first. New SDK downloads, caches, and temporary files belong on D:. Do not modify global PATH or move unrelated Android user state.

Core: `dart pub get`, `dart run build_runner build`, `dart analyze`, `dart test` from packages/core.
App: `flutter pub get`, `flutter analyze`, `flutter test`, `flutter test integration_test -d windows`, `flutter build windows --release`, `flutter build apk --debug --target-platform android-arm64` from app. Phone integration checks require the isolated APK procedure in docs/android-v1.md. Redact local debug endpoints in captured CLI output.
Server: `npm ci`, `cargo fmt --check`, `cargo clippy --locked --target wasm32-unknown-unknown -- -D warnings`, `npm run build`, `npm test` from server.
Local preview: `flutter run -d windows` from app; `npm run dev` from server after applying local migrations as described in docs/setup.md.

## Security and scope

- No custom cryptographic primitives or authentication protocols. Use established libraries and freeze reviewed contracts before Milestone 1 implementation.
- Crypto and sync tests precede their implementation. Milestone 0 checks only loading native libraries and persistence of a public synthetic marker.
- Never use real vault data in development. No real passwords, recovery material, tokens, signing keys, or secrets in source, fixtures, logs, screenshots, analytics, or commits.
- No SQL statement logging, request-body logging, or exception text rendered to users. No telemetry in the application.
- Ask before dependencies/version changes outside the approved version report. Introduce approved packages only when needed. Do not bypass SDK constraints with dependency overrides.
- Use project security-review skill at the end of each milestone; its review is not an independent security audit.
- Use Hallmark and the reviewed frontend-design skill for approved mockups in Milestone 2. Create vault-ui only after design token approval. Keep Milestone 0 visually plain.
- Keep cloud/CI checks marked blocked when no authorized development account/remote exists. Never claim remote CI, Linux, or deployed checks passed from local Windows results.
- Never commit generated signing keys or app databases. Android debug APKs are previews, not releases.
