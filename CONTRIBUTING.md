# Contributing

Read [setup](docs/setup.md), the [threat model](docs/threat-model.md) and [AGENTS.md](AGENTS.md). Create a focused branch from current `main` and submit a PR.

- Use synthetic data only. Never commit secrets, signing keys, vaults, imports or private logs.
- Discuss dependency changes and large features before implementing them.
- Use established libraries and the reviewed contracts; write crypto/sync regression tests before changing behavior.
- Preserve offline edits, explicit autofill approvals, locking, accessibility and free-tier-only hosting.
- Run relevant checks from setup and report actual results/unavailable checks. Phone integration tests must use isolated fixture IDs, never a working vault.
- Report vulnerabilities through [private reporting](SECURITY.md), without real vault material.

Original-code contributions are submitted under the [MIT license](LICENSE). Preserve all upstream copyright and license notices. Maintainers handle merges and release publication.
