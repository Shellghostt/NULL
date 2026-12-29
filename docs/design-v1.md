# NULL interface decisions

The user approved the desktop Console layout and then supplied a phone reference with asymmetric pastel widgets on a dark canvas. The final reference-based phone preview was approved with “Yes, build this design.” Earlier amber-phone and blue-list proposals are superseded.

- Desktop: three panes for folders/filters, compact items, and readable details; amber indicates primary actions and selection. Light/dark previews are approved.
- Phone: widget home matching the supplied reference; large blue Vault tile, outlined Favourites tile, lilac Notes, sage Folders, slate Keys. White/neutral primary controls; no yellow on phone. Widgets lead to normal lists and details. Counts reflect actual items, never a fabricated security score.
- Fonts: bundled Host Grotesk (interface) and Atkinson Hyperlegible Mono (secret values), SIL OFL 1.1. Licenses are bundled in app/assets/fonts.
- Material components, 48px phone targets, visible keyboard focus, 150–180 ms action-driven transitions with reduced-motion handling. Desktop shortcuts: Ctrl+K search, Ctrl+N new item, Ctrl+L lock.
- All secret fields stay masked until reveal; lock clears search/detail/editor state and invalidates pending unlock results. Android screenshots blocked before secret input. No real credentials in fixtures or screenshots.

Approved visual references: [phone dark](../design/interface/flutter-previews/phone-dark.png), [phone light](../design/interface/flutter-previews/phone-light.png), [desktop dark](../design/interface/flutter-previews/desktop-dark.png), [desktop light](../design/interface/flutter-previews/desktop-light.png). Browser checks cover 320–1920px, contrast, fonts, keyboard/search/reveal/lock, and reduced motion. Hallmark static lint has no Floor failures; its Puppeteer render tier is unavailable, so browser verification uses the already installed Playwright/Chrome tooling instead.

The [actual Flutter screenshots](../design/interface/README.md) are included as current interface references. They contain synthetic data and are widget-test renders; Android native capture protection stays enabled.

The owner approved the [NULL identity](../design/branding/README.md) during release preparation: a slashed-zero symbol with graphite/off-white lettering and a muted-blue application icon. It replaces stock launcher imagery across platforms. Standard UI layout and bundled fonts remain as above.
