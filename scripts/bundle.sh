#!/usr/bin/env bash
# SwiftPM çıktısını çift tıklanabilir bir .app paketine çevirir.
# GitHub Actions (macOS) üzerinde çalışır; yerelde çalıştırmak zorunlu değil.
set -euo pipefail

cd "$(dirname "$0")/.."

VERSION="${1:-0.1.0}"
BUILD="${2:-1}"
APP="dist/KaiLabel.app"

echo "▶︎ Universal (arm64 + x86_64) release derleniyor…"
swift build -c release --arch arm64 --arch x86_64
BIN_DIR="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)"

if [[ "$(uname)" == "Darwin" ]]; then
  echo "▶︎ Uygulama ikonu…"
  chmod +x scripts/make-icon.sh
  scripts/make-icon.sh
fi

echo "▶︎ .app paketi oluşturuluyor…"
rm -rf dist
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/KaiLabel" "$APP/Contents/MacOS/KaiLabel"
cp Resources/Info.plist "$APP/Contents/Info.plist"
if [ -f Resources/AppIcon.icns ]; then
  cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
  /usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string AppIcon" "$APP/Contents/Info.plist" || true
fi
if [ -f Resources/Icon/AppIcon-1024-masked.png ]; then
  cp Resources/Icon/AppIcon-1024-masked.png "$APP/Contents/Resources/AppIcon-1024.png"
fi
# Space Grotesk (OFL) — Theme.registerFonts() açılışta Contents/Resources/Fonts'tan kaydeder
if [ -d Resources/Fonts ]; then
  mkdir -p "$APP/Contents/Resources/Fonts"
  cp Resources/Fonts/* "$APP/Contents/Resources/Fonts/"
fi
# SwiftPM kaynak paketleri (varsa)
find "$BIN_DIR" -maxdepth 1 -name "*.bundle" -exec cp -R {} "$APP/Contents/Resources/" \;

/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD" "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleName KaiLabel" "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleDisplayName KaiLabel" "$APP/Contents/Info.plist"

echo "▶︎ Ad-hoc imzalanıyor…"
codesign --force --deep --sign - "$APP"
codesign --verify --verbose "$APP"

echo "▶︎ Zip…"
(cd dist && ditto -c -k --keepParent KaiLabel.app "KaiLabel-$VERSION.zip")
echo "✅ dist/KaiLabel-$VERSION.zip"
