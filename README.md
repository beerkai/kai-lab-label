<p align="center">
  <img src="docs/assets/icon-256.png" width="96" alt="KaiLabel">
</p>

<h1 align="center">KaiLabel</h1>

<p align="center">
  Argox termal yazıcılar için native macOS etiket tasarım ve baskı uygulaması.<br>
  A native macOS label designer and printer for Argox thermal printers.
</p>

<p align="center">
  <a href="https://github.com/beerkai/kai-lab-label/releases/latest"><img alt="sürüm" src="https://img.shields.io/github/v/release/beerkai/kai-lab-label?label=s%C3%BCr%C3%BCm"></a>
  <img alt="macOS 14 veya üstü" src="https://img.shields.io/badge/macOS-14%2B-111111">
  <img alt="Swift 5.9" src="https://img.shields.io/badge/Swift-5.9-F05138">
  <a href="LICENSE"><img alt="MIT lisansı" src="https://img.shields.io/badge/lisans-MIT-1F4FD1"></a>
</p>

<p align="center">
  <strong>Uygulama arayüzü Türkçedir.</strong><br>
  The app's user interface is in Turkish.
</p>

<p align="center">
  <a href="mailto:berkay@kaidept.com">berkay@kaidept.com</a>
</p>

Etiketi milimetre cinsinden tasarla, 203 dpi'de gördüğün 1-bit görüntüyü yazıcıya gönder. Yazıcı dili **PPLA**. Sahada **Argox OS-214 plus** (firmware Ap4.04) ile denendi.

Design the label in millimetres. What you see at 203 dpi is the 1-bit image sent to the printer over **PPLA**. Tested on the **Argox OS-214 plus** (firmware Ap4.04).

## Ekran görüntüleri / Screenshots

![Bas: şablon, alanlar, adet ve yazdır / Print: template, fields, copies](docs/screenshots/bas.png)

Bas. Günlük iş: şablon, alanlar, adet, yazdır.
Print. Everyday use: template, fields, copies, print.

![Toplu: birden fazla ürün satırı / Batch: several product rows](docs/screenshots/toplu-bas.png)

Toplu. Birden fazla ürün, adet ve tarih ofseti.
Batch. Several products, quantities, and date offsets.

![Tasarla: tuval ve denetçi / Design: canvas and inspector](docs/screenshots/tasarla.png)

Tasarla. Tuval, katmanlar ve denetçi.
Design. Canvas, layers, and inspector.

## Türkçe

### Özellikler

- **Bas, Toplu, Kargo, Tasarla.** Açılışta Bas. Toplu, satır satır ürün listesi basar. Kargo, PDF bırakıp yazdırır. Tasarla, etiketin kendisini düzenler.
- **Ürün kataloğu.** Ad, barkod ve gramaj. Bas ve Toplu formundan seçilir. CSV ve JSON.
- **Logo ve görsel.** PNG, JPEG, SVG ve PDF. Eşik veya dithering ile 1-bit'e iner. PDF, 203 dpi'de vektörden çizilir.
- **Kargo etiketi.** PDF veya görseli bırak. Kargo sekmesi açılır, 100×140 mm seçilir, baskı türü direkt termal olur, beyaz kenar kırpılır, yatay içerik 90° sola döner, 2 mm pay kalır. Şablon listesine kayıt düşmez. 100×150 mm ve 100×100 mm de durur. Çok sayfa tek tek veya hepsi birden basılır.
- **Baskı türü.** Ribonlu veya direkt termal. PPLA'da değişince bir kez gönderilir.
- **Şekiller.** Çizgi, dolu veya çerçeve dikdörtgen, köşe yarıçapı.
- **Barkod ve QR.** Code 128, EAN-13, QR.
- **Yer tutucular.** `{{tarih}}`, `{{saat}}`, `{{seri}}`, `{{sira}}`, `{{adet}}`, `{{skt}}`, `{{uretim}}`, `{{urun}}`, `{{var}}`, `{{lot}}`, `{{gram}}`, `{{agirlik}}`, `{{fiyat}}`, `{{barkod}}`, `{{marka}}`, `{{not}}`. Tarih ofseti: `{{tarih+730}}`, `{{skt+365}}`, `{{tarih+6m}}`, `{{tarih+2y}}`.
- **Kalibrasyon sihirbazı.** Boy, boşluk, yatay konum, koyuluk.
- **Şablon klasörü.** `~/Documents/kai lab. label/Şablonlar`. Finder'dan `.kailabel` eklenir, paylaşılır, yedeklenir.
- **Geçmiş ve tekrar bas.** Son baskılar durur. Seri sayacı şablon başına kalır. Geçmişi sıfırlamak sayacı silmez. Toplu listede Listeyi temizle.
- **Kısayollar.** ⌘1 Bas, ⌘2 Tasarla, ⌘3 Toplu, ⌘P veya ⌘↩ yazdır, ⌘Z geri al.

Yazıcı yokken sanal yazıcı, çıktıyı `~/Documents/kai lab. label/Çıktılar` altına `.prn`, `.hex.txt` ve `.png` olarak kaydeder.

### Gereksinimler

- macOS 14 veya üstü
- Argox OS-214 plus denendi (USB, 203 dpi, PPLA, termal veya termal transfer). Başka bir PPLA yazıcıda da ham veri yolu aynıdır; her model denenmiş değildir.
- Yazıcı, Sistem Ayarları'nda bir CUPS kuyruğu olarak görünür. Uygulama `lp -o raw` kullanır.

### Kurulum

1. [Son sürümü](https://github.com/beerkai/kai-lab-label/releases/latest) indir (`KaiLabel-x.y.z.dmg`).
2. `KaiLabel.app`'i Uygulamalar klasörüne sürükle.
3. Uygulama imzasızdır. İlk açılışta Finder'da uygulamaya sağ tıkla ve **Aç** de. Alternatif:

```bash
xattr -dr com.apple.quarantine /Applications/KaiLabel.app
```

İlk açılışta örnek şablonlar `~/Documents/kai lab. label/Şablonlar` içine kopyalanır. Geçmiş ve seri sayaçları `~/Library/Application Support/kai lab. label/state.json` dosyasındadır.

### Kaynak koddan derleme

Xcode projesi yok. Swift Package Manager, Swift 5.9, macOS 14 SDK.

```bash
swift test --filter LabelCoreTests
swift build -c release
scripts/bundle.sh 1.2.1 1
```

`scripts/bundle.sh` universal (arm64 + x86_64) `.app` ve zip üretir. DMG için, paket hazırken `scripts/make-dmg.sh 1.2.1`. `LabelCore` testleri Linux'ta da çalışır. Uygulama hedefi AppKit istediği için macOS'ta derlenir. Her push'ta GitHub Actions aynı paketi üretir; `v*` etiketi bir Release açar.

### Proje yapısı

| Hedef | Ne yapar |
| --- | --- |
| `LabelCore` | Model, mm↔dot, yer tutucular, EAN-13, 1-bit bitmap, PPLA ve PPLB kodlayıcıları. Foundation dışında bağımlılığı yok. |
| `LabelRender` | CoreGraphics, CoreText ve CoreImage ile 203 dpi çizim. |
| `PrinterKit` | CUPS kuyrukları ve `lp -o raw`. |
| `KaiLabel` | SwiftUI uygulaması. |

Koordinat sol üstten başlar, birim milimetredir. Noktaya çevirme yalnızca çizimde ve kodlayıcıda yapılır.

### Lisans

[MIT](LICENSE). Copyright (c) 2026 Kai Dept. Co.

Space Grotesk yazı tipi [SIL Open Font License](Resources/Fonts/OFL.txt) altındadır.

## English

### Features

- **Print, Batch, Cargo, Design.** The app opens on Print. Batch prints one row per product. Cargo prints a dropped PDF. Design edits the label itself.
- **Product catalog.** Name, barcode, and weight, chosen from Print and Batch. CSV and JSON.
- **Logo and image.** PNG, JPEG, SVG, and PDF, reduced to 1-bit by threshold or dithering. A PDF is drawn from vectors at 203 dpi.
- **Shipping label.** Drop a PDF or image. The Cargo tab opens, selects 100×140 mm and direct thermal, crops whitespace, rotates landscape content 90° counter-clockwise, and leaves a 2 mm margin. Nothing is added to the template list. 100×150 mm and 100×100 mm remain available. Multiple pages print one by one or all at once.
- **Print type.** Ribbon or direct thermal. On PPLA it is sent once, when it changes.
- **Shapes.** Line, filled or framed rectangle, corner radius.
- **Barcode and QR.** Code 128, EAN-13, QR.
- **Placeholders.** `{{tarih}}` date, `{{saat}}` time, `{{seri}}` serial, `{{sira}}` index, `{{adet}}` quantity, `{{skt}}` best-before, `{{uretim}}` production date, `{{urun}}` product, `{{var}}` variation, `{{lot}}`, `{{gram}}`, `{{agirlik}}` weight, `{{fiyat}}` price, `{{barkod}}` barcode, `{{marka}}` brand, `{{not}}` note. Date offsets: `{{tarih+730}}`, `{{skt+365}}`, `{{tarih+6m}}`, `{{tarih+2y}}`.
- **Calibration wizard.** Length, gap, horizontal position, darkness.
- **Template folder.** `~/Documents/kai lab. label/Şablonlar`. Add, share, and back up `.kailabel` files from Finder.
- **History and reprint.** Recent jobs stay. The serial counter is kept per template. Clearing history does not reset the counter. Batch has a clear-list action.
- **Shortcuts.** ⌘1 Print, ⌘2 Design, ⌘3 Batch, ⌘P or ⌘↩ print, ⌘Z undo.

Without a printer, the virtual printer writes `.prn`, `.hex.txt`, and `.png` under `~/Documents/kai lab. label/Çıktılar`.

### Requirements

- macOS 14 or later
- Tested on the Argox OS-214 plus (USB, 203 dpi, PPLA, direct thermal or thermal transfer). The raw path is the same for another PPLA printer; not every model has been tried.
- The printer appears as a CUPS queue in System Settings. The app sends the job with `lp -o raw`.

### Install

1. Download the [latest release](https://github.com/beerkai/kai-lab-label/releases/latest) (`KaiLabel-x.y.z.dmg`).
2. Drag `KaiLabel.app` into Applications.
3. The app is unsigned. On first launch, right-click the app in Finder and choose **Open**. Or run:

```bash
xattr -dr com.apple.quarantine /Applications/KaiLabel.app
```

On first launch, sample templates are copied to `~/Documents/kai lab. label/Şablonlar`. History and serial counters live in `~/Library/Application Support/kai lab. label/state.json`.

### Build from source

There is no Xcode project. Swift Package Manager, Swift 5.9, macOS 14 SDK.

```bash
swift test --filter LabelCoreTests
swift build -c release
scripts/bundle.sh 1.2.1 1
```

`scripts/bundle.sh` produces a universal (arm64 + x86_64) `.app` and a zip. For a DMG, after the bundle exists, run `scripts/make-dmg.sh 1.2.1`. `LabelCore` tests also run on Linux. The app target needs AppKit, so it builds on macOS. GitHub Actions builds the same package on every push. A `v*` tag opens a Release.

### Project structure

| Target | Role |
| --- | --- |
| `LabelCore` | Model, mm↔dot, placeholders, EAN-13, 1-bit bitmap, PPLA and PPLB encoders. Foundation only. |
| `LabelRender` | 203 dpi drawing with CoreGraphics, CoreText, and CoreImage. |
| `PrinterKit` | CUPS queues and `lp -o raw`. |
| `KaiLabel` | The SwiftUI app. |

The origin is the top left. The model stores millimetres. Conversion to dots happens only in the renderer and the encoder.

### License

[MIT](LICENSE). Copyright (c) 2026 Kai Dept. Co.

Space Grotesk is under the [SIL Open Font License](Resources/Fonts/OFL.txt).

## Künye / Credits

kai dept. · [berkay@kaidept.com](mailto:berkay@kaidept.com)
