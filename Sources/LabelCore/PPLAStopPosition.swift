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
/// mm → komut, inç kipindeki 0,01 inç kabulüyle yapılır. Ayar açıkken işe
/// `<STX>n<CR>` eklenir; yazıcının önceki birim kipine güvenilmez.
///
/// Aralık: üç ondalık hane (`xxx`). Alt/üst sınır kılavuzda yok — doğrulanacak.
/// 220 altı geri beslemeyi kapatır. Üst sınır olarak üç hanenin tavanı 999 kullanılır.
///
/// Kalıcılık: A5 girişine göre sistem düzeyi komutlar EEPROM'a yazılmaz;
/// yazıcı yeniden açılınca veya ilgili başka komutla sıfırlanır. KI7 gibi
/// sistem ayarı değildir. Bu yüzden ayar açıkken her işe eklenir.
/// OS-214 plus Ap4.04 üzerinde kalıcılık sahada doğrulanacak.
///
/// Geri besleme otomatiktir: sonraki etiket biçimi gelince baskı başlangıcına döner.
/// Çok kopya / sürekli baskıda komut yalnızca ilk ve son etiket için geçerlidir.
///
/// `<STX>Kf` + 4 hane ("present distance") Datamax kılavuzundadır.
/// Argox PPLA 4. basımda `Kf` yoktur. Kullanılmaz.
///
/// `<STX>Oxxxx` baskı başlangıcıdır (varsayılan 0220); durma noktası değildir.
/// DPL/PPLA: `<STX>f` `<STX>O`'dan bağımsızdır ve etki için `f` değeri `O`'dan büyük olmalıdır.
/// Ayar açıkken `O0220` açıkça yazılır.
///
/// Ayar açıkken, ilk grafik indirmesi (`IAF…FFFF<CR>`) bittikten ve ilk `<STX>L<CR>`
/// gelmeden hemen önce bir kez:
/// `<STX>n<CR><STX>O0220<CR><STX>Mxxxx<CR><STX>V0<CR><STX>c0000<CR><STX>fxxx<CR>`
/// `Mxxxx` = min(9999, max(1200, round(etiketBoyuMM × 3 / 0,254))).
/// Kapalıyken hiçbir ek komut gitmez; iş baytları aynı kalır.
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

    /// `<STX>O0220<CR>` tabanı. `f` bundan büyük olmalı ki ek besleme işlesin.
    public static let startOfPrintValue = 220
    /// DPL/PPLA: en az 12,00 inç (`0,01 inç` biriminde 1200).
    public static let minimumMaximumLabelLength = 1200
    /// `Mxxxx` dört hanenin tavanı.
    public static let maximumLabelLengthCap = 9999

    /// İlk etiket biçimi: `<STX>L<CR>`.
    private static let firstLabelMarker = Data([0x02, 0x4C, 0x0D])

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
        return system("f\(digits)")
    }

    /// Ayar kapalıysa `nil` (komut yok). Açıksa `<STX>fxxx<CR>`.
    public static func commandIfEnabled(enabled: Bool, extraMM: Double) -> Data? {
        enabled ? command(extraMM: extraMM) : nil
    }

    /// `<STX>n<CR>` — inç kipi, 0,01 inç.
    public static var imperialUnitsCommand: Data { system("n") }

    /// `<STX>O0220<CR>` — baskı başlangıcı tabanı.
    public static var startOfPrintCommand: Data { system("O0220") }

    /// `<STX>V0<CR>` — normal koparma; kesici / dağıtıcı kapalı.
    public static var tearOffModeCommand: Data { system("V0") }

    /// `<STX>c0000<CR>` — boşluk / kenar algılama; sürekli kağıt boyu 0.
    public static var gapSensingCommand: Data { system("c0000") }

    /// Etiket boyunun 2,5–3 katı, en az 1200, tavan 9999. Birim 0,01 inç.
    public static func maximumLabelLengthValue(labelHeightMM: Double) -> Int {
        let raw = Int((labelHeightMM * 3.0 / unitMM).rounded())
        return min(maximumLabelLengthCap, max(minimumMaximumLabelLength, raw))
    }

    /// `heightDots` → mm, sonra `maximumLabelLengthValue(labelHeightMM:)`.
    public static func maximumLabelLengthValue(heightDots: Int, dpi: Int) -> Int {
        maximumLabelLengthValue(labelHeightMM: Units.mm(heightDots, dpi: dpi))
    }

    /// `<STX>Mxxxx<CR>`.
    public static func maximumLabelLengthCommand(labelHeightMM: Double) -> Data {
        let digits = String(format: "%04d", maximumLabelLengthValue(labelHeightMM: labelHeightMM))
        return system("M\(digits)")
    }

    public static func maximumLabelLengthCommand(heightDots: Int, dpi: Int) -> Data {
        maximumLabelLengthCommand(labelHeightMM: Units.mm(heightDots, dpi: dpi))
    }

    /// Ayar açıkken ilk `<STX>L<CR>` öncesi kurulum. Kapalıysa boş.
    public static func setupBlock(enabled: Bool, extraMM: Double, labelHeightMM: Double) -> Data {
        guard enabled else { return Data() }
        var data = Data()
        data.append(imperialUnitsCommand)
        data.append(startOfPrintCommand)
        data.append(maximumLabelLengthCommand(labelHeightMM: labelHeightMM))
        data.append(tearOffModeCommand)
        data.append(gapSensingCommand)
        data.append(command(extraMM: extraMM))
        return data
    }

    public static func setupBlock(enabled: Bool, extraMM: Double, heightDots: Int, dpi: Int) -> Data {
        setupBlock(enabled: enabled, extraMM: extraMM, labelHeightMM: Units.mm(heightDots, dpi: dpi))
    }

    /// Konsol kısayolu: `<STX>n<CR><STX>O0220<CR><STX>fxxx<CR>`.
    public static func consoleSetup(extraMM: Double) -> Data {
        consoleSetup(value: commandValue(extraMM: extraMM))
    }

    public static func consoleSetup(value: Int) -> Data {
        var data = Data()
        data.append(imperialUnitsCommand)
        data.append(startOfPrintCommand)
        data.append(command(value: value))
        return data
    }

    /// Ayar kapalıysa iş aynı kalır. Açıksa kurulum bloğunu ilk `<STX>L<CR>` öncesine bir kez koyar.
    /// Grafik indirmesine (`IAF…FFFF`) dokunmaz. `KI7n` bu işleve girmez; çağıran onu işin başına koyar.
    public static func prefix(_ job: Data, enabled: Bool, extraMM: Double, labelHeightMM: Double) -> Data {
        insertBeforeFirstLabel(job, setup: setupBlock(enabled: enabled, extraMM: extraMM, labelHeightMM: labelHeightMM))
    }

    public static func prefix(_ job: Data, enabled: Bool, extraMM: Double, heightDots: Int, dpi: Int) -> Data {
        prefix(job, enabled: enabled, extraMM: extraMM, labelHeightMM: Units.mm(heightDots, dpi: dpi))
    }

    /// Kurulum bloğunu ilk `<STX>L<CR>` hemen öncesine yerleştirir. Blok boşsa iş aynı kalır.
    public static func insertBeforeFirstLabel(_ job: Data, setup: Data) -> Data {
        guard !setup.isEmpty else { return job }
        guard let range = job.range(of: firstLabelMarker) else {
            var out = job
            out.append(setup)
            return out
        }
        var out = Data()
        out.reserveCapacity(job.count + setup.count)
        out.append(job.subdata(in: job.startIndex..<range.lowerBound))
        out.append(setup)
        out.append(job.subdata(in: range.lowerBound..<job.endIndex))
        return out
    }

    private static func system(_ body: String) -> Data {
        var data = Data([0x02])
        data.append(contentsOf: body.utf8)
        data.append(0x0D)
        return data
    }
}

/// Kargo sekmesinde kargo belgesi; diğerlerinde şablon. Koparma testi ve sütun yazısı bunu kullanır.
public enum ActivePrintDocument {
    public static func resolve(cargoMode: Bool, document: LabelDocument, cargoDocument: LabelDocument) -> LabelDocument {
        cargoMode ? cargoDocument : document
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
            job = PPLAStopPosition.prefix(
                job,
                enabled: shift.tearEnabled,
                extraMM: shift.tearMM,
                heightDots: setup.heightDots,
                dpi: dpi
            )
        }
        return job
    }

    /// Etkin belgenin ölçüsü, dpi ve boşluğu. Kargo koparma testi bunu kullanır.
    public static func pplaJob(document: LabelDocument, shift: QueueShift? = nil) -> Data {
        pplaJob(
            widthMM: document.widthMM,
            heightMM: document.heightMM,
            dpi: document.dpi,
            gapMM: document.gapMM,
            shift: shift
        )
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
