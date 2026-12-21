import Foundation

/// 1-bit siyah/beyaz bitmap. Satır başına (width+7)/8 bayt, MSB = soldaki piksel.
/// İç kural: bit 1 = SİYAH. Yazıcıya özgü kutupluluk (ör. GW'de 0 = siyah) kodlayıcıda çevrilir.
public struct MonoBitmap: Equatable {
    public let width: Int
    public let height: Int
    public let rowBytes: Int
    public private(set) var bytes: [UInt8]

    public init(width: Int, height: Int) {
        self.width = width
        self.height = height
        self.rowBytes = (width + 7) / 8
        self.bytes = [UInt8](repeating: 0, count: rowBytes * height)
    }

    /// 8-bit gri tampondan eşikleme (0 = siyah, 255 = beyaz). `gray[y * bytesPerRow + x]`
    public init(width: Int, height: Int, gray: [UInt8], bytesPerRow: Int, threshold: UInt8 = 128) {
        self.init(width: width, height: height)
        for y in 0..<height {
            let rowStart = y * bytesPerRow
            for x in 0..<width where gray[rowStart + x] < threshold {
                bytes[y * rowBytes + (x >> 3)] |= (0x80 >> UInt8(x & 7))
            }
        }
    }

    public func isBlack(x: Int, y: Int) -> Bool {
        guard x >= 0, y >= 0, x < width, y < height else { return false }
        return bytes[y * rowBytes + (x >> 3)] & (0x80 >> UInt8(x & 7)) != 0
    }

    public mutating func set(x: Int, y: Int, black: Bool) {
        guard x >= 0, y >= 0, x < width, y < height else { return }
        let i = y * rowBytes + (x >> 3)
        let mask: UInt8 = 0x80 >> UInt8(x & 7)
        if black { bytes[i] |= mask } else { bytes[i] &= ~mask }
    }

    public var blackPixelCount: Int {
        bytes.reduce(0) { $0 + $1.nonzeroBitCount }
    }

    /// İçeriği kaydırır. Taşan pikseller kırpılır, boşalan yer beyaz kalır.
    /// Pozitif `dx` sağa, pozitif `dy` aşağı (belge koordinatı).
    public func shifted(dx: Int, dy: Int) -> MonoBitmap {
        if dx == 0, dy == 0 { return self }
        var out = MonoBitmap(width: width, height: height)
        for y in 0..<height {
            for x in 0..<width where isBlack(x: x, y: y) {
                out.set(x: x + dx, y: y + dy, black: true)
            }
        }
        return out
    }
}

/// Etiketin kafa üzerindeki yatay yeri. Baskı anında `1Y` sütununa eklenir; bitmap kırpılmaz.
public enum LabelHorizontalAlign: String, Codable, CaseIterable, Equatable {
    case left, center, right, custom

    public var title: String {
        switch self {
        case .left: return "Sol"
        case .center: return "Orta"
        case .right: return "Sağ"
        case .custom: return "Özel"
        }
    }
}

/// Kuyruğa göre yatay konum ve ince ayar. Şablonu değiştirmez.
public struct QueueShift: Codable, Equatable {
    public var xMM: Double
    public var yMM: Double
    /// Baskı kafası genişliği. OS-214 plus: 104 mm (203 dpi'de 831 nokta).
    public var headWidthMM: Double
    public var horizontal: LabelHorizontalAlign
    /// `horizontal == .custom` iken etiketin sol kenarının kafa orijininden uzaklığı.
    public var customStartMM: Double
    /// Koparma konumu. Kapalıyken kurulum ve `<STX>f` gönderilmez; mevcut durma aynı kalır.
    public var tearEnabled: Bool
    /// Baskıdan sonra ek besleme, mm. Yalnızca `tearEnabled` iken komuta çevrilir.
    public var tearMM: Double

    public init(
        xMM: Double = 0,
        yMM: Double = 0,
        headWidthMM: Double = PrintPlacement.defaultHeadWidthMM,
        horizontal: LabelHorizontalAlign = .center,
        customStartMM: Double = 0,
        tearEnabled: Bool = false,
        tearMM: Double = PPLAStopPosition.defaultMM
    ) {
        self.xMM = xMM
        self.yMM = yMM
        self.headWidthMM = headWidthMM
        self.horizontal = horizontal
        self.customStartMM = customStartMM
        self.tearEnabled = tearEnabled
        self.tearMM = PPLAStopPosition.clampMM(tearMM)
    }

    public var isDefaultPlacement: Bool {
        xMM == 0 && yMM == 0
            && headWidthMM == PrintPlacement.defaultHeadWidthMM
            && horizontal == .center
            && customStartMM == 0
            && !tearEnabled
            && tearMM == PPLAStopPosition.defaultMM
    }

    /// Ayar açıksa `<STX>fxxx<CR>`. Kapalıysa `nil`. İş kurulumu `PPLAStopPosition.prefix` üretir.
    public var stopCommand: Data? {
        PPLAStopPosition.commandIfEnabled(enabled: tearEnabled, extraMM: tearMM)
    }

    /// Eski `shifted` testleri için. Baskı yolu bunu kullanmaz.
    public func dots(dpi: Int) -> (dx: Int, dy: Int) {
        (Units.dots(xMM, dpi: dpi), Units.dots(yMM, dpi: dpi))
    }

    private enum CodingKeys: String, CodingKey {
        case xMM, yMM, headWidthMM, horizontal, customStartMM, tearEnabled, tearMM
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            xMM: try c.decodeIfPresent(Double.self, forKey: .xMM) ?? 0,
            yMM: try c.decodeIfPresent(Double.self, forKey: .yMM) ?? 0,
            headWidthMM: try c.decodeIfPresent(Double.self, forKey: .headWidthMM) ?? PrintPlacement.defaultHeadWidthMM,
            horizontal: try c.decodeIfPresent(LabelHorizontalAlign.self, forKey: .horizontal) ?? .center,
            customStartMM: try c.decodeIfPresent(Double.self, forKey: .customStartMM) ?? 0,
            tearEnabled: try c.decodeIfPresent(Bool.self, forKey: .tearEnabled) ?? false,
            tearMM: try c.decodeIfPresent(Double.self, forKey: .tearMM) ?? PPLAStopPosition.defaultMM
        )
    }
}

/// 3×5 rakam. Cetvel numarası için; CoreGraphics yok.
enum BitmapDigits {
    private static let rows: [Character: [UInt8]] = [
        "0": [0b111, 0b101, 0b101, 0b101, 0b111],
        "1": [0b010, 0b110, 0b010, 0b010, 0b111],
        "2": [0b111, 0b001, 0b111, 0b100, 0b111],
        "3": [0b111, 0b001, 0b111, 0b001, 0b111],
        "4": [0b101, 0b101, 0b111, 0b001, 0b001],
        "5": [0b111, 0b100, 0b111, 0b001, 0b111],
        "6": [0b111, 0b100, 0b111, 0b101, 0b111],
        "7": [0b111, 0b001, 0b001, 0b001, 0b001],
        "8": [0b111, 0b101, 0b111, 0b101, 0b111],
        "9": [0b111, 0b101, 0b111, 0b001, 0b111]
    ]

    static func width(_ text: String, scale: Int) -> Int {
        let n = text.count
        guard n > 0 else { return 0 }
        return n * 3 * scale + (n - 1) * scale
    }

    static func draw(_ text: String, x: Int, y: Int, scale: Int, into bitmap: inout MonoBitmap) {
        var cursor = x
        for ch in text {
            guard let glyph = rows[ch] else { continue }
            for (row, bits) in glyph.enumerated() {
                for col in 0..<3 where (bits >> (2 - col)) & 1 == 1 {
                    for sy in 0..<scale {
                        for sx in 0..<scale {
                            bitmap.set(x: cursor + col * scale + sx, y: y + row * scale + sy, black: true)
                        }
                    }
                }
            }
            cursor += 3 * scale + scale
        }
    }
}

/// Hizalama etiketi: çerçeve, ortada artı, kenarda mm cetveli.
public enum AlignmentPattern {
    /// 1 mm kısa, 5 mm uzun. Numara 0'dan, her 5 mm.
    public static func drawRuler(on bitmap: inout MonoBitmap, dpi: Int, alongTop: Bool, alongLeft: Bool) {
        let step = max(1, Units.dots(1, dpi: dpi))
        let short = step
        let long = step * 3
        let scale = 2
        if alongTop {
            let maxMM = bitmap.width / step
            for i in 0...maxMM {
                let x = i * step
                guard x < bitmap.width else { break }
                let len = (i % 5 == 0) ? long : short
                for y in 0..<min(len, bitmap.height) { bitmap.set(x: x, y: y, black: true) }
                if i % 5 == 0 { stamp(String(i), x: x + 2, y: long + 1, scale: scale, on: &bitmap) }
            }
        }
        if alongLeft {
            let maxMM = bitmap.height / step
            for i in 0...maxMM {
                let y = i * step
                guard y < bitmap.height else { break }
                let len = (i % 5 == 0) ? long : short
                for x in 0..<min(len, bitmap.width) { bitmap.set(x: x, y: y, black: true) }
                if i % 5 == 0, i != 0 { stamp(String(i), x: long + 2, y: y + 2, scale: scale, on: &bitmap) }
            }
        }
    }

    private static func stamp(_ text: String, x: Int, y: Int, scale: Int, on bitmap: inout MonoBitmap) {
        let w = BitmapDigits.width(text, scale: scale)
        guard x + w <= bitmap.width, y + 5 * scale <= bitmap.height else { return }
        BitmapDigits.draw(text, x: x, y: y, scale: scale, into: &bitmap)
    }

    public static func bitmap(widthMM: Double = 50, heightMM: Double = 50, dpi: Int = 203, insetMM: Double = 1) -> MonoBitmap {
        let width = max(1, Units.dots(widthMM, dpi: dpi))
        let height = max(1, Units.dots(heightMM, dpi: dpi))
        var bitmap = MonoBitmap(width: width, height: height)
        let inset = min(Units.dots(insetMM, dpi: dpi), min(width, height) / 2)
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
        let cx = width / 2
        let cy = height / 2
        for x in 0..<width { bitmap.set(x: x, y: cy, black: true) }
        for y in 0..<height { bitmap.set(x: cx, y: y, black: true) }
        drawRuler(on: &bitmap, dpi: dpi, alongTop: true, alongLeft: true)
        return bitmap
    }

    /// `shift == nil` ise sütun 0 (cetvel kafa milimetresidir). Doluysa `1Y` xxxx'e yazılır, bitmap aynı kalır.
    public static func pplaJob(widthMM: Double = 50, heightMM: Double = 50, dpi: Int = 203, shift: QueueShift? = nil) -> String {
        let bitmap = bitmap(widthMM: widthMM, heightMM: heightMM, dpi: dpi)
        var setup = PPLAEncoder.Setup(
            widthDots: bitmap.width,
            heightDots: bitmap.height,
            gapDots: Units.dots(3, dpi: dpi),
            density: 8,
            speed: 3
        )
        if let shift {
            setup.offsetXDots = PrintPlacement.columnDots(labelWidthMM: widthMM, shift: shift, dpi: dpi)
            setup.offsetYDots = PrintPlacement.pplaRowDots(templateYDots: 0, fineYMM: shift.yMM, dpi: dpi)
        }
        let data = PPLAEncoder().job([(bitmap, 1)], setup: setup)
        return String(decoding: data, as: UTF8.self)
    }
}

/// Tüm kafa boyunca cetvel. Sütun 0; etiketin hangi dilimi gördüğü bu numaralardan okunur.
public enum HeadWidthPattern {
    public static func bitmap(headMM: Double = PrintPlacement.defaultHeadWidthMM, heightMM: Double = 15, dpi: Int = 203) -> MonoBitmap {
        var bitmap = MonoBitmap(
            width: max(1, Units.dots(headMM, dpi: dpi)),
            height: max(1, Units.dots(heightMM, dpi: dpi))
        )
        AlignmentPattern.drawRuler(on: &bitmap, dpi: dpi, alongTop: true, alongLeft: false)
        return bitmap
    }

    public static func pplaJob(headMM: Double = PrintPlacement.defaultHeadWidthMM, dpi: Int = 203) -> String {
        let bitmap = bitmap(headMM: headMM, dpi: dpi)
        let setup = PPLAEncoder.Setup(
            widthDots: bitmap.width,
            heightDots: bitmap.height,
            gapDots: Units.dots(3, dpi: dpi),
            density: 8,
            speed: 3
        )
        let data = PPLAEncoder().job([(bitmap, 1)], setup: setup)
        return String(decoding: data, as: UTF8.self)
    }
}
