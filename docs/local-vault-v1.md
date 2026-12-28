# Milestone 2 local storage contract

Separate `vault.sqlite` from the public foundation probe. Use Drift/SQLite with WAL and synchronous FULL. Persist only the v1 encrypted header, encrypted record envelopes, opaque identifiers, local revisions/deletion markers, and pending encrypted changes. Titles, usernames, passwords, note text, website associations, folder relationships, tags, and favourites remain inside authenticated encrypted payloads. Never create a plaintext FTS/search table, journal, temporary export, or diagnostic value.

Record plaintext JSON: `{v:1,title,fields,folderId,tags,favourite}`. Record ID/type come from the authenticated outer envelope. Fields are string pairs appropriate to login/note/API/SSH content; reject unknown payload versions, wrong types, unknown fields, excessive sizes, and invalid folder relationships. Items are immutable; decrypted search and folder indexes live only in the unlocked session. Search titles, usernames, websites, notes, and tags, excluding password/key values. Clearing the session cannot erase caller-retained Dart strings.

Each local mutation updates its encrypted record/tombstone and inserts an opaque-ID encrypted outbox entry in one transaction. Folder deletion moves direct children to root in the same transaction; descendants retain their remaining hierarchy. Reject cycles, missing parents, and changing the type of an existing ID. Outbox rows are local durability records, not a frozen server protocol. Sync serialization, acknowledgement, and conflict behavior remain later milestones.

An optimistic database generation is compared-and-incremented in the same write transaction. A stale second window locks and requires fresh unlock instead of overwriting another window's accepted edits. Unlock reads the generation and encrypted rows in one snapshot after KDF completion. Never reuse a tombstoned record identifier. The generation is a concurrency control, not proof against an attacker replaying an entire older database.

Prepare a new vault through the existing crypto API, confirm recovery material, then initialize the database with its encrypted header. Do not overwrite an existing header. Unlock derives off the UI isolate and authenticates all live records before publishing a session. Lock invalidates pending unlock attempts, disposes native keys, and clears the session cache. An encrypted write already committing during a lock may finish durably, but must never republish plaintext into the locked session. Close waits for writes and closes SQLite. Wrong credentials, malformed records, and database failures use generic errors.

Before Flutter vault screens: approve phone/desktop light/dark mockups, then create the vault-ui skill and port the approved tokens. The application layer must implement inactivity/background/OS locking, cancel late unlock results, block Android screenshots before accepting secrets, and clear detail/search state on lock. No biometric credential persistence, import/export, or network sync in this milestone. Use synthetic data only until release review gates are met.

Milestone 5 extends SQLite to schema 2; the existing encrypted header/records and
outbox are retained. See [sync-v1.md](sync-v1.md) for the durable operation,
checkpoint, shadow, inbox and encrypted credential-intent tables.

Schema creation and the supported schema-1 upgrade run in transactions including
the version marker. Interrupted upgrades roll back partial tables and preserve
pending encrypted edits. Unknown/future schema versions are refused rather than
silently downgraded; use a compatible client or a verified independent backup.

Normal payloads retain v1. Records requiring conflict/folder review use
`{v:2,title,fields,folderId,tags,favourite,review}` where review is
`{originalId,localDeleted,kind}` and kind is `versions` or `folderRepair`.
Review annotations are encrypted and replicated; they do not alter or truncate
the title. Explicit resolution returns the payload to v1. Older clients that do
not support payload v2 reject it rather than silently dropping its review state.

Milestone 6 emits payload v3 for records with autofill policy:
`{v:3,title,fields,folderId,tags,favourite,review,autofill}`. The nullable review
retains v2 semantics. Autofill contains bounded `associations` (package,
lowercase SHA-256 certificate, browser boolean) and `additionalHosts`.
Both remain authenticated encrypted content through sync, backups and edits.
Readers continue accepting v1/v2; clients without v3 support fail closed.
See [android-v1.md](android-v1.md) for device key and matching behavior.
