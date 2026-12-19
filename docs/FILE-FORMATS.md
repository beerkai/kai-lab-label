# Dosya formatları — açma, içe aktarma, dışa aktarma

## Kendi formatımız: `.kailabel` (karar verildi)
Etiket dünyasında herkesin kullandığı "evrensel" bir şablon formatı **yok**: NiceLabel, BarTender, ZebraDesigner,
ArgoBar'ın her biri kapalı, kendine ait bir format kullanıyor. Bu yüzden en evrensel seçim **açık ve okunabilir** bir format:

| Özellik | Seçim | Neden |
|---|---|---|
| Uzantı | `.kailabel` | Tekil, çakışmaz; Finder'da uygulamamızla açılır |
| İçerik | **UTF-8 JSON** (`LabelDocument`) | Her dilde okunur, metin editöründe açılır, git'te diff'i görünür |
| UTType | `com.kaidept.kailabel.document`, `public.json`'a uyumlu | macOS JSON olarak da tanır, Quick Look metin önizler |
| Sürüm | `formatVersion` alanı | Şema değişince geriye uyumlu okuma |
| Görseller | JSON içinde base64 | Tek dosya = kolay paylaşım. (İleride büyürse: aynı uzantı, zip paketi) |
| Birim | milimetre | Yazıcıdan/dpi'dan bağımsız; 203 ↔ 300 dpi'da aynı şablon |

Şema belgesi repoda `docs/kailabel.schema.json` olarak tutulmalı (TASK-09c) ki başka araçlar da okuyabilsin.

**Evrensel çıkışlar** bunu tamamlar: PDF ve PNG (herkes açar), `.prn` (yazıcıya doğrudan), CSV (veri).

## Açabildiğimiz / içe aktardığımız formatlar
| Uzantı | Kaynak | Durum | Yöntem |
|---|---|---|---|
| `.kailabel` | KaiLabel | ✅ | yerel format |
| `.nlbl` | NiceLabel 2017+ / Loftware, ZebraDesigner 3 | 🔶 en iyi çaba | ZIP içinde XML + görseller → `LabelDocument`'e çevir |
| `.lbl` | NiceLabel 6 ve öncesi (eski) | ❌ doğrudan değil | Kapalı ikili format. Yol: NiceLabel'da aç → **Farklı Kaydet .nlbl** (yeni sürümse) ya da **Dosyaya yazdır → .prn** |
| `.prn` | Herhangi bir Windows etiket programının "dosyaya yazdır" çıktısı | 🔶 | PPLB/EPL komutlarını çözümle: `A` metin, `B` barkod, `b` QR, `LO`/`X` çizgi-kutu, `GW` görsel → öğeler |
| `.pdf` `.png` `.jpg` | taranmış / dışa aktarılmış etiket | ✅ | Altlık görsel. PDF, öğenin yazıcı noktası ölçüsünde vektörden çizilir (203 dpi, varsayılan eşik). Kargo bırakınca Kargo sekmesi açılır, 100×140 seçilir, direkt termal olur, içerik kırpılır, yataysa 90° sola döner, 2 mm pay kalır. Şablon listesine yazılmaz. |
| `.csv` | Excel vb. | TASK-04 | toplu baskı verisi |

### Neden `.prn` önemli
Windows'taki NiceLabel şablonunu yazıcı sürücüsü üzerinden "dosyaya yazdır" ile kaydedersen, çıkan dosya **Argox'un
anladığı PPLB komutları** olur. Bu, hangi NiceLabel sürümü olursa olsun çalışan evrensel yedek yoldur:
- Sürücü metinleri yazıcı fontuyla gönderdiyse → düzenlenebilir metin/barkod öğeleri çıkar.
- Sürücü her şeyi grafik (`GW`) gönderdiyse → en azından birebir görsel altlık çıkar, üstüne yeniden kurulur.

## NiceLabel `.nlbl` içe aktarıcı (TASK-09)
1. **Örnekler:** Kişisel veri içermeyen 2–3 `.nlbl` dosyasını `Samples/nicelabel/` altına koy.
2. **Keşif:** ZIP'i aç, dosya listesini ve XML ağacını `docs/NICELABEL-FORMAT.md`'ye yaz
   (etiket boyutu, birim, öğe türleri, değişkenler, fontlar, gömülü görseller).
   - Bazı `.nlbl` dosyaları (ör. ZebraDesigner) **şifreli ZIP** olabilir → açılamıyorsa kullanıcıya `.prn` yolunu öner.
3. **Eşleme:**
   | NiceLabel | KaiLabel |
   |---|---|
   | Text / Paragraph | `.text` |
   | Barcode (Code128, EAN-13, QR) | `.barcode` / `.qr` |
   | Line, Rectangle | `.line`, `.rect` |
   | Picture | `.image` |
   | Variable (prompted) | `TemplateField` (Bas ekranında sorulan alan) |
   | Counter variable | `{{seri}}` |
   | Date/time function | `{{tarih:…}}` |
4. **Rapor:** içe aktarma sonunda bir özet sayfası — "12 öğe aktarıldı, 2 öğe desteklenmiyor (RFID, formül)".
   Desteklenmeyen öğeler kaybolmaz, kilitli görsel olarak eklenir.
5. Kod: `Sources/LabelImport/` (yeni hedef, `LabelCore`'a bağımlı). ZIP için Foundation yeterli değil →
   `ZIPFoundation` (MIT) paketi eklenebilir.

## Dışa aktarma
| Format | Kullanım |
|---|---|
| `.kailabel` | paylaşma / yedek |
| PDF (gerçek mm ölçüsünde) | başka yazıcıdan basma, müşteriye gönderme |
| PNG (203/300 dpi, 1-bit veya gri) | dokümantasyon, web |
| `.prn` (PPLB) | yazıcıya başka bilgisayardan gönderme, hata ayıklama |
