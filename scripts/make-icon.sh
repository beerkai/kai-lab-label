#!/usr/bin/env bash
# macOS ikonu: 1024 kaynağı süperelips maskeye oturt, iconset üret, iconutil ile .icns yaz.
# Araçlar: swiftc, sips, iconutil (GitHub Actions macos-15). Yeni paket bağımlılığı yok.
set -euo pipefail

cd "$(dirname "$0")/.."
SRC="Resources/Icon/AppIcon-1024.png"
MASKED="Resources/Icon/AppIcon-1024-masked.png"
PROOF="Resources/Icon/AppIcon-proof.png"
ICNS="Resources/AppIcon.icns"

if [[ "$(uname)" != "Darwin" ]]; then
  echo "make-icon: yalnızca macOS (sips/iconutil). Atlanıyor."
  exit 0
fi
if [[ ! -f "$SRC" ]]; then
  echo "make-icon: kaynak yok: $SRC" >&2
  exit 1
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
# Paket kökünde swiftc, Package.swift'i derlemeye kalkmasın.
cp scripts/make-icon.swift "$TMP/make-icon.swift"
swiftc -parse-as-library -O -framework Cocoa -o "$TMP/make-icon" "$TMP/make-icon.swift"
"$TMP/make-icon" "$(pwd)/$SRC" "$(pwd)/$MASKED" "$(pwd)/$PROOF"

ICONSET="$TMP/AppIcon.iconset"
mkdir -p "$ICONSET"
# sips -z yükseklik genişlik
sips -z 16 16     "$MASKED" --out "$ICONSET/icon_16x16.png" >/dev/null
sips -z 32 32     "$MASKED" --out "$ICONSET/icon_16x16@2x.png" >/dev/null
sips -z 32 32     "$MASKED" --out "$ICONSET/icon_32x32.png" >/dev/null
sips -z 64 64     "$MASKED" --out "$ICONSET/icon_32x32@2x.png" >/dev/null
sips -z 128 128   "$MASKED" --out "$ICONSET/icon_128x128.png" >/dev/null
sips -z 256 256   "$MASKED" --out "$ICONSET/icon_128x128@2x.png" >/dev/null
sips -z 256 256   "$MASKED" --out "$ICONSET/icon_256x256.png" >/dev/null
sips -z 512 512   "$MASKED" --out "$ICONSET/icon_256x256@2x.png" >/dev/null
sips -z 512 512   "$MASKED" --out "$ICONSET/icon_512x512.png" >/dev/null
sips -z 1024 1024 "$MASKED" --out "$ICONSET/icon_512x512@2x.png" >/dev/null
iconutil -c icns "$ICONSET" -o "$ICNS"
echo "✅ $ICNS"
