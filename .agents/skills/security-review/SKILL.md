---
name: security-review
description: Review NULL milestone changes against its threat model and accepted security contracts, recording evidence and unresolved release blockers. Use at milestone review; this does not replace independent security review.
---

Read `docs/plan.md`, `docs/threat-model.md`, and the milestone's diff and validation evidence. Review only implemented behavior; label future requirements as deferred rather than claiming them verified.

For foundation work, verify that storage contains only the public probe, no credential input exists, native libraries really load, errors are redacted, debug artifacts are labelled, and cloud configuration cannot accidentally act as production.

As later milestones introduce features, trace plaintext and key lifetimes through SQLite/WAL, memory, clipboard, logs, platform channels, backups, and imports. Check established crypto APIs, authenticated context, format limits, Keystore-backed biometric operations, and explicit domain/application association. Do not invent primitives, authentication protocols, or claims of complete rollback protection.

For sync, inspect record/outbox atomicity, conditional writes, idempotency, pagination cursor commits, conflict copies, tombstones, and credential-change reconciliation. Check interrupted writes/retries, folder deletion races, server restoration, offline devices, session revocation limits, and recovery tests against the approved contracts.

Record findings in the milestone report with severity, actual evidence, affected behavior, and required action. Distinguish tests run locally, configured CI checks, unavailable remote checks, and independent review still required. Never print secret values to demonstrate findings. A generated review is not a security certification.
