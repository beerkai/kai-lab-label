# PPLB notları — Argox OS-214 plus

> PPLB, Eltron/Zebra **EPL2** ile büyük ölçüde uyumludur. Aşağıdakiler EPL2 bilgisine dayanır;
> ✅ işaretli olanlar gerçek yazıcıda doğrulanmıştır. Kaynak: Argox "PPLB Programmer's Manual".

## Yazıcı
| Özellik | Değer |
|---|---|
| Çözünürlük | 203 dpi (8 dot/mm) |
| Ortam genişliği | 25.4–110 mm |
| Baskı genişliği | ~104 mm → `q` en fazla ~832 |
| Diller | PPLA, PPLB (bazı sürümlerde PPLZ) |
| Arayüz | USB 2.0, RS-232, paralel |

Aktif dili öğrenmek: yazıcı kapalıyken **FEED** basılı tut → aç → self-test etiketi.

## Kullandığımız komutlar
| Komut | Anlam | Not |
|---|---|---|
| `N` | Görüntü tamponunu temizle | Her etiketin başında |
| `q<w>` | Etiket genişliği (dot) | |
| `Q<h>,<gap>` | Etiket boyu, boşluk (dot) | Sürekli rulo: gap = 0 |
| `S<n>` | Hız | Geçerli aralık doğrulanacak |
| `D<0-15>` | Koyuluk | |
| `ZT` / `ZB` | Üstten / alttan bas | |
| `R<x>,<y>` | Referans noktası (kalibrasyon) | |
| `GW<x>,<y>,<bayt>,<satır>,<veri>` | Ham bitmap | Varsayılan: **0 biti = siyah** (doğrulanacak) |
| `P<n>` | n kopya bas | |

## Ham konsol için örnekler
```
N
q800
Q400,24
A40,40,0,4,1,1,N,"metin"        ← A x,y,dönüş,font,yatay_çarpan,dikey_çarpan,N/R,"veri"
B40,150,0,1,2,6,100,B,"KAI0001" ← B x,y,dönüş,tür(1=Code128),dar,geniş,yükseklik,B=metinli,"veri"
P1
```
Diğer: `U` (ayarları yazdır?), `xa` (otomatik boy algılama?) — doğrulanacak.

## Doğrulama günlüğü
| Tarih | Test | Sonuç |
|---|---|---|
| | Konsol "Merhaba" | |
| | Test deseni (GW) | |
| | GW kutupluluğu | |
| | CRLF / LF | |
| | Koparma konumu (`<STX>f`) | |
