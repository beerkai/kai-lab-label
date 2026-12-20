import Foundation

/// PPLA durma noktası / otomatik geri besleme.
///
/// Kaynak: Argox PPLA Programmer's Manual, 4. basım, Aralık 2000
/// (parça 49.20002.001), A5 System Level Commands, `<STX>fxxx`.
/// Aynı metin: mavis.com.tr `PPLA&PPLB.pdf` ve bilkur `ArgoxPPLA.pdf`.
///
/// Sözdizimi: `<STX>fxxx<CR>` — örnek kılavuzda `<STX>f320<CR>`.
/// Çerçeve bu uygulamanın diğer sistem komutlarıyla aynıdır: STX + gövde + CR.
///
/// Varsayılan: `f220`. `xxx` 220'den küçükse geri besleme açılmaz.
/// Örnek: `f320` → sonraki etiket biçiminden önce stok 1 inç geri gelir.
/// 320 − 220 = 100; örnek inç kipindeki 0,01 inç adımını gösterir.
/// `f` maddesi birimi yazmaz. Datamax DPL `STX f` kökeni: inç/100 veya metrikte mm/10.
/// Yazıcı `<STX>m` / `m` ile metrik kipe alınabilir. Bu uygulama `m` göndermez;
/// mm → komut, inç kipindeki 0,01 inç kabulüyle yapılır. Metrik kip: doğrulanacak.
///
/// Aralık: üç ondalık hane (`xxx`). Alt/üst sınır kılavuzda yok — doğrulanacak.
/// 220 altı geri beslemeyi kapatır. Üst sınır olarak üç hanenin tavanı 999 kullanılır.
///
/// Kalıcılık: A5 girişine göre sistem düzeyi komutlar EEPROM'a yazılmaz;
/// yazıcı yeniden açılınca veya ilgili başka komutla sıfırlanır. KI7 gibi
/// sistem ayarı değildir. Bu yüzden ayar açıkken her işin başına eklenir.
/// OS-214 plus Ap4.04 üzerinde kalıcılık sahada doğrulanacak.
///
/// Geri besleme otomatiktir: sonraki etiket biçimi gelince baskı başlangıcına döner.
/// Çok kopya / sürekli baskıda komut yalnızca ilk ve son etiket için geçerlidir.
///
/// `<STX>Kf` + 4 hane ("present distance") Datamax kılavuzundadır.
/// Argox PPLA 4. basımda `Kf` yoktur. Kullanılmaz.
///
/// `<STX>Oxxxx` baskı başlangıcıdır (varsayılan 0220); durma noktası değildir.
public enum PPLAStopPosition {
    /// Kılavuz varsayılanı. Ek besleme yokken durma, kafa hizasındaki taban.
    public static let baseValue = 220
    /// Üç hanenin tavanı. Kılavuz üst sınırı yazmaz — doğrulanacak.
    public static let maxValue = 999
    /// Ayar kapalıyken saklanan mm. Komut üretilmez.
    public static let defaultMM = 0.0
    /// Arayüz alt sınırı. Negatif ek besleme yok; 220 altı geri beslemeyi kapatır.
    public static let minMM = 0.0
    /// Arayüz üst sınırı. 50 mm ≈ 197 adım → `f417`. Çıta mesafesi kılavuzda yok.
    public static let maxMM = 50.0
    /// Arayüz adımı.
    public static let stepMM = 0.1

    /// 0,01 inç = 0,254 mm. Yalnızca inç kipi kabulü.
    public static let unitMM = 0.254

    public static func clampMM(_ mm: Double) -> Double {
        // 0,1 mm adım. Tam sayı onda bir; `n * 0.1` kayan nokta artığı bırakmasın.
        let tenths = Int((mm * 10).rounded())
        let lo = Int((minMM * 10).rounded())
        let hi = Int((maxMM * 10).rounded())
        return Double(min(hi, max(lo, tenths))) / 10
    }

    /// Ek besleme (mm) → `xxx`. 0 mm → 220. 25,4 mm → 320.
    public static func commandValue(extraMM: Double) -> Int {
        let mm = clampMM(extraMM)
        let units = Int((mm / unitMM).rounded())
        return min(maxValue, max(baseValue, baseValue + units))
    }

    /// `<STX>fxxx<CR>`.
    public static func command(extraMM: Double) -> Data {
        command(value: commandValue(extraMM: extraMM))
    }

    public static func command(value: Int) -> Data {
        let clamped = min(maxValue, max(0, value))
        let digits = String(format: "%03d", clamped)
        var data = Data([0x02])
        data.append(contentsOf: "f\(digits)".utf8)
        data.append(0x0D)
        return data
    }

    /// Ayar kapalıysa `nil` (komut yok). Açıksa her işe giden baytlar.
    public static func commandIfEnabled(enabled: Bool, extraMM: Double) -> Data? {
        enabled ? command(extraMM: extraMM) : nil
    }

    /// Komutu işin başına koyar. Grafik baytlarına dokunmaz.
    public static func prefix(_ job: Data, enabled: Bool, extraMM: Double) -> Data {
        PPLATransferSession.prefix(job, with: commandIfEnabled(enabled: enabled, extraMM: extraMM))
    }
}

/// Koparma denemesi: ince çerçeve + "TEAR TEST". İki ayrı biçim; ikincide geri besleme görülsün.
public enum TearTestPattern {
    public static func bitmap(widthMM: Double = 50, heightMM: Double = 30, dpi: Int = 203) -> MonoBitmap {
        let width = max(1, Units.dots(widthMM, dpi: dpi))
        let height = max(1, Units.dots(heightMM, dpi: dpi))
        var bitmap = MonoBitmap(width: width, height: height)
        let inset = min(Units.dots(1, dpi: dpi), min(width, height) / 2)
        let x0 = inset
        let y0 = inset
        let x1 = width - 1 - inset
        let y1 = height - 1 - inset
        if x1 >= x0, y1 >= y0 {
            for x in x0...x1 {
                bitmap.set(x: x, y: y0, black: true)
                bitmap.set(x: x, y: y1, black: true)
            }
            for y in y0...y1 {
                bitmap.set(x: x0, y: y, black: true)
                bitmap.set(x: x1, y: y, black: true)
            }
        }
        let text = "TEAR TEST"
        let scale = max(2, Units.dots(1, dpi: dpi) / 2)
        let tw = TearGlyphs.width(text, scale: scale)
        let th = 7 * scale
        let tx = max(inset + 2, (width - tw) / 2)
        let ty = max(inset + 2, (height - th) / 2)
        TearGlyphs.draw(text, x: tx, y: ty, scale: scale, into: &bitmap)
        return bitmap
    }

    /// İki etiket, her biri 1 kopya. `Q0002` tek blokta ara durmayı gizleyebilir.
    public static func pplaJob(
        widthMM: Double = 50,
        heightMM: Double = 30,
        dpi: Int = 203,
        gapMM: Double = 3,
        shift: QueueShift? = nil
    ) -> Data {
        let bitmap = bitmap(widthMM: widthMM, heightMM: heightMM, dpi: dpi)
        var setup = PPLAEncoder.Setup(
            widthDots: bitmap.width,
            heightDots: bitmap.height,
            gapDots: Units.dots(gapMM, dpi: dpi),
            density: 8,
            speed: 3
        )
        if let shift {
            setup.offsetXDots = PrintPlacement.columnDots(labelWidthMM: widthMM, shift: shift, dpi: dpi)
            setup.offsetYDots = PrintPlacement.pplaRowDots(templateYDots: 0, fineYMM: shift.yMM, dpi: dpi)
        }
        var job = PPLAEncoder().job([(bitmap, 1), (bitmap, 1)], setup: setup)
        if let shift {
            job = PPLAStopPosition.prefix(job, enabled: shift.tearEnabled, extraMM: shift.tearMM)
        }
        return job
    }
}

/// 5×7 harf. "TEAR TEST" için; CoreGraphics yok.
enum TearGlyphs {
    private static let rows: [Character: [UInt8]] = [
        "A": [0b01110, 0b10001, 0b10001, 0b11111, 0b10001, 0b10001, 0b10001],
        "E": [0b11111, 0b10000, 0b10000, 0b11110, 0b10000, 0b10000, 0b11111],
        "R": [0b11110, 0b10001, 0b10001, 0b11110, 0b10100, 0b10010, 0b10001],
        "S": [0b01111, 0b10000, 0b10000, 0b01110, 0b00001, 0b00001, 0b11110],
        "T": [0b11111, 0b00100, 0b00100, 0b00100, 0b00100, 0b00100, 0b00100],
        " ": [0b00000, 0b00000, 0b00000, 0b00000, 0b00000, 0b00000, 0b00000]
    ]

    static func width(_ text: String, scale: Int) -> Int {
        let n = text.count
        guard n > 0 else { return 0 }
        return n * 5 * scale + (n - 1) * scale
    }

    static func draw(_ text: String, x: Int, y: Int, scale: Int, into bitmap: inout MonoBitmap) {
        var cursor = x
        for ch in text {
            guard let glyph = rows[ch] else { continue }
            for (row, bits) in glyph.enumerated() {
                for col in 0..<5 where (bits >> (4 - col)) & 1 == 1 {
                    for sy in 0..<scale {
                        for sx in 0..<scale {
                            bitmap.set(x: cursor + col * scale + sx, y: y + row * scale + sy, black: true)
                        }
                    }
                }
            }
            cursor += 5 * scale + scale
        }
    }
}
