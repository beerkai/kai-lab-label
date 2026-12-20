#!/usr/bin/env bash
# macos-15 runner'da KaiLabel.app'i açıp Bas / Tasarla ekran görüntülerini üretir.
# Kullanım: scripts/screenshots.sh [çıktı-klasörü]
set -euo pipefail

cd "$(dirname "$0")/.."
OUT="${1:-screenshots-out}"
mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"
APP="${APP:-dist/KaiLabel.app}"
BIN="$APP/Contents/MacOS/KaiLabel"

if [[ ! -x "$BIN" ]]; then
  echo "▶︎ Uygulama yok, derleniyor…"
  chmod +x scripts/bundle.sh
  scripts/bundle.sh "${VERSION:-1.2.2}" "${BUILD:-1}"
fi

xattr -cr "$APP" 2>/dev/null || true

# Açık renk görünüm (tasarım ışık tema)
defaults write com.kaidept.kailabel AppleInterfaceStyle -string "Light" 2>/dev/null || true
defaults write -g AppleInterfaceStyleSwitchesAutomatically -bool false 2>/dev/null || true
# Bazı runner'larda Dark mode varsayılan olabilir; süreç içi NSApp.appearance da set edilir.

echo "▶︎ Snapshot kancası ile başlatılıyor → $OUT"
# Önceki koşunun kalıntısı olmasın
rm -f "$OUT/READY" "$OUT/DONE" "$OUT/ERROR.txt" "$OUT/launch.log"
# GUI uygulaması arka planda; ev klasöründe şablonlar ilk açılışta oluşur.
# stderr dosyaya gidince tamponlu kalabiliyor; Swift çıktısı hemen yazılsın.
export NSUnbufferedIO=YES
KAILABEL_SNAPSHOT_DIR="$OUT" "$BIN" >"$OUT/app.log" 2>&1 &
PID=$!
echo "pid=$PID"

# Bütün sheet'ler bitene kadar bekle. 90 sn yetmeyince süreç onboarding-dark
# yazılmadan öldürülüyordu; koyu karşılama karesi bu yüzden eksik kalıyordu.
for i in $(seq 1 180); do
  if [[ -f "$OUT/READY" ]]; then
    echo "READY after ${i}s"
    break
  fi
  if ! kill -0 "$PID" 2>/dev/null; then
    echo "uygulama erken çıktı (t=${i}s)"
    break
  fi
  sleep 1
done

if [[ -f "$OUT/ERROR.txt" ]]; then
  echo "snapshot ERROR:" >&2
  cat "$OUT/ERROR.txt" >&2
fi

# Çökme raporu (SIGTRAP log'a düşmeyebilir).
if ! kill -0 "$PID" 2>/dev/null; then
  sleep 2
  report_dir="$HOME/Library/Logs/DiagnosticReports"
  if [[ -d "$report_dir" ]]; then
    find "$report_dir" -name 'KaiLabel*' -mmin -5 -print -exec cp {} "$OUT/" \; || true
  fi
fi
if [[ -f "$OUT/launch.log" ]]; then
  echo "launch.log:" >&2
  cat "$OUT/launch.log" >&2 || true
fi

# Canlı masaüstü / pencere yakalama (Ekran Kaydı izni yoksa boş/siyah olabilir).
echo "▶︎ screencapture deneniyor…"
screencapture -x "$OUT/desktop.png" || true

# Pencere id: CGWindowList (pencere adı izin olmadan boş gelebilir; sahip adına bak)
swift -e '
import Cocoa
let out = CommandLine.arguments[1]
let wanted = ["KaiLabel", "kai lab"]
let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
var ids: [Int] = []
for w in list {
    let owner = (w[kCGWindowOwnerName as String] as? String) ?? ""
    let name  = (w[kCGWindowName as String] as? String) ?? ""
    let layer = (w[kCGWindowLayer as String] as? Int) ?? 0
    let id    = (w[kCGWindowNumber as String] as? Int) ?? 0
    let hay = (owner + " " + name).lowercased()
    if layer == 0, id != 0, wanted.contains(where: { hay.contains($0.lowercased()) }) {
        ids.append(id)
        fputs("window id=\(id) owner=\(owner) name=\(name)\n", stderr)
    }
}
if let id = ids.first {
    let dest = out + "/window-live.png"
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
    p.arguments = ["-x", "-l", "\(id)", dest]
    try p.run(); p.waitUntilExit()
}
' "$OUT" 2>>"$OUT/app.log" || true

# Uygulamayı kapat
touch "$OUT/DONE"
if kill -0 "$PID" 2>/dev/null; then
  # kanca DONE görünce terminate eder; olmazsa zorla
  for i in $(seq 1 10); do
    kill -0 "$PID" 2>/dev/null || break
    sleep 0.5
  done
  kill "$PID" 2>/dev/null || true
  wait "$PID" 2>/dev/null || true
fi

# İkon kanıtı (maskeli 1024 + gri zemin + icns'ten sips)
if [[ -f Resources/Icon/AppIcon-1024-masked.png ]]; then
  cp Resources/Icon/AppIcon-1024-masked.png "$OUT/app-icon-1024.png"
fi
if [[ -f Resources/Icon/AppIcon-proof.png ]]; then
  cp Resources/Icon/AppIcon-proof.png "$OUT/app-icon-proof.png"
fi
if [[ -f Resources/AppIcon.icns ]]; then
  cp Resources/AppIcon.icns "$OUT/AppIcon.icns"
  sips -s format png Resources/AppIcon.icns --out "$OUT/app-icon-icns.png" >/dev/null || true
fi

echo "▶︎ Üretilen dosyalar:"
ls -la "$OUT"
fail=0
for f in bas.png tasarla.png oge.png alanlar.png etiket.png barkod.png toplu-bas.png urun-secici.png bas-1024.png tasarla-1024.png bas-dark.png tasarla-dark.png alanlar-dark.png etiket-dark.png urun-secici-dark.png bas-dark-1024.png tasarla-dark-1024.png popover-1024.png hizli-bas.png katalog.png katalog-dark.png sekil.png sekil-dark.png gecmis.png gecmis-dark.png kalibrasyon-boy.png kalibrasyon-bosluk.png kalibrasyon-ofset.png kalibrasyon-koyuluk.png kalibrasyon-gelismis.png sablon-klasor.png sablon-klasor-dark.png kisayol.png kisayol-dark.png hakkinda.png hakkinda-dark.png yenilikler.png yenilikler-dark.png onboarding.png onboarding-dark.png dmg.png kargo-bos.png kargo.png kargo-etiket.png baski-turu.png konsol.png konsol-koparma.png ayarlar-koparma.png; do
  if [[ -f "$OUT/$f" ]]; then
    sz=$(wc -c < "$OUT/$f" | tr -d ' ')
    echo "$f $sz bytes"
    if [[ "$sz" -lt 20000 ]]; then echo "$f çok küçük" >&2; fail=1; fi
  else
    echo "$f EKSİK" >&2
    fail=1
  fi
done
for f in app-icon-1024.png app-icon-proof.png; do
  if [[ -f "$OUT/$f" ]]; then
    sz=$(wc -c < "$OUT/$f" | tr -d ' ')
    echo "$f $sz bytes"
    if [[ "$sz" -lt 5000 ]]; then echo "$f çok küçük" >&2; fail=1; fi
  else
    echo "$f EKSİK" >&2
    fail=1
  fi
done
if [[ "$fail" -ne 0 ]]; then
  echo "uyarı: snapshot veya ikon eksik; app.log:" >&2
  tail -80 "$OUT/app.log" >&2 || true
fi
# DMG, eksik kare olsa da üretilir ve artifakta girer. Eksik kare işi yine düşürür.
echo "▶︎ DMG doğrulanıyor…"
chmod +x scripts/verify-dmg.sh
if ! scripts/verify-dmg.sh "$OUT" "1.2.2"; then
  echo "DMG doğrulaması başarısız" >&2
  fail=1
fi
if [[ ! -s "$OUT/dmg-info.txt" ]]; then
  echo "dmg-info.txt EKSİK" >&2
  fail=1
fi
if [[ ! -f "$OUT/dmg-finder.png" ]]; then
  echo "dmg-finder.png EKSİK" >&2
  fail=1
else
  sz=$(wc -c < "$OUT/dmg-finder.png" | tr -d ' ')
  echo "dmg-finder.png $sz bytes"
  if [[ "$sz" -lt 10000 ]]; then echo "dmg-finder.png çok küçük" >&2; fail=1; fi
fi
if [[ "$fail" -ne 0 ]]; then
  exit 1
fi
echo "✅ ekran görüntüleri hazır"
