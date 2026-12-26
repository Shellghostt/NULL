# NULL: offline-first personal password manager

## Summary and working rules

Build NULL for Android, Windows, and Linux using Flutter, with encrypted local storage and optional cloud sync through a Rust Cloudflare Worker and D1. The displayed application name is **NULL**; use `null_vault` for Dart package identifiers because `null` is a language keyword. Reverse-domain package IDs must be confirmed before release signing.

Version 1 includes logins, secure notes, API keys, SSH key text, nested folders, favourites, tags, search, password generation, TOTP, Android autofill, biometric unlock, CSV import, and encrypted backups. Desktop browser integration and passkeys are deferred. Do not automate third-party login pages or store their session cookies.

Use synthetic vault data throughout development. Real deployment and signing credentials must remain outside source control and must never appear in logs, screenshots, or test fixtures.

Work one milestone at a time:

1. Before Milestone 0 implementation, report tasks, verified exact dependency/toolchain versions, sources, and remaining blockers. Wait for approval. Saving this approved plan and its prerequisite report is permitted before that gate.
2. Approval covers the listed dependencies and versions. Ask before adding or changing dependencies outside that approval.
3. Write crypto and sync tests before their implementation.
4. After each milestone, run relevant checks, report actual output, explain how to try the deliverable, and publish a dedicated milestone branch and GitHub PR against main for review. Never commit directly to main or merge a PR without explicit user approval. Release publication needs separate authorization.
5. Report failed or unavailable checks explicitly. Never treat an unrun platform check as passing. Do not mark a milestone complete while its required checks remain blocked.

## Architecture and security requirements

### Application and tooling

- Flutter stable, Riverpod, go_router, Drift, and the maintained Dart `sodium` binding.
- Choose and pin compatible versions during Milestone 0; commit application/server lockfiles and pin CI toolchains and action revisions.
- Use native integration for Android AutofillService and biometric-protected Keystore operations.
- Use OS secret stores for device credentials; Linux requires a working Secret Service provider. If unavailable, disable persistent device credentials and explain the requirement. Never silently fall back to plaintext storage.
- Owner override for Milestone 5: use memory-only sync sessions on every OS. Do not add secret-store packages or native libraries. Sign in again after locking; persistent device credentials remain deferred.
- Keep business logic independent of Flutter. Crypto may use Dart FFI and native libsodium.
- Introduce dependencies only when their milestone needs them; record later candidates separately from installed dependencies.

Repository layout:

```text
app/             Flutter application and native integrations
packages/core/   vault models, crypto adapters, sync logic
server/          Rust Worker, D1 migrations, server tests
design/          approved mockups and design tokens
docs/            plan, threat model, formats, setup and release guides
.agents/skills/  project-specific skills
```

### Vault protection

- Use established library implementations and documented constructions. Do not invent cryptographic primitives or authentication protocols.
- Use Argon2id for password-based key derivation, initially targeting 64 MiB and three passes. Store algorithm identifiers and parameters; validate them before allocating resources and benchmark supported devices.
- Generate a random vault key and protect it with password-derived wrapping material. Use separate, domain-separated material for authentication.
- Use XChaCha20-Poly1305 authenticated encryption for records, with library-generated nonces and versioned formats. Bind record identity, record type, vault identity, and format version as authenticated context.
- Encrypt secret fields and sensitive metadata, including titles, folder names, tags, favourites, and website associations. Document exposed identifiers, sizes, revisions, and traffic metadata.
- Store encrypted payloads in SQLite. Keep decrypted search indexes in memory while unlocked. Prevent plaintext secrets entering journals, temporary files, diagnostics, or analytics.
- Clear accessible key material and decrypted caches on lock as far as Dart/native APIs permit. Document memory-erasure limitations.

Before implementing crypto, document and review encrypted formats, key lifecycle, authentication flow, and recovery flow. Persist version identifiers so later format migrations are explicit. Independent security review remains a release gate.

### Account, recovery, and device lifecycle

- Local vault creation and use require no server account.
- Sync enrolment requires an owner setup token. The server atomically consumes it and closes registration.
- The server receives encrypted vault contents plus necessary authentication and sync metadata, over TLS. It must never receive a plaintext master password, vault key, or recovery key.
- Use revocable per-device sessions, expiry, sign-out, server-enforced rate limits, and redacted request logging.
- Recovery must support local backup restoration and restoration of sync access on a new device. Define an established authentication mechanism for this before implementing recovery endpoints.
- Recovery and master-password changes must update required key envelopes and authentication state atomically, revoke existing sessions, and preserve vault contents.
- Offline devices retain downloaded data; remote revocation cannot erase it. Require reauthentication before further sync after credential changes. The credential-change reconciliation flow must preserve pending edits.
- Losing both the master password and recovery material makes recovery impossible; explain this during setup.

### Unlock and autofill

- Lock after five minutes of inactivity, on OS session lock/suspend where supported, and when Android backgrounds the application.
- Biometric unlock is optional and authorizes a Keystore-protected operation. Handle enrollment changes, invalidated keys, and master-password fallback.
- Autofill uses Android's authenticated response flow. Account for lifecycle transitions so background locking does not break the unlock-and-fill sequence.
- Match normalized exact website hosts; require explicit user-approved associations for additional hosts.
- Verify application identity using package and signing identity, with verified website associations where available. Refuse automatic fill when identity cannot be established.
- Block Android vault screenshots. Mark clipboard contents sensitive and clear them after 30 seconds only if they still contain the copied value. Document desktop clipboard-history limitations.

## Sync, backup, and interface contracts

### Sync behavior

- Save each local record change and its outbox operation in one database transaction.
- Use opaque record IDs, server revisions, tombstones, a monotonically increasing change sequence, and unique operation IDs.
- Apply revision checks and accepted mutations atomically on the server.
- Make retries idempotent, including conflict-copy creation.
- Pull stable, paginated change batches. Persist applied changes and the new cursor together.
- Preserve both versions of concurrent edits; show conflicts clearly and require explicit resolution.
- Preserve edits made during an in-flight sync.
- Move children of deleted folders to the root without losing records; prevent folder cycles.
- Retain tombstones in v1. Any restored/replaced server database changes its sync generation and requires full reconciliation. Document the generation-change step in the restore runbook.
- Warn on sequence regression and reject invalid encrypted records. These checks do not establish complete protection against a malicious server replaying history.

API responsibilities:

- Owner registration and KDF/configuration discovery.
- Session creation, revocation, and device listing.
- Paginated change retrieval and idempotent conditional mutations.
- Credential changes and recovery completion.

Freeze versioned request/response contracts before server implementation. Include bounded request sizes, pagination, authorization, retryable errors, and obsolete-client handling. KDF discovery and authentication errors must avoid unnecessary account disclosure.

### Backups and imports

- Provide encrypted backup export and restore before implementing cloud sync.
- Backups are independently restorable using explicitly documented backup credentials or recovery material.
- Validate format versions and integrity before modifying the destination vault. Restore into an empty vault in v1.
- Import Chrome and Bitwarden CSV locally, with preview, duplicate reporting, and explicit confirmation.
- Never log imported values or create application-managed plaintext copies. Explain that source CSV files remain sensitive.

## Design and skills

Use Hallmark for phone and desktop mockups, then port approved tokens into Flutter. Skip website-only marketing sections. Inspect external skills before installation; use `frontend-design` from `anthropics/skills` only as supplementary guidance, pinned to a reviewed revision.

Use skill-creator to create a project `security-review` skill for milestone checks. Create `vault-ui` only after the design tokens are approved. A generated review skill supplements human review.

Create AGENTS.md with build/test commands, repository layout, milestone stop rules, dependency approval rules, and the no-custom-crypto/no-secret-logging requirements.

Design light and dark themes, bundled fonts, readable monospace secrets, compact rows, desktop three-pane navigation, accessible phone navigation, keyboard shortcuts (Ctrl+K search, Ctrl+N new item, Ctrl+L lock), reduced motion, and clear locked/offline/error/conflict states. Motion responds to user actions and lasts 150-200 ms.

## Milestones

| Milestone | Deliverable and acceptance |
| --- | --- |
| 0 - Foundation | Initial threat model, approved versions, skills, AGENTS.md, CI, empty app, and native dependency smoke tests. Android, Windows, and Linux builds pass; deployed Worker/D1 smoke test confirms feasibility without vault data. |
| 1 - Contracts and crypto | Reviewed format/authentication/recovery documents and tested library adapters. Cover known vectors, wrong credentials, tampering, malformed input, version rejection, password changes, and recovery. |
| 2 - Design and local vault | Approve mockups before screen implementation. Build offline CRUD, folders, tags, favourites, search, locking, and encrypted persistence. Verify restart and interrupted-save behavior. Approve app screenshots in light/dark and phone/desktop sizes. |
| 3 - Backup and data tools | Encrypted backup/restore, CSV preview/import, generator, and TOTP. Verify RFC 6238 vectors and restoration into an empty app. |
| 4 - Sync server | Registration, sessions, rate limits, devices, conditional writes, pagination, recovery, and credential changes. Run deployed integration checks and measure free-tier resource usage. |
| 5 - App sync | Durable outbox, retries, conflicts, device management, and reconciliation. Two devices edit offline and reconnect without losing accepted edits. |
| 6 - Android integration | Biometric unlock and authenticated autofill. Test Chrome and a test app, identity mismatches, cancellation, process death, and key invalidation. |
| 7 - Hardening | Accessibility, security review, migration checks, real-device performance, packaging rehearsal, and setup/backup documentation. |
| 8 - Release | Signed Android APK and Windows installer, Linux AppImage, checksums, release instructions, successful backup restoration, and independent security review findings addressed. |

## Validation and release defaults

Current user override: routine PR CI builds Android and uses the authorized physical phone for runtime validation. The GitHub Android 10 emulator run is deferred and available through manual workflow dispatch (`android_emulator=true`). Keep minimum-OS emulator validation recorded as deferred until actually run; complete supported-platform validation before release.

- Support Android 10+, Windows 11 x64, and Ubuntu 24.04 LTS x64 initially; expand only after CI and manual validation.
- Test sync interruption, repeated retries, concurrent first registration, stale revisions, deletion conflicts, expired sessions, server restoration, and offline credential changes.
- Test locked-state behavior, secret redaction, unavailable OS stores, malformed backups/imports, and supported database upgrades.
- On a named physical mid-range Android device, profile 1,000 synthetic items. Target at least 95% of steady-state scrolling frames within 16.7 ms; report missed frames and interaction latency separately.
- Run KDF work outside the UI isolate, build lists lazily, and avoid retaining decrypted detail views after lock.
- Use separate development and production cloud resources. Document quotas, backup procedures, schema migration, and recovery from failed deployment. Confirm the current limits from official sources rather than assuming free-tier feasibility.
- NULL must run on free tiers only. Do not solve capacity issues by upgrading
  Workers/D1 or enabling paid features. Use bounded chunk transport for large
  encrypted records, conservative admission/storage budgets, and retry/backoff
  without discarding pending edits. Validate actual deployed CPU and quotas.
- Keep telemetry off in v1.
- Use only fake vault data until independent crypto, sync, and autofill review is complete and backup restoration has passed.

## Official references

Verify current versions and requirements during each relevant milestone:

- Flutter SDK archive: https://docs.flutter.dev/install/archive
- Dart sodium binding: https://pub.dev/packages/sodium
- Deprecated sodium_libs notice: https://pub.dev/documentation/sodium_libs/latest/
- Android biometric guidance: https://developer.android.com/identity/sign-in/biometric-auth
- Android autofill service guidance: https://developer.android.com/identity/autofill/autofill-services
- Cloudflare Workers limits: https://developers.cloudflare.com/workers/platform/limits/
- Cloudflare D1 limits: https://developers.cloudflare.com/d1/platform/limits/
