# NULL

A personal password manager for Android, Windows, and Linux, being built one reviewed milestone at a time.

**Current state: Milestone 0 foundation preview. Password storage is not available. Use synthetic data only.**

The shell checks native libsodium loading and SQLite persistence with a public marker. The local Rust Worker checks a migrated synthetic D1 database. No vault, encryption format, sign-in, or sync is implemented.

- [Build plan](docs/plan.md)
- [Setup and preview commands](docs/setup.md)
- [Initial threat model](docs/threat-model.md)
- [Versions and prerequisite checks](docs/milestone-0.md)
- [Milestone 0 validation and outstanding gates](docs/milestone-0-results.md)

Hallmark mockups and final light/dark themes are scheduled for Milestone 2 and require approval before screen implementation.
