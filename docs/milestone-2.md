# Milestone 2 work

Authorized by the user while Milestone 1 PR #1 remains open. Work on `milestone/2-local-vault`; keep changes separate from Milestone 1 and use a separate PR. A dependent PR can target the Milestone 1 branch until that prerequisite is merged, then retarget main. Never merge either PR automatically.

1. Hallmark phone/desktop mockups in light/dark, with locked, empty, loading, error, and editing states; request approval of the concrete previews before Flutter screen work.
2. Write privacy/restart/interrupted-save/folder/lock-race tests, then implement encrypted Drift storage and local outbox durability using the existing approved dependencies.
3. After mockup approval, create vault-ui and add the approved Riverpod/go_router versions only when needed. Port bundled OFL fonts and tokens into Flutter.
4. Implement offline CRUD, folders, tags, favourites, in-memory search, keyboard actions, lifecycle locking, and Android screenshot blocking. Keep backup/sync/biometrics deferred.
5. Validate Windows/Linux and the authorized phone, review security, and publish a Milestone 2 PR. GitHub emulator validation remains deferred by user instruction.

Storage contract: [local-vault-v1.md](local-vault-v1.md). App dependency upgrades beyond the earlier version report still require approval; core storage initially needs no additional packages.

UI dependencies introduced at their approved versions: flutter_riverpod 3.5.0 and go_router 18.2.1. The router already resolves material_ui 1.14.0; that same version is declared directly because Flutter's old Material import is deprecated. No dependency override or upgrade was used. OFL font files are bundled with their licenses.
