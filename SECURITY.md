# Security policy

NULL 0.7.0 is a synthetic-data development preview. No stable version has completed independent crypto, sync and autofill review. See [release gates](docs/release.md).

Use [GitHub private vulnerability reporting](https://github.com/Shellghostt/NULL/security/advisories/new) when enabled. If unavailable, open an issue asking for a private contact channel **without describing the vulnerability**. No response-time commitment is currently offered.

Include affected version/platform, a minimal synthetic reproduction and expected impact. Never send real vaults, passwords, recovery keys, tokens, setup grants or signing material. Share sensitive evidence only through an agreed private channel.

A compromised OS or unlocked runtime can expose secrets. Managed strings, keyboard software and clipboard history cannot be guaranteed erased. Revocation cannot erase an offline device's downloaded records. Sync is not an independent backup. Read the [threat model](docs/threat-model.md) and [backup guide](docs/backup-and-upgrades.md). The MIT license is not a security certification.
