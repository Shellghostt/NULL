# Using NULL

This guide covers NULL 1.0.0. See [release verification and platform limits](release.md). Always use synthetic data for testing and keep independently verified encrypted backups.

## Setup and unlocking

Create a local vault with a master password of at least 15 characters, then save and acknowledge its recovery key. Offline use needs no server account. Recovery material is not a copy of your records: retain the encrypted data or a backup too. Losing both password and recovery material provides no recovery path.

Unlock with the master password. Compatible Android biometrics can be enabled after unlocking; retain the password for fallback after enrollment changes or backup restoration.

## Items and organization

Choose **New item**, select Login, Note, API key, SSH key or Folder, complete its fields and save. API/SSH entries store text; NULL does not act as an SSH agent or contact those services. Use the detail view to edit/delete. Confirm before discarding unsaved edits or deleting records.

Choose parent folders, add tags and mark favourites. Nested folders reject cycles; deleting a folder moves children to root. Synced deletion tombstones remain, and deleted identifiers cannot be reused.

Phone widgets open Vault, Favourites, Notes, Folders and Keys. Desktop uses sidebar/list/detail navigation when space permits. Search uses an in-memory index while unlocked; locking clears search and displayed details.

## Password generation, copy and TOTP

Secrets start masked. Reveal/copy explicitly. Android clipboard values are marked sensitive and conditionally cleared after 30 seconds if unchanged. OS restrictions and clipboard history can retain copies.

Use the generator in an item editor or **Settings → Backup and data tools → Open generator**. Adjust its available options, apply the result and save; generation alone does not save an item.

Enter supported TOTP secret/settings in the item's TOTP field to display rotating codes. Keep device time correct. NULL does not enroll the online service for you; retain that service's recovery codes separately. Unsupported imported TOTP settings are reported instead of silently converted.

## Encrypted backups and imports

Open **Settings → Backup and data tools → Export encrypted backup**. Choose a separate backup password and `.nullbackup` destination. Keep the password separately. Verify restoration on a **separate empty installation**, inspect representative synthetic records and reopen it. Never clear your working vault for a test.

On an empty app's setup screen choose **Restore backup**, select the archive, enter its backup password and choose the requested new master password. Save the new local recovery key. Integrity/version checks precede destination initialization. Existing vaults cannot be merged through restore. Changing a master password does not change old backup passwords.

For Chrome/Bitwarden CSV, select **Choose CSV**, then **Load selected CSV** when prompted. Review duplicate/skipped counts, select rows and confirm import. Unsupported item types/custom fields/policies may be rejected. The source CSV stays plaintext and sensitive. See [backup/upgrade procedures](backup-and-upgrades.md).

## Cloud sync and additional devices

Deploy your single-owner server using [Cloudflare setup](cloudflare.md). Unlock the first device and open **Settings → Cloud sync and devices → Enroll this local vault**. Enter exact HTTPS origin, master password, recovery key and the one-time owner setup grant. Confirm trust and connect.

Use **Sync now** for immediate sync. Unlocked foreground polling runs approximately once a minute. Lock/exit clears the memory-only session; sign in again to resume. Endpoint/device metadata can remain locally, but session tokens are not persisted.

On a second **empty installation**, choose **Connect an existing cloud vault**. Enter the same origin, public vault ID from the first device and current password. Do not enroll a second independent local vault into the same server. Use the recovery action when the password is unavailable and complete its requested recovery/new-password fields.

Offline edits queue durably. Network failure, session expiry or quota failure retains pending edits. Inspect conflicts and choose **Keep both**, **Keep cloud** or **Keep local**; review carefully before discarding a version. Broken folder relationships can be moved to root for review.

**Manage devices** revokes server access, not offline copies. Password/recovery changes invalidate sessions; other devices must sign in with current credentials and reconcile pending edits. An offline device may still unlock its old local copy until reconciliation.

After a server database restore, the administrator must rotate its generation before reopening traffic. Use **Reconcile after server restore** and fresh sign-in. Never delete the outbox or reset cursors to suppress errors.

## Android biometrics and autofill

Open **Settings → Android integration → Enable biometrics** and approve the platform prompt. Each unlock authorizes a protected Keystore operation. Enrollment/key changes can require the master password and re-enrollment.

Choose **Open Android autofill settings** and select the intended NULL installation. Chrome also needs **Autofill using another service**, accessible through **Open Chrome autofill settings**. If signed and preview apps coexist, check which provider is selected.

Authenticate during fill, choose a login and explicitly approve a new app/website association. NULL checks package signing identity and exact HTTPS hosts; additional hosts need approval. Native website claims require matching Digital Asset Links. Ambiguous/unverified identities are refused. Integration settings can approve additional hosts or revoke permissions. Already delivered credentials cannot be retracted. See [Android details](android-v1.md).

Desktop browser extensions and passkeys are not included.

## Locking, appearance and shortcuts

Settings offers light/dark themes. Large text and reduced motion are supported. Desktop: `Ctrl+K` search, `Ctrl+N` new item, `Ctrl+L` lock.

Five minutes of inactivity locks the vault; Android backgrounding locks immediately. Supported desktop session-lock/suspend notifications request locking; Settings explains manual locking where unavailable. Android blocks app screenshots before secret input; desktop capture protection is not promised.

## Troubleshooting

| Problem | What to do |
| --- | --- |
| Biometric unavailable | Use master password and re-enroll if necessary. Do not clear app storage. |
| Backup rejected | Check archive, password and version; preserve the original and use an empty destination. |
| Sign-in requested after locking | Expected: sync sessions are memory-only. |
| Sync quota/network error | Keep local records/outbox, wait and retry; inspect free-tier metrics without upgrading. |
| Origin rejected | Use exact HTTPS origin without a path, matching `PUBLIC_ORIGIN`, with no redirect. |
| Autofill absent | Check selected provider, Chrome setting and explicit destination approval. |
| Signed app looks empty | `.release` and preview are separate. Preserve both; restore a verified backup or join cloud from the empty installation. |
| Database update refused | Preserve data and use a compatible build. Do not edit schema versions or delete tables. |

Report bugs with platform/version and synthetic reproduction. Do not post real data or secrets. Use [private reporting](../SECURITY.md) for vulnerabilities.
