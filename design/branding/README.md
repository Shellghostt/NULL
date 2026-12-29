# NULL identity

The NULL identity uses a slashed-zero symbol, graphite/white wordmark and muted-blue app icon.

The concept was image-generated; current geometry is implemented as native SVG/vector paths and rendered deterministically.

- `null-app-icon.svg` / `.png`: muted-blue square application mark.
- `null-mark.svg`: transparent graphite symbol.
- `null-lockup-dark.svg`: dark lettering for light backgrounds.
- `null-lockup-light.svg`: light lettering for dark backgrounds.

Palette: graphite `#090B0D`, off-white `#F1F3F5`, muted blue `#A5B8D0`. No yellow/amber branding. Wordmark lettering is outlined geometry, with no external font dependency. Application text keeps the approved bundled fonts.

Run `scripts/build-branding.ps1` on Windows to regenerate SVG masters, PNG assets, Android density/adaptive/monochrome icons, and the Windows multi-resolution ICO. Android adaptive foreground uses platform safe-area scaling. AppImage packaging consumes the 512px brand icon. UI brand imagery is decorative next to the accessible NULL text.
