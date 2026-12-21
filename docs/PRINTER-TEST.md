# Yazıcı bağlandığında test listesi — Argox OS-214 plus

Bu liste, yazıcı USB ile bağlandığı an yapılacak ilk gerçek baskı testidir (TASK-01 + `docs/PPLB-NOTES.md`'deki
"doğrulanacak" maddeler). Her adımı yap, kutuyu işaretle, sonucu `docs/PPLB-NOTES.md` → **Doğrulama günlüğü**'ne yaz.

> **Sahada:** OS-214 plus **PPLA** (firmware **Ap4.04 080321**, termal transfer). **PPLA Merhaba** basıldı, **PPLB** basılmadı.
> v0.1.5’te normal Yazdır (bitişik HEX, `D11`, `1Y`) gerçek etikete basıldı. Bu yol kalıcıdır.
> V1–V4 artık gerekmez; Konsol’da **Gelişmiş / Teşhis** altındadır. PPLB `GW` duruyor.

> **Yazıcı olmadan ön kontrol:** yazıcı seçicide **Sanal yazıcı (dosyaya kaydet)** seçiliyken Yazdır dersen
> `~/Documents/kai lab. label/Çıktılar/<tarih>-<şablon>.prn` + `.png` oluşur. `.png`, yazıcıya gidecek 1-bit görüntüdür;
> `.prn`, **seçili dilin** baytlarıdır (varsayılan PPLA). Yanında `.hex.txt` aynı baytların hex dökümüdür.

Ayar yolları (uygulamada): **Tasarla** modu → sağ panel **Etiket** sekmesi (ölçü, boşluk, koyuluk, hız, kalibrasyon,
*Gelişmiş (yazıcı dili)* — burası PPLB satır sonu / GW kutupluluğu). Yazıcı dili (PPLA/PPLB): **Ayarlar (⌘,)** ve
üst bar yazıcı durumu. Yazıcı menüsü: **Konsol / Kalibrasyon / Yenile**.

---

## 0. Hazırlık
- [ ] Etiket rulosu takılı, ribbon (termal transfer ise) takılı, kapak kapalı, USB bağlı, yazıcı açık.
- [ ] **Self-test:** yazıcı kapalıyken **FEED** tuşunu basılı tut → aç → self-test etiketi çıkar. Etikette yazıcı dilini ve
      etiket boyu / gap bilgisini oku.
  - **Bu makine:** dil **PPLA**, firmware Ap4.04 080321. Uygulama varsayılanı da PPLA; dili değiştirmeyin.
  - **PPLB etiket çıkarsa:** yazıcı popover'ında veya Ayarlar'da dili **PPLB** yapın. Aşağıdaki 3–10. maddeler o yol içindir.
  - Not: dil = `PPLA`, etiket boyu = `50 × 50 mm`, gap = `3 mm` (sensör ölçer; komuta gap uzunluğu yazılmaz).

## 1. Yazıcıyı macOS'a ekle (TASK-01 / 1)
- [ ] **Sistem Ayarları → Yazıcılar ve Tarayıcılar → Yazıcı Ekle** → USB'de Argox OS-214 plus'ı seç (Argox macOS sürücüsü
      ya da genel sürücü; uygulama ham veri gönderdiği için ikisi de olur).
  - **Beklenen:** yazıcı listede görünür.
  - **Olmazsa:** kabloyu/portu değiştir; yazıcıyı kapat-aç; "Genel (Generic)" sürücüyü dene.

## 2. Uygulamayı aç
- [ ] `KaiLabel.app`'i Uygulamalar'a taşı; ilk açılışta **Gizlilik ve Güvenlik → Yine de Aç**.
  - **Beklenen:** uygulama **Bas** modunda açılır; üst bar sağında yazıcı noktası **yeşil** ve "… hazır".
  - **Olmazsa:** yazıcı durumuna tıkla → **Yenile**; hâlâ yoksa 1. adımı tekrarla. Sanal yazıcı seçili kalmışsa (turuncu nokta)
    popover'dan gerçek kuyruğu seç.
- [ ] Yazıcı popover'ında **Argox** kuyruğu seçili.

## 3. Konsol → "Merhaba" (TASK-01 / 2) — yazıcının kendi fontu, bitmap yok
- [ ] Yazıcı durumu → **Konsol** → hazır komut **Merhaba (metin + barkod)** → **Gönder** (⌘↩).
  - **Beklenen:** bir etiket çıkar: "kai lab. label", "OS-214 plus PPLB test" ve altında Code128 `KAI0001`.
  - **Olmazsa (hiçbir şey çıkmaz):**
    1. **CRLF satır sonu** anahtarını değiştirip tekrar gönder (3. adım aşağıda, madde 8 ile aynı).
    2. Etiket boyu uyuşmuyorsa komuttaki `q800` / `Q400,24` değerlerini gerçek etikete göre düzelt (`Q<boy>,<gap>` dot cinsinden).
    3. Kuyruk adı doğru mu? Terminal gerekmez: yazıcı durumunda **Yenile**; CUPS'ta kuyruk "duraklatılmış" ise Sistem Ayarları'ndan sürdür.
    4. Yazıcı **PPLA** modundaysa 0. adıma dön.
  - **Metin var ama kayık/kesik:** `q` (genişlik) ve `Q` (boy, gap) değerlerini etikete göre ayarla.

## 3b. Yatay konum (v0.1.6)
Normal Yazdır bitmap’i kırpmaz. Sol kenar `1Y` sütunudur (`D11` = 1 nokta). `C` komutu 0,01 inç kenar boşluğudur; gönderilmez.
`D22` (merhaba) her koordinatı 2 kat büyütür: sütun `0100` ≈ 25 mm, bu yüzden metin daha az solda görünmüştü. Üretim `D11` kalır.

Ayarlar / yazıcı popover’ı → **Etiket yatay konumu**. Varsayılan **Orta**, kafa **104 mm**: 50 mm etiket ~27 mm’den başlar.
İnce ayar X/Y ayrıca, ±0,1 mm. Eski +23 mm ince ayarı sıfırlayın; o değer kırpılan bitmap içindi, ortaya eklenince sağa kaçar.

- [ ] İnce ayar X/Y **0**, hiza **Orta**. Kestane Ihlamur’u bir kez bas. Hâlâ sola kaçıyorsa:
- [ ] **Konsol → Kafa genişliği testi** (sütun 0, 104 mm cetvel). Etikette görünen ilk numara, etiketin kafadaki başlangıcıdır (mm).
  - 0’a yakınsa hizayı **Sol** yapın. ~27 ise **Orta** doğru. Başka bir sayıysa **Özel** ve o mm.
- [ ] **Konsol → Hizalama testi**: artı, 1 mm çerçeve, kenarda 1 mm kısa / 5 mm uzun cetvel, numara 0’dan. Bu preset o anki yatay konumu `1Y` sütununa yazar. Artı etiketin ortasındaysa ayar tamam. Kenar kaçıyorsa farkı **ince ayar X**’e yazın (sağa kaçıyorsa negatif).
- [ ] V1–V4 yalnızca **Gelişmiş / Teşhis**. Yeniden basmayın.

## 3c. Eski bitmap teşhisi (v0.1.4, arşiv)
v0.1.5’te bitişik HEX basıldı. Aşağıdakiler kodda durur; normal yol değildir.

- [ ] **V1** `<STX>e` + satır satır HEX. **V2** BMP `D22`. **V3** bitişik HEX `D22`. **V4** kutu, indirme yok.

## 4. Test deseni — bitmap / GW yolu (yalnızca dil PPLB iken)
- [ ] **Dosya → Test Deseni** (ya da boş şablon ekranındaki **Test deseni bas**) → **⌘P** (Yazdır).
  - **Beklenen:** çerçeve etiketin kenarlarına oturur; sol üst ve sağ alt köşede dolu kare; "kai lab. label 🧿 test",
    "ĞÜŞİÖÇ ğüşıöç" okunur; altta EAN-13 `5901234123457`.
  - Aşağıdaki 5–7. maddeler bu etiketin hatalarını düzeltir.

## 5. GW kutupluluğu — negatif mi? (PPLB-NOTES: "0 biti = siyah")
- [ ] Zemin beyaz, çizimler siyah mı?
  - **Beklenen:** normal (zemin beyaz).
  - **Olmazsa (zemin siyah / negatif):** Tasarla → **Etiket → Gelişmiş (yazıcı dili) → "GW: 0 biti = siyah"** anahtarını
    **kapat**, yeniden bas. Çözerse varsayılanı kalıcı yap: `PrintSettings.gwZeroIsBlack` varsayılanını `false` yap
    (`Sources/LabelCore/Models.swift`) ve `docs/PPLB-NOTES.md`'ye yaz. (Komut formatına dokunulmaz.)
- Sonuç: `gwZeroIsBlack = ____`

## 6. Hizalama, boyut, kesilme
- [ ] Çerçeve dört kenarda da görünüyor; üst/alt kayma yok; etiket başlangıcı doğru.
  - **Olmazsa — sağa/aşağı kayık veya kenar kesik:** Tasarla → **Etiket → Kalibrasyon → X kaydır / Y kaydır (mm)**
    ile düzelt (PPLB `R`). Küçük adımlarla (0.5 mm) dene.
  - **Olmazsa — her etiket bir öncekinden kayıyor / boşlukta basıyor:** **Boşluk (gap)** değerini self-test'teki gap'e eşitle;
    **Konsol → Kalibrasyon** (hazır komut `xa`) ile yazıcı etiket boyunu ölçsün.
  - **Olmazsa — genişlik/yükseklik yanlış:** **Genişlik/Yükseklik (mm)** değerlerini gerçek etikete göre düzelt.
  - **Baskı yönü ters (baş aşağı):** **"Üstten bas (ZT)"** anahtarını değiştir (`ZT`/`ZB`).
- [ ] **Maks. genişlik:** `q` değeri 832 dot'u (≈104 mm) aşmıyor mu? 104 mm'den geniş etiketle denersen sağ kenar kesilir.
  - **Olmazsa:** etiket genişliğini ≤ 104 mm tut.

## 7. Koyuluk ve açıklık
- [ ] Siyahlar dolgun, ince çizgiler/EAN-13 çubukları kopmuyor.
  - **Soluk:** **Koyuluk** (0–15) artır (varsayılan 8) ve/veya **Hız**'ı düşür.
  - **Bulanık/taşkın:** Koyuluğu düşür, **Eşik** kaydırıcısını sola al (daha az siyah).
  - **Kopuk çizgi:** **Eşik**'i sağa al.

## 8. Satır sonu — CRLF mi LF mi? (PPLB-NOTES)
- [ ] Hem Konsol "Merhaba" hem test deseni **CRLF açıkken** doğru basıyor mu?
  - **Beklenen:** CRLF ile çalışır (varsayılan).
  - **Olmazsa:** Konsol'da **CRLF satır sonu**'nu kapat; test deseni için **Etiket → Gelişmiş → Satır sonu CRLF**'i kapat.
- Sonuç: `CRLF = ____`

## 9. Hız (`S`) aralığı (PPLB-NOTES)
- [ ] **Hız** 1…6 arasında dene (1, 3, 6); hata/etiket kaybı yok.
  - **Beklenen:** hepsi çalışır; yüksek hızda koyuluk düşebilir.
  - **Olmazsa:** çalışmayan değerleri not al; kılavuza göre `Stepper` aralığını `InspectorViews.swift` içinde daralt.
- Sonuç: geçerli hız aralığı `____ … ____`

## 10. Ham konsoldaki `U` ve `xa` (PPLB-NOTES)
- [ ] Konsol → **Ayarları yazdır (U)** → Gönder.
  - **Beklenen:** yazıcı ayar sayfası basar. **Olmazsa:** PPLB'de geçerli değil; notlara "geçersiz" yaz.
- [ ] Konsol → **Etiket boyu ölç / gap kalibrasyonu (`xa`)** → Gönder.
  - **Beklenen:** yazıcı birkaç etiket besleyip boyu algılar. **Olmazsa:** geçersiz; notlara yaz, yazıcı panelindeki
    gap-sensör kalibrasyonunu (self-test'teki yönteme göre) kullan.
- Sonuç: `U = ____`, `xa = ____`

## 11. Türkçe karakter ve barkod okunabilirliği (TASK-01 kabul ölçütü)
- [ ] "ĞÜŞİÖÇ ğüşıöç" tam ve doğru basıldı (bitmap yolu olduğu için font sorunu beklenmez).
- [ ] **EAN-13** `5901234123457` barkod okuyucu/telefonla **okunuyor**.
  - **Olmazsa:** **Eşik**/**Koyuluk**'u ayarla; barkod yüksekliği/genişliği yeterli mi kontrol et (modül ≥ 2 dot önerilir).
- [ ] **Code128** ve **QR** (örnek şablon) okunuyor.

## 12. Bas modu uçtan uca (TASK-UI kabul ölçütü)
- [ ] **Bas** → **Örnek Etiket** seç → "Ürün" alanını doldur → adet **12** → **Yazdır** (⌘P / ⌘↩).
  - **Beklenen:** 12 etiket, `KAI-0001 … KAI-0012` seri numaralı; buton "✓ 12 etiket gönderildi" olur.
  - **Olmazsa:** durum çubuğu/alt metindeki hatayı oku; yazıcı kuyruğu duraklatılmış olabilir.
- [ ] Uygulamayı kapat-aç → aynı şablonda **Seri başlangıç = 13** (kaldığı yerden devam).
- [ ] **Son baskılar** satırına tıkla → seri yoksa alanlar/adet hemen geri yüklenir; seri varsa **Seriye devam et** / **Aynı serileri bas** sorulur (her seferinde seçilir).
- [ ] Zorunlu alanı boşalt → input kırmızı, **Yazdır** devre dışı.

## 13. Sonuçları kaydet
- [ ] `docs/PPLB-NOTES.md` → **Doğrulama günlüğü**: tarih + Konsol "Merhaba", Test deseni (GW), GW kutupluluğu, CRLF/LF,
      hız aralığı, `U`/`xa`, `q` ≤ 832 sonuçları.
- [ ] Varsayılanlar değiştiyse (`gwZeroIsBlack`, `useCRLF`, `speed`) kodda güncelle (ayrı küçük commit, `TASK-01: …`).
- [ ] `docs/PPLB-NOTES.md`'deki ✅ işaretlerini güncelle.

## 14. v1.1.0 — baskı türü ve kargo PDF (gerçek yazıcı)

KI7 yazıcının E2PROM ayarıdır. Yanlış tür (ribon beklenirken ribon yok) her iki LED'i yakıp baskıyı durdurabilir. Kılavuz, baud komutunun güç döngüsü istediğini söyler; KI7 için bunu ayrıca dene.

- [ ] Şablon **Ribonlu**, ribon takılı. İlk PPLA baskının hex dökümünde iş `02 4B 49 37 31 0D` (`KI71`) ile başlar, ardından mevcut `IAF` grafiği gelir. Aynı türle ikinci baskıda KI **yok**.
- [ ] **Direkt termal** yap, ribonu çıkar, direkt termal etiket tak. İlk baskı `02 4B 49 37 30 0D` (`KI70`) ile başlar. Koyuluk ve hızı ayrıca not et; ribonlu ayar direkt termalde koyu veya soluk kalabilir.
- [ ] Konsol **Direkt termal (KI70)** ve **Ribonlu (KI71)** tek başına gönderilince yazıcı hata vermeden türü değiştiriyor mu, yoksa kapat-aç mı istiyor?
- [ ] 100×150 mm stokta bir kargo PDF'i. Kenarlar kayık mı, barkod çizgileri 1-2 dot ve okunuyor mu? 100×100 için aynı hiza kontrolü.
- [ ] A4 sayfadaki etiket: **İçeriğe kırp** açıkken beyaz kenar gidiyor mu, barkod eğilmeden etikete sığıyor mu?

## 15. v1.2.0 — kargo çevirici (gerçek yazıcı)

- [ ] 10×15 cm stoğa bir kargo PDF bırak. 100×150 seçildi mi, alt boşluk kırpıldı mı, yazı dik mi, kenarda ince pay var mı?
- [ ] Barkod ve karekod eşik ile okunuyor mu? 90° sağa / sola ile yön düzeltiliyor mu?
- [ ] Çok sayfalı PDF: sayfa değişiyor mu, **Her sayfa bir etiket** hepsini basıyor mu?
- [ ] 50×50 tuvale logo PDF bırakmak eski gibi öğe olarak mı duruyor?

## 16. v1.2.1 — Kargo sekmesi (gerçek yazıcı)

- [ ] Kargo sekmesine bir kargo PDF bırak. Şablon listesine yeni dosya düşmedi mi, ölçü 100×140 mü, baskı türü Direkt termal mi?
- [ ] 100×150 mm stokta bas. Boş etiket atlıyor mu? Barkod okunuyor mu?
- [ ] 100×150 ve 100×100 ölçüleri hâlâ seçiliyor mu? Ribonlu'ya alınca KI71 gidiyor mu?
- [ ] Bas sekmesine PDF bırakınca Kargo sekmesi açılıyor mu? Tasarla'da 50×50 tuvale logo PDF bırakmak eski gibi mi?

## 17. v1.2.2 — Koparma konumu (gerçek yazıcı)

PPLA `<STX>fxxx<CR>` durma noktası ve otomatik geri beslemedir (kılavuz 4. basım, A5). Varsayılan `f220`. Ayar kapalıyken komut gitmez. Açıkken ilk grafik indirmesinden sonra, ilk `<STX>L<CR>` öncesinde bir kez `<STX>n<CR><STX>O0220<CR><STX>Mxxxx<CR><STX>V0<CR><STX>c0000<CR><STX>fxxx<CR>` gider; EEPROM'a yazılmaz (A5). Aralık doğrulanacak. `<STX>Kf` Argox kılavuzunda yok. Kargo sekmesinde **Test et** kargo ölçüsünü ve direkt termal (`KI70`) kullanır.

İlk kalibrasyon:

- [ ] Yazıcıyı kapat. **FEED** basılı tutup aç → boşluk (gap) ölçümü / self-test. Etiket boyu ve gap'i not et.
- [ ] Ayarlar veya yazıcı popover'ı → **Koparma konumu**. Önce **kapalı** bırak; bir etiket bas. Durma bugünkü gibi kafada mı?
- [ ] Ayarı **aç**, mesafe **0 mm** (`f220`). **Test et** iki "TEAR TEST" basar. İlk etiket yine kafada durmalı.
- [ ] Mesafeyi küçük adımlarla artır (0,1 mm arayüz; komut ~0,25 mm). Her adımda **Test et**. Baskıdan sonra boşluk çıtaya gelene kadar artır.
- [ ] İkinci etiket kaymadan, baskı başlangıcından mı başlıyor? Kayma varsa değeri düşür veya yazıcıyı kapat-açıp `f220` dene (Konsol → **Durma noktası: varsayılan**).
- [ ] Konsol: **Durma noktası: varsayılan**, **+10 mm**, **+1 inç** (`f320`, kılavuz örneği: 1 inç geri besleme). Yazıcı hata vermeden alıyor mu?

Önerilen ilk saha değeri: ayar açık, **0 mm**, sonra 1 mm artırım. Çıta mesafesi kılavuzda yok.

- Sonuç: `tearMM = ____`, ikinci etiket kayması = ____
