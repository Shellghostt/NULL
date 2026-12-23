# NULL

A personal password manager for Android, Windows, and Linux, being built one reviewed milestone at a time.

**Current state: Milestone 1 crypto core; the app remains a foundation preview. Password storage is not available. Use synthetic data only.**

The shell checks native libsodium loading and SQLite persistence with a public marker. The core provides versioned record encryption, password wrapping, and local recovery using libsodium. The local Rust Worker checks a migrated synthetic D1 database. Vault screens, encrypted persistence, sign-in, and sync are not implemented.

- [Build plan](docs/plan.md)
- [Setup and preview commands](docs/setup.md)
- [Initial threat model](docs/threat-model.md)
- [Versions and prerequisite checks](docs/milestone-0.md)
- [Milestone 0 validation and outstanding gates](docs/milestone-0-results.md)
- [Crypto format and key lifecycle](docs/crypto-v1.md)
- [Authentication and recovery design](docs/auth-v1.md)
- [Milestone 1 validation](docs/milestone-1-results.md)

Hallmark mockups and final light/dark themes are scheduled for Milestone 2 and require approval before screen implementation.
