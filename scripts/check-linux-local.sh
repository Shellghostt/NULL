#!/usr/bin/env bash
# Supplementary WSL check. Uses a source snapshot, never the Windows build tree.
set -euo pipefail
export PATH="/mnt/d/Developer/NULL/linux/flutter/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
export PUB_CACHE=/mnt/d/Developer/NULL/cache/pub-linux
# The Ubuntu VHD is on D:. Use its native filesystem for temporary FIFOs;
# Windows-mounted /mnt/d does not implement mkfifo used by GNU Make.
export TMPDIR="${HOME}/.cache/null-foundation-tmp"
export XDG_CACHE_HOME=/mnt/d/Developer/NULL/cache/linux
export FLUTTER_SUPPRESS_ANALYTICS=true

mkdir -p "$PUB_CACHE" "$TMPDIR" "$XDG_CACHE_HOME" /mnt/d/Developer/NULL/linux-checkout
tar -xf /mnt/d/Developer/NULL/linux-source.tar -C /mnt/d/Developer/NULL/linux-checkout
flutter --disable-analytics
flutter --version
cd /mnt/d/Developer/NULL/linux-checkout/packages/core
dart pub get --enforce-lockfile
dart analyze
dart test --reporter expanded
cd ../../app
flutter pub get --enforce-lockfile
flutter analyze
flutter test --reporter expanded
xvfb-run -a flutter test integration_test/foundation_test.dart -d linux --reporter expanded
flutter build linux --release
