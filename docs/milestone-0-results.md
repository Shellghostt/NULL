# Milestone 0 validation

Status: foundation implemented; platform and external acceptance checks are still in progress. Do not advance to Milestone 1.

## Implemented

- NULL shell for Android, Windows, and Linux, with no credential input or password storage.
- Plain Dart core loads libsodium and closes/reopens a Drift/SQLite database containing a public marker.
- Rust Worker GET /health reads a migrated synthetic D1 database. Unknown APIs, health mutations, and unavailable storage fail without returning database errors.
- Pinned toolchains/lockfiles, project rules, initial threat model, security-review skill, and platform CI with native runtime checks.
- Separate Windows/Linux SDKs and caches on D:. Generated app artifacts, local databases, signing material, and credentials are ignored.

## Verified locally so far

| Check | Actual result |
| --- | --- |
| Core analysis | No issues found |
| Core native persistence test (Windows) | 1 passed |
| App analysis | No issues found |
| App widget tests | 2 passed |
| Windows packaged native integration test | 1 passed; Setup ready |
| Windows release bundle | Built successfully; includes libsodium.dll and sqlite3.dll |
| Rust format / Clippy | Pass, with warnings denied |
| Worker release WebAssembly build | Pass |
| Worker/D1 integration tests | 4 passed, 0 failed |
| Skill validation / CI YAML parse / JavaScript syntax | Pass |
| Staged private-key/token-pattern and credential-file checks | No matching credentials or generated databases staged |
| Android debug APK | Build running |
| Linux core/app/native integration and release build | Running in isolated WSL Ubuntu 26.04 snapshot |
| Hosted Windows / Ubuntu 24.04 / Android CI | Pending GitHub upload and execution |
| Deployed development Worker/D1 | Blocked: no authorized cloud development resource/configuration |

Representative completed test output:

```text
Core:    00:00 +1: All tests passed!
Widgets: 00:00 +2: All tests passed!
Windows: 00:01 +1: All tests passed!
Worker:  # tests 4
         # pass 4
         # fail 0
```

The first Worker integration run passed all four assertions but failed teardown on a Windows file lock. Cleanup now terminates the owned process trees, verifies its generated temp path, and retries deletion; the final test run passes. The Worker build no longer strips metadata before wasm-bindgen, avoiding a feature-detection warning.

## Security review

Reviewed using .agents/skills/security-review/SKILL.md against the implemented foundation and initial threat model. No vault, crypto protocol, recovery, sign-in, or sync is implemented or claimed secure. Storage holds only the documented public probe. The app has no secret input, UI errors omit exception contents, and the Worker never reads request bodies or echoes database errors. The local database ID is synthetic and remote deployment is not configured.

No blocking finding was identified in the implemented foundation. Remaining release controls, including encrypted persistence, lock/key lifecycle, biometric enforcement, authenticated autofill, recovery, sync correctness, and independent security review, are deferred to their planned milestones. Tests of native interoperability are not a security certification. Upstream build-tool lockfile warnings remain documented in milestone-0.md.

## Try the preview and review

Follow [setup.md](setup.md) to run `flutter run -d windows`, build/install the debug Android APK, or start the loopback-only Worker. The app should show NULL, Setup ready, and the notice that password storage is unavailable. Do not enter real credentials anywhere in development tools or fixtures.

The owner authorized GitHub upload; the repository will be private at Shellghostt/NULL. CI results will be recorded after the initial push. Cloudflare deployment remains separately gated. Milestone 0 cannot be marked fully accepted while its required external check remains blocked.
