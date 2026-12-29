# Android device integration

Android 10 or later uses framework BiometricPrompt and AndroidKeyStore; no extra package or paid service is required. Enable biometrics from Settings → Android integration after unlocking with the master password. Each unlock authorizes an AES-256-GCM CryptoObject operation. Device credentials alone are not accepted. The per-vault key requires biometric authentication for every use and is invalidated by biometric enrollment changes. An unavailable or invalidated key requires the master password and re-enrollment. Android 11+ availability explicitly checks strong biometrics; Android 10 relies on the crypto-backed prompt accepting only compatible authenticators.

The no-backup private file contains only a versioned AES-GCM envelope, IV and header digest. Canonical vault-header bytes are authenticated as AAD. Its plaintext capsule is version byte 1, the 32-byte vault key, and UTF-8 encoding of an existing XChaCha20-Poly1305 record proving that key against the exact header (`NULL_device_unlock_v1`, type `note`). A password/header replacement makes old enrollment unusable. This local capsule is never synced or included in vault backups. Native and owned Dart buffers are cleared where APIs permit; managed-runtime copies cannot be guaranteed erased. Backgrounding cancels prompts and locks the vault; late results cannot reopen it.

## Authenticated autofill

Select NULL as the system autofill provider. Chrome additionally requires its own **Autofill using another service** setting; the Android integration screen opens that setting using Chrome's supported preferences intent. Autofill does not save credentials or inspect existing field values.

The service accepts a bounded, unambiguous username/password structure. Browser requests require one HTTPS origin. All targets require a currently installed package with one signing certificate. Login approval pins the package, SHA-256 signing certificate and browser/native role inside the encrypted record. Websites match normalized exact ASCII HTTPS hosts; aliases require explicit approval. Native apps claiming a website must also publish the matching Digital Asset Links `delegate_permission/common.get_login_creds` relationship. Missing, redirected, oversized or invalid association responses fail closed. Native apps without a website claim require explicit package/certificate approval. A signing change requires approval again. Unresolved conflict records cannot be filled.

An unexported authentication Activity opens a separately locked vault session. An immutable one-shot platform authentication intent carries only a random handle; bounded request metadata lives in memory for at most two minutes. The user selects a login and explicitly approves a new association before encrypted persistence. The vault session locks before returning the chosen dataset to Android. Cancellation, process loss, expiry or changed package identity prevents completion. Nothing passes through the clipboard. See [Android's autofill-service guidance](https://developer.android.com/identity/autofill/autofill-services).

## Synthetic phone validation

Do not run `flutter drive` against `dev.shellghost.null_vault`. Flutter's driver cleanup can uninstall its target and erase the app's local data. On the configured Windows development machine, use `scripts/test-android-integration.ps1 -Device <serial>`; it builds and verifies the isolated APK before running. Equivalent manual steps must use only the separate test package and keep it installed after the run:

```powershell
# From app/, after sourcing scripts/dev-env.ps1
flutter build apk --debug --target-platform android-arm64 --target integration_test/android_integration_check.dart --dart-define=NULL_M6_FIXTURE=true
# Use the installed Android build-tools aapt to inspect this APK first.
# Reject unless package name is exactly dev.shellghost.null_vault.m6test.
flutter drive --use-application-binary build/app/outputs/flutter-apk/app-debug.apk --driver=test_driver/android_integration_driver.dart --target=integration_test/android_integration_check.dart --dart-define=NULL_M6_FIXTURE=true --keep-app-running -d <device>
```

The integration target independently verifies its application-data directory has the `.m6test` package segment before opening or deleting any database. It uses only synthetic credentials. Per-use enrollment and unlock require the owner's biometric approval. Do not photograph biometric prompts or dump platform channels. Test key deletion/fallback is not proof that every enrollment-change or vendor-specific invalidation path has passed; those remain release checks.

`test_apps/autofill_android` is a separate SDK-only synthetic target. Build it with `app/android/gradlew --project-dir test_apps/autofill_android assembleDebug`. Its verify button displays only pass/fail and never saves or sends credentials. Use an owned synthetic HTTPS page for Chrome, verify exact-host/Digital Asset Links behavior, then remove temporary cloud resources. Retain the fixture provider only when the owner requests it. Android 10 emulator and independent security review remain release gates.
