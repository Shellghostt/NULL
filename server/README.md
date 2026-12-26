# NULL sync API v1

This single-owner service stores encrypted v1 envelopes and authentication
verifiers. Application sync and reconciliation belong to the next milestone.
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
Pages contain at most 50 events and less than 3 MiB of envelope data. Clients
must validate/decrypt records and commit applied rows with their cursor.

Credential replacement conditionally changes the complete header and password
verifier, preserves the recovery envelope, increments both credential generation
and header revision, and revokes every session in one transaction. Success
returns `version, status: accepted, applied_generation, header_revision`.
For 24 hours the exact request/operation can return its original receipt using
the retired credential. This permits no new session or account operation.
Never discard offline edits when reauthenticating.

## Bounds and failures

The encrypted record ciphertext limit is 1,048,592 bytes (1 MiB plus the AEAD
tag). Mutation bodies are capped at 1,677,722 bytes while streaming; other
requests have smaller endpoint caps. Device names are 1–80 UTF-8 bytes without
control characters. KDF parameters are the fixed v1 Argon2id13 64 MiB/3 profile.

Admission caps: 120/minute and 2,000/day globally, 60/minute per IP,
12/minute for credential attempts, 90/minute for authenticated API calls.
Counters expire. The single-owner credential budget deliberately applies even
to wrong account IDs. Limits do not prevent exhaustion of Cloudflare edge
request quotas; use platform controls before any production deployment.

Storage conservatively stops at a 64 MiB payload budget, 10,000 record IDs,
20,000 changes or 20,000 receipts. Tombstones/history are retained. At the cap,
existing receipts remain retryable and reads/revocation remain available.
Monitor D1's actual physical storage and account-wide quotas separately.

Large-envelope transfers still need CPU headroom work before production
acceptance on Workers Free. Successful requests alone do not prove capacity:
the runtime can temporarily allow CPU bursts. Keep that gate open until a
bounded transfer strategy or measured headroom satisfies the selected plan.

Generic error JSON uses `error`: 400 `invalid_request`, 401 `unauthorized`,
403 `untrusted_origin`, 409 `generation_changed`, `cursor_regression`,
`operation_reuse` or `device_limit`, 413 `too_large`, 426 `unsupported_version`,
429 `rate_limited` with `Retry-After: 60`, 503 `unavailable`, 507 `storage_full`.
Clients retain their outbox on failure and use bounded retries/backoff.

After restoring/replacing D1, **before serving traffic**, change
`sync_state.generation` to a fresh random ID. Its trigger removes all sessions
and receipts; clients must reauthenticate and reconcile their local records
and outbox. Retained history and storage accounting must not be reset casually.
Sequence regression requires reconciliation. These checks do not establish
complete protection against a malicious operator replaying historical data.
