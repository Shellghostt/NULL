# Milestone 1 validation

Implemented versioned crypto formats, bounded background Argon2id (64 MiB / 3 operations), HKDF domain separation, XChaCha20-Poly1305 records/key wrapping, password changes, local recovery, and disposable native key handles. Contracts: [crypto](crypto-v1.md), [authentication/recovery](auth-v1.md). Server authentication is designed, not implemented.

No package upgrades: sodium 4.1.5+3 supplies crypto. The native test driver uses Flutter's bundled flutter_driver, already an integration_test dependency; it is now explicitly declared for direct imports.

| Local check | Actual result |
| --- | --- |
| Windows core | `+9: All tests passed!`; analyzer: `No issues found!` |
| WSL Ubuntu 26.04 core | `+9: All tests passed!`; analyzer: `No issues found!` |
| App widgets (Windows/Linux) | `+2: All tests passed!`; both analyzers passed |
| Windows packaged foundation + crypto | `+2: All tests passed!` |
| Samsung SM-G990E, API 36 | `Native crypto check: 1 passed.`; exit 0 |
| WSL Linux packaged foundation + crypto | `+2: All tests passed!`; exit 0 |

Phone debug sample: vault creation 383 ms, unlock 240 ms. These include adapter overhead and are single samples, not a release benchmark. Normal foundation preview restored after testing.

CI follow-up: the hosted Android emulator went offline as its native test began. The Flutter template allowed an 8 GiB Gradle heap plus 4 GiB metaspace while the emulator was running. Gradle now uses a 2 GiB heap/1 GiB metaspace and two workers; CI builds all APKs and stops Gradle before booting a 1536 MiB emulator. Both native tests still require explicit completion evidence. The prebuilt-APK path passed on the physical phone (`Native crypto check: 1 passed.`, exit 0; 313 ms create / 221 ms unlock); normal preview restored. Memory contention is a suspected cause of the offline emulator, not a proven diagnosis; failure diagnostics now report emulator/resource state.

Linux native compilation emitted upstream SIGABRT-handler/linker-option warnings; builds and tests completed successfully. WSL Ubuntu 26.04 is supplementary; hosted Ubuntu 24.04 checks of these changes have not run.

Tests were written and observed failing before implementation. Coverage includes published Argon2id/HKDF/AEAD vectors, wrong credentials, ciphertext/context/header tampering, malformed/oversized input, unknown formats, fresh nonces, password changes preserving records, recovery, domain separation, concurrent KDF rejection, stale/different headers, and lock during KDF. Only synthetic data/public vectors were used. The native driver requires explicit completion evidence and fails on empty results.

Security-review skill finding (medium, fixed): recovery-box corruption could escape password unlock detection in the initial implementation; fixed by authenticating that box in password AAD, with a failing-then-passing regression test. Reviewed key disposal, caller buffer ownership, generic errors, size limits, and absence of core persistence/network/logging. No plaintext vault storage or new secret UI exists. Managed-memory erasure and historical snapshot revocation remain documented limitations. Independent crypto/sync/autofill review remains a release blocker.

The user subsequently authorized hosted CI/Cloudflare validation and publication through a Milestone 1 PR. The current PR's checks and validation comment record external results; local results above do not imply hosted acceptance. All future milestones require dedicated branches/PRs and explicit approval before merging. Milestone 2 has not started.

[PR #1](https://github.com/Shellghostt/NULL/pull/1) contains the current hosted checks. The [deployed Cloudflare/D1 smoke check](cloudflare-smoke-results.md) passed; its temporary resources were removed. Independent review remains required before real passwords.

Latest user decision: defer the GitHub emulator run. Routine Android CI performs core/app checks and builds the ARM64 preview; it does not claim Android native runtime coverage. Both prebuilt native tests passed on the user's Samsung phone, and the normal preview's restoration was verified by APK SHA256. Hosted Android 10 emulator attempts failed when the emulator process disappeared/device went offline. That check remains deferred and can be requested with manual workflow input `android_emulator=true`.

To exercise this deliverable:

```powershell
cd D:\PROJECTS\Null
. .\scripts\dev-env.ps1
cd packages\core
dart test --reporter expanded
```

The phone UI remains the foundation preview; vault screens/persistence begin in Milestone 2.
