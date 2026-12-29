# Architecture

NULL is a local-first personal vault with optional single-owner sync. Current features are described in the [user guide](user-guide.md); supported targets and unresolved release gates are in [release status](release.md).

| Directory | Responsibility |
| --- | --- |
| `app/` | Flutter interface, Android biometric/autofill integrations and native desktop runners |
| `packages/core/` | Vault models, established-library crypto adapters, encrypted SQLite storage, backups/imports and durable sync |
| `server/` | Rust Cloudflare Worker, D1 schema migrations and bounded API tests |
| `design/` | Current branding and interface references |
| `packaging/` | Android public signing pin and desktop packaging definitions |
| `scripts/` | Build, packaging and isolated validation tools |

Encryption uses the documented Argon2id and XChaCha20-Poly1305 library constructions. Sensitive record metadata is encrypted; opaque IDs, ciphertext sizes, revisions and traffic metadata remain exposed. Search/decrypted caches exist only while unlocked. Managed-memory erasure is limited.

SQLite commits each encrypted local mutation with its outbox. Sync uses conditional writes, idempotent receipts, retained tombstones, stable pagination and bounded chunks. Conflicts preserve versions for explicit review. Quota/network failures retain local pending edits. Sync sessions are memory-only and clear on lock/exit.

The server runs on Workers Free/D1 Free only. No paid fallback, custom primitives or custom authentication protocols are permitted. Recovery and credential replacement must preserve records and pending edits. Revocation cannot erase offline copies. The owner confirmed the launch human audit complete; future security-sensitive changes still need review.

Contracts: [cryptography](crypto-v1.md), [authentication](auth-v1.md), [storage](local-vault-v1.md), [sync](sync-v1.md), [Android integration](android-v1.md), [threat model](threat-model.md).
