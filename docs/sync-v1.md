# App sync v1

Sync is optional. Settings → Cloud sync and devices connects an unlocked local
vault to a trusted HTTPS NULL server. Enrollment also requires its expiring owner
setup grant and the vault's recovery key. A fresh installation can choose Connect
an existing cloud vault, using the public vault ID shown on the original device.
Choose recovery on a fresh installation if the password is unavailable.

The owner selected **memory-only sessions**. Lock/exit clears the session; sign in
again before syncing. No secret-store plugin or native credential-store library
is installed. Device IDs and endpoint configuration are public metadata. Tokens
and authentication credentials are never saved unencrypted. Immutable Dart
strings, networking buffers and OS memory cannot be reliably erased.

The client uses normal TLS validation, an exact HTTPS origin, no redirects and no
cookies. Requests are serialized and paced at least 1,100 ms apart per client.
Streamed JSON is capped at 32 KiB. Large encrypted records use bounded immutable
chunks. Partial chunks and complete encrypted downloads survive restart. The
stable upper sequence is saved before downloading. No plaintext cache is created.

SQLite schema 2 retains existing records and outbox. It adds installation/sync
metadata, encrypted shadows/inbox, chunk checkpoints, one immutable in-flight
operation and an encrypted credential-update intent. Claiming an operation freezes
its base revision, ID and body. Acknowledgement removes only that operation; new
edits remain queued. Expired staging restarts with the same operation, while an
uncertain commit retries exactly.

Pages are validated before committing the download cursor. A complete stable
snapshot is reconciled atomically with the applied cursor. Interrupted commits
leave the previous view and encrypted inbox intact. Concurrent versions use fresh
record IDs and encrypted review annotations replicated to other devices. Titles
are preserved exactly. Review offers Keep both, Keep cloud or Keep local, with
explicit deletion intents. Missing/deleted parents move children to root; cycles
are cut deterministically and marked for review. Tombstones are retained.

A changed server generation triggers full reconciliation while preserving pending
edits and accepted local records. An absent ID may start as a tombstone at base
revision zero; existing tombstones cannot be resurrected. Sequence regression or
unverifiable responses pause sync. Reconcile after server restore requires
confirmation and fresh sign-in. These checks cannot establish complete freshness
against a malicious server replaying an entire history.

Credential replacement encrypts the exact pending request before network I/O.
Header adoption verifies the unchanged vault key. Local header adoption and intent
removal are atomic and preserve pending edits. After a lost reply, retry with the
same new password and original password or recovery key. Verified sign-in also
reconciles a completed or superseded update. Recovery on a fresh device atomically
creates a local vault protected by the new password plus its pending cloud request;
an unavailable server does not discard either.

Offline devices retain downloaded data after remote changes or revocation. Their
old local password still unlocks that copy until they sign in with the current
cloud password and adopt the verified new header. Revocation cannot erase offline
copies. Losing both password and recovery material provides no recovery path.

Foreground sync runs while unlocked, manually and on a one-minute poll, without
extending the inactivity timer. Network failures, quotas and Retry-After persist a
cooldown and retain pending edits. Only Cloudflare Free/D1 Free is supported; no
paid fallback is enabled. The wire contract is in
[server/README.md](../server/README.md).

Normal tests are offline. The optional core/native HTTPS acceptance fixture owns
isolated temporary vaults and a disposable free-tier server. Its synthetic setup
grant passes through a memory-only loopback bootstrap, never a command argument or
artifact. It never opens the user's database. Phone validation and minimum-OS
emulator acceptance are separate checks. Independent review remains a release gate.
