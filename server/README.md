# NULL sync API v1

This single-owner service stores encrypted v1 envelopes and authentication
verifiers. Application sync and reconciliation are implemented; see
[the user guide](../docs/user-guide.md) and [Cloudflare setup](../docs/cloudflare.md).
Use synthetic data until independent security review is complete.

From this directory, run `npm ci`, `npm run build`, `npm run db:local`, and
`npm run dev`. `GET http://127.0.0.1:8787/health` checks D1 readiness.
`npm test` creates isolated databases and exercises the complete synthetic API.
Rust checks: `cargo fmt --check` and
`cargo clippy --locked --target wasm32-unknown-unknown -- -D warnings`.

The committed Wrangler configuration is local only. A separate development
deployment must configure its own D1 binding and exact HTTPS `PUBLIC_ORIGIN`.
Never enable `ALLOW_LOOPBACK` outside loopback development. Observability stays
disabled; application errors contain neither SQL nor request/credential details.

## Wire contract

JSON requests require `Content-Type: application/json`, `version: 1`, exactly
the documented keys, and no extra fields. All responses disable caching.
IDs contain 22–64 URL-safe ASCII characters, generated with at least 128 random
bits. Encrypted headers/records use the formats in `../docs/crypto-v1.md`.
HTTP authentication follows `../docs/auth-v1.md`: Basic receives the vault ID
and standard-base64 32-byte derived authentication credential; Bearer transports
a random 32-byte base64url session token. Neither mechanism receives a master
password, encryption key, or recovery root.

| Method/path | Authorization | Body or query |
| --- | --- | --- |
| POST `/v1/register` | Expiring setup Bearer | `version, vault_id, header, password_credential, recovery_credential` |
| GET `/v1/accounts/:id/config` | Opaque account ID | Header, server generation, credential generation, header revision |
| POST `/v1/sessions` | Password Basic | `version, device_id, device_name` |
| GET `/v1/devices` | Session Bearer | Live device metadata only |
| DELETE `/v1/devices/:id` | Session Bearer | Revoke a device |
| PUT `/v1/uploads/:operation_id/:index` | Session Bearer | `version, generation, parts, chunk` |
| DELETE `/v1/uploads/:operation_id` | Session Bearer | Discard staging only |
| POST `/v1/mutations/commit` | Session Bearer | `version, generation, operation_id, base_revision, deleted, record` (metadata), `chunks` (SHA-256 digests) |
| GET `/v1/changes/:sequence/chunks/:index` | Session Bearer | `generation` query |
| POST `/v1/mutations` | Session Bearer | `version, generation, operation_id, base_revision, deleted, record` |
| GET `/v1/changes` | Session Bearer | `generation, after`, optional `limit` (1–50), `until` |
| POST `/v1/credentials/password` | Password Basic | `version, generation, operation_id, expected_generation, expected_header_revision, header, password_credential` |
| POST `/v1/credentials/recovery` | Recovery Basic | Same replacement body; separate Basic realm |

Registration atomically consumes `sync_state.setup_hash`/`setup_expires` and
creates the only owner. Provision a random 32-byte expiring grant out of band
through a trusted administrator; persist only its raw-byte SHA-256 hex digest.
Never place the raw token in SQL, command arguments, logs, or source control.
There is no public administrative provisioning endpoint.

Sessions return 201 with `token, device_id, generation, credential_generation,
expires_at`. Tokens expire after 30 days. There are at most 16 live device
sessions; replacing the session for an existing device invalidates its previous
token. Recovery credentials authorize replacement only, never session creation.

Mutations return 200 `status: accepted` with `operation_id, id, revision,
sequence, deleted`, or 409 `status: conflict` with the original encrypted
`current` snapshot (or null). Both include `version: 1`. A repeated operation ID
with the same canonical payload returns its original result; a different
payload or operation kind returns 409. Authority is rechecked in the transaction,
including retries. Tombstones cannot be resurrected, and record types cannot
change. Keep pending client edits on conflict. Client conflict copies require
new IDs and re-encryption because the ID is authenticated encryption context.

Changes return `version, generation, until, cursor, has_more, changes`. Each
change has `sequence, id, revision, deleted, record`. Persist the first page's
`until` and send it on every following page to freeze the history snapshot.
Pages contain at most 50 events and 32 KiB of envelope data. Each change and
conflict snapshot includes `ciphertext_parts` and `ciphertext_chars`. A zero
part count means the complete ciphertext is inline. Otherwise `record` is
metadata without ciphertext: fetch its immutable `sequence` chunks, concatenate
in index order, check the advertised length, then validate/decrypt the envelope.
Never apply an incomplete envelope or advance a local cursor before assembly. Clients
must validate/decrypt records and commit applied rows with their cursor.

Credential replacement conditionally changes the complete header and password
verifier, preserves the recovery envelope, increments both credential generation
and header revision, and revokes every session in one transaction. Success
returns `version, status: accepted, applied_generation, header_revision`.
For 24 hours the exact request/operation can return its original receipt using
the retired credential. This permits no new session or account operation.
Never discard offline edits when reauthenticating.

## Free-only large-record transport

NULL targets Workers Free and D1 Free only. Never upgrade a subscription or
increase CPU allowances as a fallback. Small records (at most 12,288 ciphertext
bytes) use the direct mutation endpoint. Larger records retain the core limit
of 1,048,592 ciphertext bytes and use this bounded transport:

1. Split canonical standard-base64 ciphertext at 16,384-character boundaries.
   Each non-final chunk must be exactly that length without padding. There are
   at most 86 chunks; only the final chunk can contain base64 padding.
2. PUT each chunk using the durable operation ID and zero-based index. Include
   the server generation and total `parts`. Repeating the same part is safe;
   changing it or the part count returns 409. At most four uploads can be staged,
   and each expires after 24 hours. DELETE can discard abandoned staging.
3. Commit with record metadata **without** `ciphertext` and `chunks`, the ordered
   array of lowercase SHA-256 hex digests of the ASCII chunk texts. These are
   idempotency/integrity fingerprints, not authentication credentials. Retain
   this exact request and the complete encrypted outbox until the result is
   durable locally.
4. D1 verifies completeness, order, hashes and total size, assembles the original
   encrypted envelope, applies the existing CAS/history/receipt transaction,
   then removes staging. An uncertain commit can be retried after staging was
   removed. Incomplete or expired staging returns `upload_incomplete`; restage
   without discarding edits. A failed commit cannot publish a partial record.
5. Pull bounded manifests and fetch referenced immutable history chunks before
   decryption. Conflict receipts reference that immutable sequence even after
   newer edits, preserving their original snapshot. Chunk responses stay small;
   a complete large record never crosses the Worker boundary in one response.

Configuration discovery advertises `transport.mode: free-chunks-v1`, chunk,
page, direct-record and complete-record limits. Small inline records remain
compatible; the app sync milestone implements the large-record assembly flow.

## Bounds and failures

The encrypted record ciphertext limit is 1,048,592 bytes (1 MiB plus the AEAD
tag). Direct mutations and upload bodies are capped at 32 KiB while streaming; other
requests have smaller endpoint caps. Device names are 1–80 UTF-8 bytes without
control characters. KDF parameters are the fixed v1 Argon2id13 64 MiB/3 profile.

Admission caps: 120/minute and 2,000/day globally, 60/minute per IP,
12/minute for credential attempts, 90/minute for authenticated API calls.
Counters expire. The daily gate runs before other counters so an exhausted
day cannot keep consuming D1 writes through minute/IP counters. The single-owner credential budget deliberately applies even
to wrong account IDs. Limits do not prevent exhaustion of Cloudflare edge
request quotas; use platform controls before any production deployment.

Storage conservatively stops at a 64 MiB payload budget, 10,000 record IDs,
20,000 changes or 20,000 receipts. Tombstones/history are retained. At the cap,
existing receipts remain retryable and reads/revocation remain available.
Monitor D1's actual physical storage and account-wide quotas separately.

The free-tier capacity gate requires deployed chunk-workload measurements;
local tests or successful bursts alone do not establish sustained CPU headroom.
No paid fallback is provided. Four staged uploads occupy at most about 5.6 MiB
of base64 payload, separately bounded from the retained-history budget.

Generic error JSON uses `error`: 400 `invalid_request`, 401 `unauthorized`,
403 `untrusted_origin`, 409 `generation_changed`, `cursor_regression`,
`operation_reuse`, `device_limit`, `upload_limit` or `upload_incomplete`, 413 `too_large`, 426 `unsupported_version`,
429 `rate_limited` with `Retry-After: 60`, 503 `unavailable`, 507 `storage_full`.
Clients retain their outbox on failure and use bounded retries/backoff.

After restoring/replacing D1, **before serving traffic**, change
`sync_state.generation` to a fresh random ID. Its trigger removes all sessions
and receipts; clients must reauthenticate and reconcile their local records
and outbox. Retained history and storage accounting must not be reset casually.
Sequence regression requires reconciliation. These checks do not establish
complete protection against a malicious operator replaying historical data.

Migration `0003_free_transport.sql` rotates the server generation once and
revokes old sessions/receipts to retire the former unbounded response format.
It retains encrypted records/history, backfills immutable sequence references
with an index, and requires reauthentication/reconciliation. The next app
milestone must preserve the local outbox across this transition.

Migration `0004_initial_tombstones.sql` lets full reconciliation seed an absent
record as a tombstone at base revision zero. Existing deleted identifiers still
cannot be reused or resurrected. The app client contract is in
[docs/sync-v1.md](../docs/sync-v1.md).
