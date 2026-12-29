#!/usr/bin/env bash
# Supplementary WSL build using existing SDK/cache on D:, not release acceptance.
set -euo pipefail
export PATH=/mnt/d/Developer/NULL/linux/flutter/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export PUB_CACHE=/mnt/d/Developer/NULL/cache/pub-linux
export TMPDIR="$HOME/.cache/null-foundation-tmp"
export XDG_CACHE_HOME=/mnt/d/Developer/NULL/cache/linux
export FLUTTER_SUPPRESS_ANALYTICS=true
mkdir -p /mnt/d/Developer/NULL/linux-release-checkout "$TMPDIR"
tar -xf /mnt/d/Developer/NULL/linux-release-source.tar -C /mnt/d/Developer/NULL/linux-release-checkout
cd /mnt/d/Developer/NULL/linux-release-checkout/app
flutter pub get --enforce-lockfile
flutter build linux --release
version=$(sed -nE 's/^version: ([0-9]+\.[0-9]+\.[0-9]+)\+.*/\1/p' pubspec.yaml)
test -n "$version"
bash /mnt/d/PROJECTS/Null/scripts/build-appimage.sh \
  build/linux/x64/release/bundle \
  /mnt/d/Developer/NULL/release-tools/appimagetool-1.9.1-x86_64.AppImage \
  /mnt/d/PROJECTS/Null/.local/appimage "$version"
