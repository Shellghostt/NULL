# NULL identity

The owner approved the slashed-zero symbol, graphite/white NULL wordmark and muted-blue app icon shown in [the concept board](proposals/null-approved-concept.png).

The concept board was generated with the built-in image-generation tool. Its prompt is preserved in [prompt.txt](proposals/prompt.txt). Production geometry is implemented as native SVG/vector paths and rendered deterministically; it does not depend on resampling the concept board.

- `null-app-icon.svg` / `.png`: muted-blue square application mark.
- `null-mark.svg`: transparent graphite symbol.
- `null-lockup-dark.svg`: dark lettering for light backgrounds.
- `null-lockup-light.svg`: light lettering for dark backgrounds.

Palette: graphite `#090B0D`, off-white `#F1F3F5`, muted blue `#A5B8D0`. No yellow/amber branding. Wordmark lettering is outlined geometry, with no external font dependency. Application text keeps the approved bundled fonts.

Run `scripts/build-branding.ps1` on Windows to regenerate SVG masters, PNG assets, Android density/adaptive/monochrome icons, and the Windows multi-resolution ICO. Android adaptive foreground uses platform safe-area scaling. AppImage packaging consumes the 512px brand icon. UI brand imagery is decorative next to the accessible NULL text.
