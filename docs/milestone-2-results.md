# Milestone 2 validation

Development preview 0.2.0+2 on `milestone/2-local-vault`, stacked on Milestone 1. Both PRs require owner review and explicit merge approval.

## Implemented

Approved phone widget home and desktop three-pane layout in light/dark, bundled licensed fonts, setup/recovery acknowledgement, password unlock, encrypted local CRUD, nested folders, tags, favourites, memory-only search and deliberate copy/reveal. Native keys and visible search/detail/editor state are cleared on lock; pending unlocks cannot restore a locked session. No sync, backups, recovery-restore UI, password-change UI, biometrics or autofill.

SQLite/WAL contains encrypted metadata/fields and local outbox envelopes. A transaction includes each record mutation and pending operation; aborted outbox insertion rolls back the record. Deleting folders moves direct children to root. Generation checks reject stale second-window writes and tombstone IDs cannot be reused.

## Evidence

| Check | Actual result |
| --- | --- |
| Core Windows and WSL Linux | 18 tests passed on each; analyzers clean |
| App Windows | 10 tests passed; analyzer clean; all 4 native integration tests and release build passed |
| App WSL Linux | 9 tests passed; native checks in progress |
| Samsung SM-G990E, Android API 36 | Local encrypted-storage test passed; full UI test passed |
| Android UI flow | Native screenshot-block flag true; setup, recovery acknowledgement, unlock, encrypted save, masking and lock passed |
| Android normal arm64 APK | Built; normal preview restored after the test APK |
| Browser mockups | 10 theme/viewports (320–1920px), contrast, fonts, search, selection, reveal, lock, keyboard and reduced motion passed |
| Flutter screenshots | Phone 390×844 / desktop 1440×900, light/dark; 320px and 200% text checked without layout errors |
| Hallmark | Static 0 FAIL, 1 WARN (intentional multi-line navigation tile), 2 ANSWERED. Puppeteer render tier unavailable; separate Playwright checks passed |
| Hosted M2 CI | Not yet published |
| Android 10 emulator | Deferred by owner; not passed |

Short observed output: `18 tests passed` (core), `All tests passed!` (10 Windows app tests), `All tests passed!` (4 Windows native checks), `Native local vault check: 1 passed.`, `Native vault UI check: 1 passed.` Full local build/test logs and APKs stay outside Git under `D:\Developer\NULL`.

## Security review

Project security-review skill applied to plaintext/key lifetimes, authenticated storage, local transactions, locking, platform channels, clipboard and error paths. This is an implementation review, not an independent audit or security certification.

- Addressed: stale-window writes lock rather than overwrite; late unlock/create results are discarded; master-password buffers are consumed/cleared; fields and keys never enter application diagnostics or SQLite plaintext. Tests scan actual SQLite/WAL bytes for synthetic canaries.
- Addressed: copy buttons and editor copy/cut use the expiring clipboard path; Android marks copied values sensitive. Copying master-password input is disabled, while paste remains supported. A failed replacement also clears the previously owned value; newer clipboard contents are preserved.
- Platform limitation: OS clipboard managers/history and denied background clipboard access can retain copies. Immutable Dart strings, IME/OS memory and caller-retained item objects cannot be reliably erased. Keyboard learning/suggestions are disabled for vault inputs. Android capture protection does not cover an OS compromise or desktop capture.
- Acceptance still needed before release: manual desktop OS lock/suspend events on supported environments, real minimum-OS Android runtime coverage, accessibility/performance hardening and independent security review. WSL Linux supplements Ubuntu 24.04 hosted checks; it does not replace them. Unavailable Linux session notifications are disclosed in Settings.
- Release blocker: encrypted backup/restore and independent reviews remain later milestones. Keep synthetic data only. No production signing, release or persistent cloud deployment was performed.

## Try it

Open NULL on the authorized phone or run `flutter run -d windows` from app after loading scripts/dev-env.ps1. Create a synthetic master password of at least 15 characters, save/acknowledge recovery material, unlock, then add items. Settings switches theme. Ctrl+K searches, Ctrl+N adds and Ctrl+L locks on desktop. Android backgrounds and five-minute inactivity lock the vault. Do not uninstall or clear app storage when updating.
