# Preview setup, backups and upgrades

NULL remains a development preview. Use synthetic vault data until independent security review and release validation are complete. Installable production packages and signing belong to the release milestone.

## Setup and daily use

Create a local vault with a master password of at least 15 characters. Store the separately shown recovery key safely and acknowledge it before continuing. Recovery material alone is not a copy of your vault: you also need encrypted vault data or a backup. Offline local use requires no account.

Use the phone's widgets or desktop sidebar to open logins, notes, API/SSH key text and folders. Secret fields start masked. Ctrl+K searches, Ctrl+N creates an item and Ctrl+L locks on desktop. Android locks when backgrounded; inactivity locks after five minutes. A desktop without session-lock notifications explains the manual-lock requirement in Settings. Clipboard history may retain values even after NULL's conditional clearing.

Cloud sync is optional. Sessions are memory-only: sign in again after locking. Sync is not a substitute for an independent backup, and remote revocation cannot erase downloaded data from an offline device. Android biometric unlock and autofill setup are described in [android-v1.md](android-v1.md).

## Make and verify a backup

1. Unlock and open Settings → Backup and data tools.
2. Export an encrypted `.nullbackup` file using a separate backup password. Keep that password available separately from the archive.
3. Keep an older known-good backup until you have verified the new one. Cancelled or failed exports may leave an incomplete encrypted file; do not treat that as a usable backup.
4. On a separate, empty test installation, choose Restore backup. Select the archive, provide its backup password and choose the new local master password requested by the restore flow.
5. Save and acknowledge the new local recovery key. Unlock, compare item counts, inspect representative synthetic records and reopen the app to confirm persistence.

Restore into an empty destination only. Do not delete, clear, or uninstall your working vault to make room for a restore test. An integrity or credential failure must leave the destination uninitialized. The backup password remains the credential for that archive; changing a local master password does not rewrite existing backups.

Chrome/Bitwarden CSV imports are plaintext source files. NULL previews them locally and requires confirmation; the source file remains sensitive after import. Keep it out of logs, screenshots and source control. Prefer encrypted backups for moving NULL vaults.

## Upgrade and failure recovery

Before an upgrade, verify an encrypted backup in a separate empty test installation. Keep the prior app package as well. On Android, update with the same package ID and compatible signing identity using an in-place installation. Uninstalling or clearing app storage removes local vault data. Flutter drive must never target the normal phone package; use the isolated fixture scripts.

Local SQLite schema 1 upgrades to schema 2 inside a transaction. A failed migration rolls back new tables and the version marker, retaining encrypted records and pending edits for retry. An unknown/future schema is refused without downgrading its version. Do not edit `PRAGMA user_version` or delete tables to force a downgrade. Restore a verified backup into a separate empty installation if an older client cannot read a newer format.

Encrypted record payloads v1/v2 remain readable; v3 adds encrypted autofill permissions. Older clients without v3 support refuse it. Backups and sync retain those permissions, but restored devices still need their own biometric enrollment and platform autofill selection.

If an update fails, retain the encrypted data and backup, close NULL and use a compatible build. Do not repeatedly clear storage. For server-generation restoration and pending-edit reconciliation, follow [sync-v1.md](sync-v1.md). An independent review is still required; these procedures do not establish protection against a compromised OS or complete database rollback.

## Packaging rehearsal

`scripts/package-preview.mjs` packages a built Windows/Linux runtime or Android APK using existing system tooling. It checks required runtime files, rejects unsafe links and credential/database files, computes SHA-256 manifests and verifies desktop archive extraction. These are unsigned/development-signed portable previews, not production installers or Linux AppImages.

```powershell
node scripts/package-preview.mjs windows app/build/windows/x64/runner/Release .local/packages/windows
node scripts/package-preview.mjs android app/build/app/outputs/flutter-apk/app-debug.apk .local/packages/android
```

On Linux, use `linux app/build/linux/x64/release/bundle .local/packages/linux`. Keep each complete desktop bundle together. Packaging manifests prove which bytes were packaged; they do not certify the source or signing identity. Production signing, installer behavior, AppImage prerequisites, independent review findings and minimum-OS acceptance remain release gates.
