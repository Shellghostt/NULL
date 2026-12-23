# NULL project rules

Read docs/plan.md and docs/milestone-0.md before implementation. Work on the approved milestone only; report checks, commit, and stop for user review. Do not push, create remote resources, or publish releases without authorization.

Current user steering: Milestone 1 PR #1 is open and unmerged, with all four routine CI jobs passed on 20cd190 and Cloudflare smoke checks passed. The user authorized starting Milestone 2 now. Use milestone/2-local-vault for its work. Every new milestone requires a separate branch and PR; dependent milestones may use stacked PRs until their prerequisite merges, then retarget main. Never commit directly to main or merge without explicit user approval. Keep updates brief and continue useful work while CI runs. Do not describe pending or failed checks as passed.

Latest validation preference: use the user's authorized phone for Android runtime tests. Defer the GitHub Android emulator run until later. Routine PR CI builds Android without starting an emulator; manual workflow_dispatch with android_emulator=true retains that check. Android 10 emulator acceptance remains deferred, not passed. Cloudflare foundation checks passed and temporary resources were removed.

## Layout and commands

- app/: Flutter shell and Android/Windows/Linux runners.
- packages/core/: Flutter-independent Dart models, native library adapters, and later vault/sync logic.
- server/: Rust Worker, D1 migrations, Node built-in integration tests.
- docs/: plan, threat model, setup, milestone evidence.
- design/: mockups and tokens when design work is approved.

On this Windows machine, source `. ./scripts/dev-env.ps1` first. New SDK downloads, caches, and temporary files belong on D:. Do not modify global PATH or move unrelated Android user state.

Core: `dart pub get`, `dart run build_runner build`, `dart analyze`, `dart test` from packages/core.
App: `flutter pub get`, `flutter analyze`, `flutter test`, `flutter test integration_test -d windows`, `flutter build windows --release`, `flutter build apk --debug --target-platform android-arm64` from app. Android structured crypto check: `flutter drive --driver=test_driver/crypto_driver.dart --target=integration_test/crypto_test.dart -d <device>`. Redact local debug endpoints in captured CLI output.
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
