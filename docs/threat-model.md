# NULL initial threat model (Milestone 0)

## Assets, actors, and boundaries

Future assets are vault contents and metadata, master/recovery material, derived keys, device session credentials, backups, imports, and application signing keys. The owner controls trusted personal devices and a development/production cloud account. Other devices, the network, cloud storage, imported files, clipboard consumers, and autofill targets cross trust boundaries.

Consider stolen device storage, unauthorized network clients, compromised cloud storage/operators, malicious autofill destinations, untrusted imports, concurrent/offline devices, and interrupted writes. Cloud attackers may observe sizes, identifiers, traffic timing, and revisions, or deny service. Do not claim that encrypted contents hide these metadata or that a counter alone proves freshness.

The device OS, application binary, native dependency distribution, and unlocked runtime are trusted. A compromised OS, keylogger, malicious application build/update, or attacker controlling an unlocked process can obtain secrets. Remote session revocation cannot erase downloaded data or prevent offline access to material already available on that device. Dart/native memory cleanup has limits.

## What exists now

- The app has no credential input, vault creation, account, encryption format, import, or synchronization.
- Core loads libsodium and persists only the literal `NULL public foundation probe` in a dedicated SQLite file. It closes and reopens that database before reporting readiness. This unencrypted probe is not a vault or a format to extend into one.
- The Worker exposes only GET /health, reading a synthetic D1 marker. All other paths return 404, non-GET health requests return 405, and unavailable D1 returns a generic 503. No request bodies, database errors, secrets, or account data are returned or logged by application code.
- Local development binds to loopback. Wrangler uses a synthetic database ID; no real database or deployment is configured. Observability is disabled.
- The UI and native runners display NULL. Package/application identifiers are development placeholders pending release review.
- Preview Android APKs use development signing. They must not be presented as production releases.

## Required controls before later milestones

Milestone 1 must freeze versioned ciphertext, authenticated-context, password-change, authentication, and recovery contracts using established library operations. Review those documents before implementation, then write tests first. Account recovery must cover new-device server access as well as local vault-key recovery.

Local vault work must encrypt secret fields and sensitive metadata before persistence, keep plaintext search in unlocked memory, avoid plaintext in SQLite/WAL/temp files, and implement lock/error behavior. The foundation probe database must remain separate or be removed; it must never become a plaintext vault.

Sync requires local record/outbox transactions, server-side conditional mutations, idempotency, stable paginated cursors committed with applied records, deterministic conflict identities, and tombstone/generation handling. Test interrupted operations, edit-in-flight races, folder deletion, server restoration, and offline credential changes.

Biometrics must authorize a Keystore-protected operation, with invalidation and master-password fallback. Autofill must verify exact normalized hosts and app signing identity and use the authenticated platform response flow. Clipboard clearing must preserve newer contents and acknowledge history limits. Android screenshot blocking begins before any actual secrets are displayed.

Backups must restore independently after integrity/version validation. CSV imports stay local with previews and duplicate/error reporting; source CSVs remain sensitive. Sessions require expiry, revocation, authorization, and enforced rate limits. Initial registration must atomically consume the setup token.

## Release gates and evidence limits

Tests of library loading and a synthetic database establish native interoperability only. They do not assess cipher security, authenticate users, implement a secure vault, establish deployed Worker performance, or replace independent review.

Use fake vault data until independent crypto/sync/autofill review is completed and backup restoration passes. Tooling's upstream lockfile warnings are tracked in milestone-0.md. Protect the dependency/build/update supply chain and signing credentials before release.

Milestone 0 remote CI and deployed Worker/D1 acceptance remain blocked until a remote repository and authorized development cloud account exist. Local WSL Ubuntu 26.04 checks do not establish Ubuntu 24.04 CI compatibility. Record actual outcomes in milestone-0-results.md.
