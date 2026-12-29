#!/usr/bin/env bash
# Headless launch only: no user vault, installer execution or publication.
set -euo pipefail
test "$#" -eq 1
artifact=$(realpath "$1")
work=$(mktemp -d "${TMPDIR:-/tmp}/null-appimage-check.XXXXXX")
mkdir -p "$work/extracted"
(cd "$work/extracted" && "$artifact" --appimage-extract > /dev/null)
export XDG_DATA_HOME="$work/data"
export XDG_CONFIG_HOME="$work/config"
export XDG_CACHE_HOME="$work/cache"
mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
set +e
timeout 10s xvfb-run -a "$work/extracted/squashfs-root/AppRun" > "$work/launch.log" 2>&1
result=$?
set -e
if [ "$result" -ne 124 ]; then
  echo "Isolated AppImage launch ended unexpectedly: $result" >&2
  exit 1
fi
echo 'AppImage extracted and survived an isolated 10-second Xvfb launch.'
