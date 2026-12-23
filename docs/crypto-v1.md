# Milestone 1 crypto contract (v1)

Status: implementation contract reviewed against the project threat model; independent review remains a release gate. No new dependencies: sodium 4.1.5+3 supplies all primitives. This milestone adds a core API, not a usable password vault or sync account.

## Formats

Writers emit compact UTF-8 JSON; readers accept JSON whitespace and normalize object order when rebuilding authenticated context. Headers are at most 8 KiB; encrypted records at most 2 MiB. Reject missing/extra fields, noncanonical padded standard base64, unknown versions/algorithms/types, invalid byte lengths, and noninteger parameters before KDF or decryption. IDs are 1–128 ASCII letters, digits, `_` or `-`. Maximum plaintext record: 1 MiB. All sensitive fields and metadata belong inside the plaintext payload; outer IDs/types, lengths, KDF settings, and traffic remain exposed.

Header object: `version:1`, `vaultId`, `kdf`, `password`, `recovery`. KDF object: `algorithm:"argon2id13"`, `salt` (16 random bytes, base64), `memory` (bytes), `operations`. V1 accepts exactly 67108864 bytes and 3 operations, outputs 32 bytes, and explicitly selects Argon2id v1.3. Reject other settings rather than allocating attacker-chosen resources. A future version can add benchmarked profiles. Password input is 1–1024 bytes, UTF-8 without normalization at the UI boundary. Core accepts bytes; caller owns and clears its input. Allow only one pending KDF per core isolate; UI must disable repeated attempts.

`password` and `recovery` are boxes `{nonce,ciphertext}` with 24-byte random nonce and 48-byte ciphertext (32-byte vault key plus 16-byte tag). Record object: `version:1`, `vaultId`, `recordId`, `type`, `nonce`, `ciphertext`. Types: `login`, `note`, `apiKey`, `sshKey`, `folder`. Ciphertext includes its authentication tag. Empty record payloads are supported.

AEAD is libsodium XChaCha20-Poly1305-IETF combined mode. AAD is UTF-8 of compact JSON arrays in the exact following order (no optional fields or whitespace):

- Password box: `["NULL",1,"password",vaultId,"argon2id13",salt,67108864,3,recoveryNonce,recoveryCiphertext]`. Recovery box corruption therefore also fails password unlock.
- Recovery box: `["NULL",1,"recovery",vaultId]`.
- Record: `["NULL",1,"record",vaultId,recordId,type]`.

The caller supplies expected record ID/type from its storage context when opening a record; compare these and the unlocked vault ID before decryption. JSON object property order is irrelevant; AAD is rebuilt from validated fields. These checks do not establish freshness or prevent rollback to a complete older snapshot.

## Keys and lifecycle

Generate a random 32-byte vault key and independent random 32-byte recovery key with libsodium. Argon2id runs through sodium's background isolate helper. Feed its output to library HKDF-SHA256 extract (empty salt), then expand distinct UTF-8 contexts `NULL/v1/password-wrap` and `NULL/v1/authentication` to 32 bytes each. Authentication material is reserved and must never be used as the vault key or password wrapping key; no authentication exchange is implemented here.

Apply the same library HKDF extract/expand to the random recovery root, with distinct contexts `NULL/v1/recovery-wrap` and `NULL/v1/recovery-authentication`. Password and recovery wrapping keys independently encrypt the same vault key. Each encryption generates a fresh random nonce. Creation returns the native secure recovery root for later explicit export; callers must dispose it. Unlocked handles own a native secure vault key and must be disposed on lock. No key-export method exists on the unlocked handle. Intermediate derived keys are disposed in finally blocks. The API returns decrypted bytes owned by the caller, who must clear them. Native secure memory and best-effort clearing cannot guarantee erasure of Dart strings, VM/FFI copies, OS paging, crash dumps, or caller-retained buffers.

Application integration must invalidate pending unlock attempts when lock/background state changes; dispose a late successful handle rather than presenting an unlocked screen. The core has no UI lifecycle authority. This is a Milestone 2 caller requirement.

Password changes require an unlocked handle and its current header, generate a new salt/password box, and preserve the vault key and recovery box. The handle rejects a different or stale header and becomes unusable if disposed during KDF work. Recovery opens the recovery box, then uses the same password-change operation. Neither operation writes storage in this milestone. Later storage must atomically persist the full replacement header and coordinate sync credential changes. Old headers/backups and offline devices remain decryptable with their old credentials; password rotation is not erasure or retroactive revocation. Rotate recovery material through a separately reviewed future lifecycle operation.

## Authentication and recovery boundary

Local creation/unlock/recovery requires no account. Recovery implementation here restores only the local vault key; sync recovery is specified in [auth-v1.md](auth-v1.md) for Milestone 4. Never send the master password, wrapping key, vault key, or recovery root to the server. The server must not accept local ciphertext possession as account authentication.

The selected mechanism is standard HTTP Basic over TLS for credential verification and opaque bearer device sessions thereafter; see the authentication contract. No endpoints or network calls exist in Milestone 1. Independent review of both contracts remains required before release; freeze bounded endpoint schemas before Milestone 4 implementation.

## Functional references

- [libsodium password derivation](https://libsodium.gitbook.io/doc/password_hashing/default_phf)
- [libsodium HKDF](https://libsodium.gitbook.io/doc/key_derivation/hkdf)
- [libsodium XChaCha20-Poly1305](https://libsodium.gitbook.io/doc/secret-key_cryptography/aead/chacha20-poly1305/xchacha20-poly1305_construction)
- [RFC 5869 test case 3](https://www.rfc-editor.org/rfc/rfc5869.html#appendix-A.3)
- [libsodium 1.0.20 AEAD fixture](https://github.com/jedisct1/libsodium/blob/1.0.20/test/default/aead_xchacha20poly1305.c) and [expected output](https://github.com/jedisct1/libsodium/blob/1.0.20/test/default/aead_xchacha20poly1305.exp)
- [libsodium 1.0.20 Argon2id fixture](https://github.com/jedisct1/libsodium/blob/1.0.20/test/default/pwhash_argon2id.c) and [expected output](https://github.com/jedisct1/libsodium/blob/1.0.20/test/default/pwhash_argon2id.exp) (first test; its salt buffer takes the first 16 bytes)
