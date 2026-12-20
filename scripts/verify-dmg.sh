#!/usr/bin/env bash
# Gerçek DMG: hdiutil, marka arka planı, Applications symlink, ikon konumları.
# Finder penceresi açılırsa dmg-finder.png yazılır. Açılmazsa dosya boyutu yine raporlanır.
set -euo pipefail
cd "$(dirname "$0")/.."

OUT_DIR="${1:-screenshots-out}"
VERSION="${2:-1.2.2}"
mkdir -p "$OUT_DIR"
INFO="$OUT_DIR/dmg-info.txt"

chmod +x scripts/make-dmg.sh
scripts/make-dmg.sh "$VERSION"

DMG="dist/KaiLabel-${VERSION}.dmg"
if [[ ! -f "$DMG" ]]; then
  echo "DMG yok: $DMG" | tee "$INFO" >&2
  exit 1
fi

BYTES=$(stat -f%z "$DMG")
{
  echo "file=$(basename "$DMG")"
  echo "path=$DMG"
  echo "bytes=$BYTES"
} > "$INFO"

MOUNT=""
cleanup() {
  if [[ -n "${MOUNT}" ]]; then
    hdiutil detach "$MOUNT" >/dev/null 2>&1 || hdiutil detach "$MOUNT" -force >/dev/null 2>&1 || true
  fi
}
trap cleanup EXIT

MOUNT="$(hdiutil attach -readonly -noverify -noautoopen "$DMG" | awk -F'\t' '/\/Volumes\// {print $NF; exit}')"
echo "mount=${MOUNT}" >> "$INFO"

fail=0
if [[ -L "$MOUNT/Applications" ]]; then
  echo "applications=symlink:$(readlink "$MOUNT/Applications")" >> "$INFO"
else
  echo "applications=MISSING" >> "$INFO"
  fail=1
fi
if [[ -d "$MOUNT/KaiLabel.app" ]]; then
  echo "app=KaiLabel.app" >> "$INFO"
else
  echo "app=MISSING" >> "$INFO"
  fail=1
fi
if [[ -f "$MOUNT/.background/background.png" ]]; then
  echo "background=yes bytes=$(stat -f%z "$MOUNT/.background/background.png")" >> "$INFO"
else
  echo "background=MISSING" >> "$INFO"
  fail=1
fi

POS=$(osascript <<'APP' 2>>"$INFO" || true
tell application "Finder"
  tell disk "KaiLabel"
    open
    delay 1.5
    set w to container window
    set p1 to position of item "KaiLabel.app" of w
    set p2 to position of item "Applications" of w
    return (item 1 of p1 as string) & "," & (item 2 of p1 as string) & " " & (item 1 of p2 as string) & "," & (item 2 of p2 as string)
  end tell
end tell
APP
)
echo "positions=${POS:-unread}" >> "$INFO"

swift -e '
import Cocoa
let out = CommandLine.arguments[1]
let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
for w in list {
    let owner = (w[kCGWindowOwnerName as String] as? String) ?? ""
    let name = (w[kCGWindowName as String] as? String) ?? ""
    let id = (w[kCGWindowNumber as String] as? Int) ?? 0
    let layer = (w[kCGWindowLayer as String] as? Int) ?? 0
    let hay = (owner + " " + name).lowercased()
    let match = hay.contains("kai") || (hay.contains("finder") && hay.contains("label"))
    if layer == 0, id != 0, match {
        fputs("finder-window id=\(id) owner=\(owner) name=\(name)\n", stderr)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        p.arguments = ["-x", "-o", "-l", "\(id)", out]
        try? p.run()
        p.waitUntilExit()
        if p.terminationStatus == 0 { exit(0) }
    }
}
exit(1)
' "$OUT_DIR/dmg-finder.png" 2>>"$INFO" || echo "finder-shot=unavailable" >> "$INFO"

if [[ -f "$OUT_DIR/dmg-finder.png" ]]; then
  echo "finder-shot=dmg-finder.png bytes=$(stat -f%z "$OUT_DIR/dmg-finder.png")" >> "$INFO"
fi

cat "$INFO"
if [[ "$fail" -ne 0 ]]; then
  exit 1
fi
