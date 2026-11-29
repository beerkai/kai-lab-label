#!/usr/bin/env bash
# İmzası olmayan DMG. Uygulama + Applications kısayolu, Theme renklerinde arka plan.
# Kullanım: scripts/make-dmg.sh <sürüm>
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${1:-1.0.0}"
APP="dist/KaiLabel.app"
OUT="dist/KaiLabel-${VERSION}.dmg"
VOL="KaiLabel"

if [[ ! -d "$APP" ]]; then
  echo "Önce .app paketi gerekli: $APP" >&2
  exit 1
fi

STAGE="$(mktemp -d)"
BG="$STAGE/.background"
mkdir -p "$BG"
cp -R "$APP" "$STAGE/KaiLabel.app"
ln -s /Applications "$STAGE/Applications"

if [[ "$(uname)" == "Darwin" ]]; then
  swiftc -O scripts/dmg-background.swift -o "$STAGE/dmg-background"
  "$STAGE/dmg-background" "$BG/background.png"
  rm -f "$STAGE/dmg-background"
fi

TMP="dist/kailabel-rw.dmg"
rm -f "$TMP" "$OUT"
hdiutil create -volname "$VOL" -srcfolder "$STAGE" -ov -format UDRW "$TMP" >/dev/null

MOUNT="$(hdiutil attach -readwrite -noverify -noautoopen "$TMP" | awk -F'\t' '/\/Volumes\// {print $NF; exit}')"
if [[ -n "${MOUNT:-}" && -d "$MOUNT" ]]; then
  mkdir -p "$MOUNT/.background"
  cp "$BG/background.png" "$MOUNT/.background/background.png" 2>/dev/null || true
  osascript <<APPLESCRIPT || true
tell application "Finder"
  tell disk "$VOL"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    try
      set sidebar width of container window to 0
    end try
    -- İçerik 640×480. Başlık çubuğu 28 pt; araç çubuğu ve durum çubuğu gizli.
    set the bounds of container window to {200, 120, 840, 628}
    set viewOptions to the icon view options of container window
    set arrangement of viewOptions to not arranged
    set icon size of viewOptions to 96
    set background picture of viewOptions to file ".background:background.png"
    set position of item "KaiLabel.app" of container window to {180, 198}
    set position of item "Applications" of container window to {460, 198}
    close
    open
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    try
      set sidebar width of container window to 0
    end try
    set the bounds of container window to {200, 120, 840, 628}
    set position of item "KaiLabel.app" of container window to {180, 198}
    set position of item "Applications" of container window to {460, 198}
    update without registering applications
    delay 1
    close
  end tell
end tell
APPLESCRIPT
  hdiutil detach "$MOUNT" >/dev/null || true
fi

hdiutil convert "$TMP" -format UDZO -ov -o "$OUT" >/dev/null
rm -f "$TMP"
rm -rf "$STAGE"
echo "✅ $OUT"
