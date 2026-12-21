import Foundation

/// Argox PPLA kodlayıcı. `PPLBEncoder`'a dokunmaz.
///
/// Kılavuz: Argox PPLA Programmer's Manual, 4. basım, Aralık 2000
/// (parça 49.20002.001, OS-214 ailesi). Mercury kılavuzu aynı grafik yolunu yazar.
/// - İndirme: `<STX>Imbfad<CR>` sonra dosya. RAM + HEX = `IAF`. 8-bit BMP = `IAb`.
/// - HEX (Ek AA): `80xx` + xx baytın hex'i. Tekrar `0000FFxx` (sonraki kaydı xx kez).
///   Bitiş `FFFF`.
/// - Çağrı: `1Y11000yyyyxxxxad` — yön 1, tür Y, çarpan 1×1, `000`, önce Y sonra X, ad.
/// - Etiket: `<STX>L` … `E`. Piksel `D11` (OS-214'te 0,0049 inç ≈ 203 dpi).
///
/// v0.1.3 sahada hiç etiket çıkarmadı (metinli `<STX>L / D22 / … / E` çıkıyor).
/// O iş `<STX>e` ile başlıyor, her HEX kaydından sonra CR koyuyor ve `E`'den sonra
/// grafiği siliyordu. İndirme `FFFF`'i görmezse `E` yutulur ve hiçbir şey basılmaz.
/// Varsayılan artık: `<STX>e` yok, HEX kayıtları bitişik, silme yok.
/// Bit 1 = siyah, MSB solda. `topFirst` iken ilk HEX satırı görüntünün altıdır.
public struct PPLAEncoder {
    public struct Setup: Equatable {
        public var widthDots: Int
        public var heightDots: Int
        public var gapDots: Int
        public var density: Int
        public var speed: Int
        public var offsetXDots: Int
        public var offsetYDots: Int
        public var topFirst: Bool

        public init(
            widthDots: Int,
            heightDots: Int,
            gapDots: Int,
            density: Int,
            speed: Int,
            offsetXDots: Int = 0,
            offsetYDots: Int = 0,
            topFirst: Bool = true
        ) {
            self.widthDots = widthDots
            self.heightDots = heightDots
            self.gapDots = gapDots
            self.density = density
            self.speed = speed
            self.offsetXDots = offsetXDots
            self.offsetYDots = offsetYDots
            self.topFirst = topFirst
        }
    }

    /// Konsoldaki ayrı deneme etiketleri. Her biri kendi etiketinde `V1`… yazar.
    public enum Diagnostic: String, CaseIterable {
        case v1 = "V1"
        case v2 = "V2"
        case v3 = "V3"
        case v4 = "V4"

        public var consoleTitle: String {
            switch self {
            case .v1: return "PPLA bitmap teşhis V1"
            case .v2: return "PPLA bitmap teşhis V2"
            case .v3: return "PPLA bitmap teşhis V3"
            case .v4: return "PPLA bitmap teşhis V4"
            }
        }
    }

    public var imageName: String
    public var oneBitIsBlack: Bool
    public var imageFormat: PPLAImageFormat
    /// `<STX>e` gap sensörü. Kalıcıdır; çalışan merhaba bunu göndermez. Varsayılan kapalı.
    public var sendsGapSensor: Bool
    /// Baskıdan hemen sonra `<STX>xAG` ile sil. Varsayılan kapalı (aynı adın üzerine yazılır).
    public var deletesImage: Bool
    /// `D11` veya `D22`. Üretim `D11`.
    public var pixelCommand: String
    /// Etikete yazılacak kısa tanık metin (`121100000200100` + metin). Üretimde yok.
    public var witness: String?
    /// Tanık varken koyuluk/hız/adet satırlarını da yaz. Teşhiste kapalı (merhaba ile aynı iskelet).
    public var includeHeatSpeedQuantity: Bool

    public init(
        imageName: String = "KLBL",
        oneBitIsBlack: Bool = true,
        imageFormat: PPLAImageFormat = .hexPacked,
        sendsGapSensor: Bool = false,
        deletesImage: Bool = false,
        pixelCommand: String = "D11",
        witness: String? = nil,
        includeHeatSpeedQuantity: Bool = true
    ) {
        self.imageName = Self.sanitizeName(imageName)
        self.oneBitIsBlack = oneBitIsBlack
        self.imageFormat = imageFormat
        self.sendsGapSensor = sendsGapSensor
        self.deletesImage = deletesImage
        self.pixelCommand = pixelCommand == "D22" ? "D22" : "D11"
        self.witness = witness
        self.includeHeatSpeedQuantity = includeHeatSpeedQuantity
    }

    public static func heat(density: Int) -> Int {
        min(20, max(2, density + 2))
    }

    public static func speedLetter(speed: Int) -> String {
        let letters = ["A", "C", "E", "G", "I", "K"]
        let index = min(letters.count - 1, max(0, speed - 1))
        return letters[index]
    }

    public static func sanitizeName(_ raw: String) -> String {
        let allowed = raw.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }
        let trimmed = String(allowed.prefix(16))
        return trimmed.isEmpty ? "KLBL" : trimmed
    }

    public func label(_ bitmap: MonoBitmap, setup: Setup, copies: Int = 1) -> Data {
        job([(bitmap, copies)], setup: setup)
    }

    public func job(_ labels: [(bitmap: MonoBitmap, copies: Int)], setup: Setup) -> Data {
        guard !labels.isEmpty else { return Data() }
        let name = imageName
        var out = Data()
        if sendsGapSensor { out.append(system("e")) }
        // Koparma kurulumu burada yok. Ayar açıkken `PPLAStopPosition` bloğu
        // ilk `IAF…FFFF<CR>` sonrasına, ilk `<STX>L<CR>` öncesine bir kez konur.
        // Kapalıyken bu iş bayt bayt aynı kalır.
        for label in labels {
            out.append(download(label.bitmap, name: name, topFirst: setup.topFirst))
            out.append(format(setup, copies: label.copies, name: name, graphic: true, box: false))
            if deletesImage { out.append(system("xAG\(name)")) }
        }
        return out
    }

    public static func fieldTestJob() -> String {
        let setup = Setup(widthDots: 16, heightDots: 16, gapDots: 24, density: 8, speed: 3)
        let data = PPLAEncoder().job([(fieldTestBitmap(), 1)], setup: setup)
        return String(decoding: data, as: UTF8.self)
    }

    public static func fieldTestBitmap() -> MonoBitmap {
        var bitmap = MonoBitmap(width: 16, height: 16)
        for x in 0..<16 {
            bitmap.set(x: x, y: 0, black: true)
            bitmap.set(x: x, y: 15, black: true)
        }
        for y in 0..<16 {
            bitmap.set(x: 0, y: y, black: true)
            bitmap.set(x: 15, y: y, black: true)
        }
        bitmap.set(x: 2, y: 2, black: true)
        bitmap.set(x: 3, y: 2, black: true)
        bitmap.set(x: 2, y: 3, black: true)
        return bitmap
    }

    /// Tek etiket. V1 eski iş + `V1` yazısı. V2 BMP. V3 bitişik HEX, D22, görünen koordinat.
    /// V4 indirme ve `Y` yok; merhaba iskeleti + kutu.
    public static func diagnostic(_ kind: Diagnostic) -> Data {
        let pattern = fieldTestBitmap()
        let visible = Setup(
            widthDots: 16, heightDots: 16, gapDots: 24, density: 8, speed: 3,
            offsetXDots: 100, offsetYDots: 80
        )
        switch kind {
        case .v1:
            let encoder = PPLAEncoder(
                imageName: "V1IMG",
                imageFormat: .hexLines,
                sendsGapSensor: true,
                deletesImage: true,
                pixelCommand: "D11",
                witness: "V1",
                includeHeatSpeedQuantity: true
            )
            let origin = Setup(widthDots: 16, heightDots: 16, gapDots: 24, density: 8, speed: 3)
            return encoder.job([(pattern, 1)], setup: origin)
        case .v2:
            let encoder = PPLAEncoder(
                imageName: "V2BMP",
                imageFormat: .bmp,
                pixelCommand: "D22",
                witness: "V2",
                includeHeatSpeedQuantity: false
            )
            return encoder.job([(pattern, 1)], setup: visible)
        case .v3:
            let encoder = PPLAEncoder(
                imageName: "V3IMG",
                imageFormat: .hexPacked,
                pixelCommand: "D22",
                witness: "V3",
                includeHeatSpeedQuantity: false
            )
            return encoder.job([(pattern, 1)], setup: visible)
        case .v4:
            let encoder = PPLAEncoder(pixelCommand: "D22", witness: "V4", includeHeatSpeedQuantity: false)
            return encoder.format(visible, copies: 1, name: "V4", graphic: false, box: true)
        }
    }

    public static func diagnosticText(_ kind: Diagnostic) -> String {
        String(decoding: diagnostic(kind), as: UTF8.self)
    }

    private func system(_ body: String) -> Data {
        var data = Data([0x02])
        data.append(contentsOf: body.utf8)
        data.append(0x0D)
        return data
    }

    private func download(_ bitmap: MonoBitmap, name: String, topFirst: Bool) -> Data {
        switch imageFormat {
        case .bmp:
            var out = system("IAb\(name)")
            out.append(bmp8(bitmap, topFirst: topFirst))
            return out
        case .hexPacked, .hexLines:
            var out = system("IAF\(name)")
            let separated = imageFormat == .hexLines
            for row in rows(bitmap, topFirst: topFirst) {
                out.append(contentsOf: hexRecords(row).utf8)
                if separated { out.append(0x0D) }
            }
            out.append(contentsOf: "FFFF\r".utf8)
            return out
        }
    }

    private func format(_ setup: Setup, copies: Int, name: String, graphic: Bool, box: Bool) -> Data {
        // `Cxxxx` 0,01 inç kenar boşluğudur; burada kullanılmaz. Sütun `1Y` xxxx, `D11` noktasıdır.
        let y = min(9999, max(0, setup.offsetYDots))
        let x = min(9999, max(0, setup.offsetXDots))
        let copies = min(9999, max(1, copies))
        var lines = [pixelCommand]
        if includeHeatSpeedQuantity {
            lines.append("H" + Self.padded(Self.heat(density: setup.density), width: 2))
            lines.append("P" + Self.speedLetter(speed: setup.speed))
        }
        if let witness, !witness.isEmpty {
            lines.append("121100000200100" + witness)
        }
        if box {
            lines.append("1X1100000800100b0060006000040004")
        }
        if graphic {
            lines.append("1Y11000" + Self.padded(y, width: 4) + Self.padded(x, width: 4) + name)
        }
        if includeHeatSpeedQuantity {
            lines.append("Q" + Self.padded(copies, width: 4))
        }
        lines.append("E")
        var out = system("L")
        for line in lines {
            out.append(contentsOf: (line + "\r").utf8)
        }
        return out
    }

    private func rows(_ bitmap: MonoBitmap, topFirst: Bool) -> [[UInt8]] {
        guard bitmap.height > 0, bitmap.rowBytes > 0 else { return [] }
        let indices: [Int] = topFirst ? Array((0..<bitmap.height).reversed()) : Array(0..<bitmap.height)
        return indices.map { y in
            let start = y * bitmap.rowBytes
            var row = Array(bitmap.bytes[start..<(start + bitmap.rowBytes)])
            if !oneBitIsBlack { row = row.map { ~$0 } }
            return row
        }
    }

    /// `80xx` kayıtları, satır sonu yok. xx ≤ 255; uzun satır bölünür.
    private func hexRecords(_ bytes: [UInt8]) -> String {
        var index = 0
        let count = bytes.count
        var text = ""
        if count == 0 {
            return "8000"
        }
        while index < count {
            let take = min(255, count - index)
            text += "80" + Self.hex(UInt8(take))
            for byte in bytes[index..<(index + take)] {
                text += Self.hex(byte)
            }
            index += take
        }
        return text
    }

    /// 8-bit BMP. Palet 0 = siyah, 1 = açık gri. Tüm baytlar < 128 (konsol metni bozmasın).
    /// Standart BMP alttan üste; `rows` zaten `topFirst` iken alttan başlar.
    private func bmp8(_ bitmap: MonoBitmap, topFirst: Bool) -> Data {
        let width = max(bitmap.width, 0)
        let height = max(bitmap.height, 0)
        let stride = (width + 3) & ~3
        var pixels = Data()
        let order: [Int] = topFirst ? Array((0..<height).reversed()) : Array(0..<height)
        for y in order {
            for x in 0..<width {
                let black = bitmap.isBlack(x: x, y: y) == oneBitIsBlack
                pixels.append(black ? 0x00 : 0x01)
            }
            if stride > width {
                pixels.append(contentsOf: [UInt8](repeating: 0, count: stride - width))
            }
        }
        let paletteCount = 256
        let pixelOffset = 14 + 40 + paletteCount * 4
        let fileSize = pixelOffset + pixels.count
        var file = Data()
        file.append(contentsOf: [0x42, 0x4D])
        file.append(contentsOf: Self.le32(fileSize))
        file.append(contentsOf: [0, 0, 0, 0])
        file.append(contentsOf: Self.le32(pixelOffset))
        file.append(contentsOf: Self.le32(40))
        file.append(contentsOf: Self.le32(width))
        file.append(contentsOf: Self.le32(height))
        file.append(contentsOf: [1, 0, 8, 0])
        file.append(contentsOf: Self.le32(0))
        file.append(contentsOf: Self.le32(pixels.count))
        file.append(contentsOf: Self.le32(0))
        file.append(contentsOf: Self.le32(0))
        file.append(contentsOf: Self.le32(paletteCount))
        file.append(contentsOf: Self.le32(0))
        for index in 0..<paletteCount {
            if index == 1 {
                file.append(contentsOf: [0x7E, 0x7E, 0x7E, 0x00])
            } else {
                file.append(contentsOf: [0, 0, 0, 0])
            }
        }
        file.append(pixels)
        return file
    }

    private static func le32(_ value: Int) -> [UInt8] {
        let v = UInt32(max(0, value))
        return [UInt8(v & 0xFF), UInt8((v >> 8) & 0xFF), UInt8((v >> 16) & 0xFF), UInt8((v >> 24) & 0xFF)]
    }

    private static func padded(_ value: Int, width: Int) -> String {
        let text = String(max(0, value))
        if text.count >= width { return String(text.suffix(width)) }
        return String(repeating: "0", count: width - text.count) + text
    }

    private static func hex(_ byte: UInt8) -> String {
        let digits = Array("0123456789ABCDEF")
        return String([digits[Int(byte >> 4)], digits[Int(byte & 0x0F)]])
    }
}

public extension PPLAEncoder.Setup {
    init(document doc: LabelDocument) {
        let settings = doc.printSettings
        self.init(
            widthDots: doc.widthDots,
            heightDots: doc.heightDots,
            gapDots: doc.gapDots,
            density: settings.density,
            speed: settings.speed,
            offsetXDots: Units.dots(settings.offsetXmm, dpi: doc.dpi),
            offsetYDots: Units.dots(settings.offsetYmm, dpi: doc.dpi),
            topFirst: settings.topFirst
        )
    }
}
