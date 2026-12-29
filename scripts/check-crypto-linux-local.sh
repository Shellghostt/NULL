#!/usr/bin/env bash
set -euo pipefail
export PATH="/mnt/d/Developer/NULL/linux/flutter/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
export PUB_CACHE=/mnt/d/Developer/NULL/cache/pub-linux
export TMPDIR="${HOME}/.cache/null-foundation-tmp"
export XDG_CACHE_HOME=/mnt/d/Developer/NULL/cache/linux
export FLUTTER_SUPPRESS_ANALYTICS=true
mkdir -p "$TMPDIR" /mnt/d/Developer/NULL/linux-crypto-checkout
tar -xf /mnt/d/Developer/NULL/linux-crypto-source.tar -C /mnt/d/Developer/NULL/linux-crypto-checkout
cd /mnt/d/Developer/NULL/linux-crypto-checkout/packages/core
dart pub get --enforce-lockfile
dart analyze
dart test --reporter expanded
cd ../../app
flutter pub get --enforce-lockfile
flutter analyze
flutter test --reporter expanded
xvfb-run -a flutter test integration_test -d linux --reporter expanded
