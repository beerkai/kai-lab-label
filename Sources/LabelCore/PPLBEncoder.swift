import Foundation

/// Argox PPLB (EPL2 uyumlu) komut üretici.
///
/// Strateji: etiketin tamamı 1-bit bitmap olarak `GW` komutuyla gönderilir.
/// Böylece ekranda ne görülüyorsa o basılır; her macOS fontu ve Türkçe karakterler sorunsuzdur.
///
/// ⚠️ Doğrulanacaklar (docs/PPLB-NOTES.md): GW bit kutupluluğu, satır sonu, `S` hız aralığı.
public struct PPLBEncoder {
    public struct Setup: Equatable {
        public var widthDots: Int
        public var heightDots: Int
        public var gapDots: Int
        public var density: Int
        public var speed: Int
        public var offsetXDots: Int
        public var offsetYDots: Int
        public var topFirst: Bool

        public init(widthDots: Int, heightDots: Int, gapDots: Int, density: Int, speed: Int, offsetXDots: Int = 0, offsetYDots: Int = 0, topFirst: Bool = true) {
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

    public var lineEnding: String
    public var zeroBitIsBlack: Bool

    public init(useCRLF: Bool = true, zeroBitIsBlack: Bool = true) {
        self.lineEnding = useCRLF ? "\r\n" : "\n"
        self.zeroBitIsBlack = zeroBitIsBlack
    }

    /// Tek bir etiketin komutları (N … P).
    public func label(_ bitmap: MonoBitmap, setup: Setup, copies: Int = 1) -> Data {
        var out = Data()
        func line(_ s: String) { out.append(contentsOf: Array((s + lineEnding).utf8)) }

        line("N")                                            // görüntü tamponunu temizle
        line("q\(setup.widthDots)")                          // etiket genişliği (dot)
        line("Q\(setup.heightDots),\(setup.gapDots)")        // etiket boyu, boşluk
        line("S\(setup.speed)")                              // hız
        line("D\(min(max(setup.density, 0), 15))")           // koyuluk 0…15
        line(setup.topFirst ? "ZT" : "ZB")                   // baskı yönü
        line("R\(max(setup.offsetXDots, 0)),\(max(setup.offsetYDots, 0))") // referans noktası

        // GW x,y,genişlikBayt,yükseklikDot,<ham veri>
        out.append(contentsOf: Array("GW0,0,\(bitmap.rowBytes),\(bitmap.height),".utf8))
        if zeroBitIsBlack {
            out.append(contentsOf: bitmap.bytes.map { ~$0 })
        } else {
            out.append(contentsOf: bitmap.bytes)
        }
        out.append(contentsOf: Array(lineEnding.utf8))

        line("P\(max(copies, 1))")
        return out
    }

    /// Birden fazla etiketi (ör. seri numaralı toplu baskı) tek işte birleştirir.
    public func job(_ labels: [(bitmap: MonoBitmap, copies: Int)], setup: Setup) -> Data {
        var out = Data(Array(lineEnding.utf8)) // yarım kalmış komutu kapatmak için başta boş satır
        for l in labels {
            out.append(label(l.bitmap, setup: setup, copies: l.copies))
        }
        return out
    }
}

public extension PPLBEncoder.Setup {
    init(document doc: LabelDocument) {
        let s = doc.printSettings
        self.init(
            widthDots: doc.widthDots,
            heightDots: doc.heightDots,
            gapDots: doc.gapDots,
            density: s.density,
            speed: s.speed,
            offsetXDots: Units.dots(s.offsetXmm, dpi: doc.dpi),
            offsetYDots: Units.dots(s.offsetYmm, dpi: doc.dpi),
            topFirst: s.topFirst
        )
    }
}

public extension PPLBEncoder {
    init(settings: PrintSettings) {
        self.init(useCRLF: settings.useCRLF, zeroBitIsBlack: settings.gwZeroIsBlack)
    }
}
