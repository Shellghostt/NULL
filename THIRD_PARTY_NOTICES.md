# Third-party notices

NULL's [MIT license](LICENSE) covers original project code, not dependencies or copied upstream files. Retain applicable notices when distributing source or binaries.

| Component | Notice / source |
| --- | --- |
| Host Grotesk | [Bundled SIL OFL 1.1](app/assets/fonts/HostGrotesk-OFL.txt) |
| Atkinson Hyperlegible Mono | [Bundled SIL OFL 1.1](app/assets/fonts/AtkinsonHyperlegibleMono-OFL.txt) |
| Vendored frontend-design guidance | [Apache 2.0 license](.agents/skills/frontend-design/LICENSE.txt); development guidance, not runtime code |
| Flutter, Dart and pub dependencies | Keep generated `NOTICES.Z` in the app runtime's `flutter_assets/`. A readable notice collection is bundled under [app/assets/legal](app/assets/legal/DEPENDENCY-NOTICES.txt), alongside NULL and font licenses. Exact packages are pinned in [app/pubspec.lock](app/pubspec.lock) and [core/pubspec.lock](packages/core/pubspec.lock). |
| Native sodium / SQLite | Retain resolved distribution notices and generated dependency notices. [libsodium license](https://github.com/jedisct1/libsodium/blob/master/LICENSE), [SQLite copyright](https://www.sqlite.org/copyright.html). |
| Rust dependencies | Exact versions in [Cargo.lock](server/Cargo.lock); retain each resolved crate's applicable license files when distributing the server. |
| Wrangler / JavaScript tooling | Resolved in [package-lock.json](server/package-lock.json); their licenses remain separate. |
| Packaging tools/runtime | Pins in [toolchain.json](packaging/toolchain.json); retained texts in [packaging/licenses](packaging/licenses/APPIMAGE-RUNTIME-LICENSE.txt). The embedded AppImage runtime is `caf24f9`; preview assets include its source, libfuse 3.15.0 and squashfuse 0.5.2 inputs/build instructions. Inno Setup retains its original notices. |

The approved logo concept was image-generated; native geometry is in [branding](design/branding/README.md). No exclusivity/trademark clearance is claimed. Platform names identify their respective owners.

This notice map is not a completed binary redistribution audit. A full resolved inventory and applicable license texts for final artifacts remain a release gate. Never remove generated notices from runtime bundles.
