#!/usr/bin/env bash
# Offline packaging from a verified Flutter bundle and approved pinned tool.
set -euo pipefail
if [ "$#" -ne 4 ]; then
  echo 'Usage: build-appimage.sh <bundle> <pinned-appimagetool> <output> <version>' >&2
  exit 2
fi
bundle=$(realpath "$1")
tool=$(realpath "$2")
mkdir -p "$3"
output=$(realpath "$3")
version=$4
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || exit 2
repo=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
printf '%s  %s\n' 'ed4ce84f0d9caff66f50bcca6ff6f35aae54ce8135408b3fa33abfc3cb384eb0' "$tool" | sha256sum --check --status
test -f "$bundle/null_vault"
test -f "$bundle/data/icudtl.dat"
test -d "$bundle/lib"
appdir=$(mktemp -d "$output/AppDir.XXXXXX")
toolwork=$(mktemp -d "$output/tool.XXXXXX")
cp -a "$bundle/." "$appdir/"
cp "$repo/packaging/linux/AppRun" "$appdir/AppRun"
cp "$repo/packaging/linux/NULL.desktop" "$appdir/NULL.desktop"
cp "$repo/design/branding/null-app-icon.png" "$appdir/null.png"
mkdir -p "$appdir/licenses"
cp "$repo/LICENSE" "$appdir/licenses/NULL-LICENSE.txt"
cp "$repo/packaging/licenses/"*.txt "$appdir/licenses/"
chmod +x "$appdir/AppRun" "$appdir/null_vault" "$tool"
# Derive the runtime from this exact verified AppImage. No latest-runtime fetch.
offset=$("$tool" --appimage-offset)
[[ "$offset" =~ ^[0-9]+$ ]] && [ "$offset" -gt 0 ] && [ "$offset" -lt "$(stat -c %s "$tool")" ]
head -c "$offset" "$tool" > "$toolwork/runtime"
(cd "$toolwork" && "$tool" --appimage-extract > /dev/null)
artifact="$output/NULL-$version-linux-x86_64-preview.AppImage"
ARCH=x86_64 "$toolwork/squashfs-root/AppRun" --runtime-file "$toolwork/runtime" "$appdir" "$artifact"
chmod +x "$artifact"
verify=$(mktemp -d "$output/verify.XXXXXX")
(cd "$verify" && "$artifact" --appimage-extract > /dev/null)
while IFS= read -r -d '' original; do
  relative=${original#"$bundle"/}
  cmp "$original" "$verify/squashfs-root/$relative"
done < <(find "$bundle" -type f -print0)
(cd "$output" && sha256sum "$(basename "$artifact")" > SHA256SUMS)
echo 'Preview AppImage built and extracted runtime files verified. Staging retained for review.'
