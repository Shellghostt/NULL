---
name: vault-ui
description: Build or revise NULL vault screens using the approved desktop and phone designs, preserving secret-handling and lock behavior. Use for this project's Flutter vault UI, not marketing pages.
---

Read `docs/design-v1.md` and the current Flutter theme before changing screens. Desktop and phone intentionally differ: desktop uses the approved Console three-pane layout and amber actions; phone uses the owner's supplied reference, a dark ground with asymmetric blue/lilac/sage/slate navigation widgets and small white icon controls. Do not put yellow/amber on phone screens or replace the widget home with only a list.

Use bundled Host Grotesk for interface text and Atkinson Hyperlegible Mono for secret values. Preserve light/dark parity and readable focus/contrast. Use material_ui 1.14.0, already required by the approved go_router 18.2.1 and declared directly for imports; Flutter's old Material entrypoint is deprecated. Add no package/version outside the dependency approval required by AGENTS.md.

Widget counts come from actual unlocked items/folders; never invent security ratings, detected issues, VPN tools, or other features from the visual reference. Phone widgets navigate to functional vault lists/details. Desktop stays three panes when space permits; smaller screens use home/list/detail navigation with back behavior.

Passwords/keys start masked. Clearing or locking removes detail/search/editor state, disposes keys, and invalidates pending unlocks; enforce Android screenshot protection before showing secret input. Use explicit copy/reveal actions and conditional clipboard clearing. All fixtures/screenshots use synthetic items. Do not log form values, payloads, keys, or native exception details.

Check phone/desktop sizes, both themes, empty/error/loading/locked states, keyboard actions, reduced motion, and large text. Compare actual screenshots with the approved previews under `design/interface/flutter-previews/`. Changes to the approved visual direction need a concrete revised preview; routine implementation details can be resolved without another approval round.
