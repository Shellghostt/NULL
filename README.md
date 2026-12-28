# NULL

A personal password manager for Android, Windows, and Linux, being built one reviewed milestone at a time.

**Current state: Milestones 0–7 completed; release preparation is underway. Use synthetic data only until independent review and release acceptance pass.**

The app supports encrypted local storage, folders, tags, favourites, search, locking, encrypted backups, CSV import, generation and TOTP. Optional sync uses a bounded Rust Worker/D1 service and memory-only sessions. Android supports per-use biometric unlock and authenticated autofill with explicit app/website approvals. Phone screens use the approved pastel widget home; desktop uses three panes.

- [Backup and upgrade procedures](docs/backup-and-upgrades.md)
- [Android integration](docs/android-v1.md)
- [Release preparation and blockers](docs/release.md)

- [Build plan](docs/plan.md)
- [Setup and preview commands](docs/setup.md)
- [Initial threat model](docs/threat-model.md)
- [Versions and prerequisite checks](docs/milestone-0.md)
- [Milestone 0 validation and outstanding gates](docs/milestone-0-results.md)
- [Crypto format and key lifecycle](docs/crypto-v1.md)
- [Authentication and recovery design](docs/auth-v1.md)
- [Milestone 1 validation](docs/milestone-1-results.md)

- [Approved interface](docs/design-v1.md)
- [Local storage contract](docs/local-vault-v1.md)
- [Milestone 2 work](docs/milestone-2.md)
- [Phone and desktop screenshots](design/milestone-2/README.md)
- [Milestone 2 validation](docs/milestone-2-results.md)
