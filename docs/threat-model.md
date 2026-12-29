# NULL threat model

## Assets, actors, and boundaries

Future assets are vault contents and metadata, master/recovery material, derived keys, device session credentials, backups, imports, and application signing keys. The owner controls trusted personal devices and a development/production cloud account. Other devices, the network, cloud storage, imported files, clipboard consumers, and autofill targets cross trust boundaries.

Consider stolen device storage, unauthorized network clients, compromised cloud storage/operators, malicious autofill destinations, untrusted imports, concurrent/offline devices, and interrupted writes. Cloud attackers may observe sizes, identifiers, traffic timing, and revisions, or deny service. Do not claim that encrypted contents hide these metadata or that a counter alone proves freshness.

The device OS, application binary, native dependency distribution, and unlocked runtime are trusted. A compromised OS, keylogger, malicious application build/update, or attacker controlling an unlocked process can obtain secrets. Remote session revocation cannot erase downloaded data or prevent offline access to material already available on that device. Dart/native memory cleanup has limits.

## What exists now

- The app has local setup, recovery-key acknowledgement, password unlock, encrypted CRUD, folders/tags/favourites and memory-only search. It also has independently encrypted backups/fresh-vault restoration, local CSV preview/import, password generation and TOTP. The core implements [crypto-v1.md](crypto-v1.md). Optional application cloud sync uses memory-only sessions and the durable contract in [sync-v1.md](sync-v1.md). Android biometric unlock and authenticated autofill follow [android-v1.md](android-v1.md).
- Biometric unlock requires a per-use AndroidKeyStore CryptoObject operation; local enrollment files contain only authenticated ciphertext. Password fallback remains available. Autofill approvals pin package, signing identity and exact hosts inside encrypted payloads. Native website claims additionally require Digital Asset Links. The destination app/browser and Android receive the selected credentials after user selection; a malicious approved destination can retain them. Revoking a local approval cannot retract a previously delivered credential.
- [Local storage](local-vault-v1.md) encrypts titles, fields, folder links, tags and favourites before a SQLite transaction saves the envelope and local outbox together. Opaque IDs, types, ciphertext sizes, revisions and tombstone flags remain visible. Header generations reject stale local writers; this is not authenticated rollback protection.
- Lock disposes native key handles and drops decrypted caches, search, detail and editor state. Late unlock results cannot republish a session. Immutable Dart strings, IME/OS memory and clipboard history cannot be reliably erased. Android blocks screenshots before credential input. Desktop capture protection is not promised.
- Explicit copy controls and editor field copy/cut use sensitive Android clipboard metadata and conditional 30-second clearing, also attempted on lock. The OS can deny background clipboard access, and history/managers may retain copies. Master-password copy is disabled; paste is supported.
- Inactivity locks after five minutes. Android backgrounding locks through lifecycle/native notifications. Windows session-lock/suspend notifications and supported Linux screensaver/logind signals request a lock; unavailable desktop session notifications are disclosed in Settings. OS event behavior still needs manual desktop acceptance before release.
- The separate foundation check persists only the literal `NULL public foundation probe` in a dedicated SQLite file. It closes and reopens that database before reporting readiness. This unencrypted probe is not a vault or a format to extend into one.
- The Worker implements single-owner enrolment, derived-credential Basic authentication, expiring hashed Bearer sessions, device revocation, conditional encrypted mutations, immutable change history, retained tombstones, and credential/recovery replacement. SQL gates recheck authorization inside atomic D1 batches, including operation retries. Public health checks share the global admission budget. See [the server contract](../server/README.md) for wire formats, bounds and failure behavior. Request bodies, credentials and provider exceptions are never logged by application code; responses contain only the intended encrypted envelopes and necessary metadata.
- Local development binds to loopback. Wrangler uses a synthetic database ID; no real database or deployment is configured. Observability is disabled.
- The UI and native runners display NULL. The signed Android preview uses the approved `dev.shellghost.null_vault.release` identity; routine debug and test packages stay separate.
- Android signed previews use a locally protected pinned signing identity; routine CI APKs use development signing. Neither constitutes an accepted production release. See [release status](release.md).

## Required controls

Crypto/authentication contracts are in crypto-v1.md and [auth-v1.md](auth-v1.md). Server recovery endpoints restore account access separately from local vault-key recovery; the app recovery flow is described in sync-v1.md. Independent review is still required. Callers must clear input/plaintext buffers and dispose unlocked/recovery/authentication handles. KDF runs off the UI isolate with one in-flight request per core isolate, a fixed 64 MiB/3-operation profile, and bounded password length. No complete managed-memory erasure guarantee is made.

The foundation probe remains a separate synthetic-only test database. Native vault integration tests use newly created temporary synthetic databases, then remove them. SQL statements and exception details are never logged by application code.

Sync requires local record/outbox transactions, server-side conditional mutations, idempotency, stable paginated cursors committed with applied records, deterministic conflict identities, and tombstone/generation handling. Test interrupted operations, edit-in-flight races, folder deletion, server restoration, and offline credential changes.

Biometrics must authorize a Keystore-protected operation, with invalidation and master-password fallback. Autofill must verify exact normalized hosts and app signing identity and use the authenticated platform response flow. Clipboard clearing must preserve newer contents and acknowledge history limits. Android screenshot blocking begins before any actual secrets are displayed.

Backups must restore independently after integrity/version validation. CSV imports stay local with previews and duplicate/error reporting; source CSVs remain sensitive. Sessions require expiry, revocation, authorization, and enforced rate limits. Initial registration must atomically consume the setup token.

## Release gates and evidence limits

Tests of library loading and a synthetic database establish native interoperability only. They do not assess cipher security, authenticate users, implement a secure vault, establish deployed Worker performance, or replace independent review.

Use fake vault data for development and validation. The owner reports the launch human audit complete; its private report is not part of this repository. Tooling's upstream lockfile warnings are tracked in toolchains.md. Protect the dependency/build/update supply chain and signing credentials before release.

GitHub hosts the source; current commit/PR checks are the authoritative hosted result. The deployed Worker/D1 foundation smoke check passed on 2026-12-23; temporary synthetic resources were removed. This does not establish production capacity or independent security acceptance. Local WSL Ubuntu 26.04 checks supplement Ubuntu 24.04 CI. New validation evidence stays local until consolidated release documentation is accepted.
