import Foundation

/// PDF sayfasını etiket kutusuna sığdırma. Çizim LabelRender'da; burada yalnızca ölçü.
public enum PDFPlacement {
    public struct Size: Equatable, Sendable {
        public var width: Double
        public var height: Double

        public init(width: Double, height: Double) {
            self.width = width
            self.height = height
        }
    }

    public struct Fit: Equatable, Sendable {
        public var x: Double
        public var y: Double
        public var width: Double
        public var height: Double

        public init(x: Double, y: Double, width: Double, height: Double) {
            self.x = x
            self.y = y
            self.width = width
            self.height = height
        }
    }

    /// PDF kullanıcı uzayı (1/72 inç) → milimetre.
    public static func millimeters(fromPDFPoints points: Double) -> Double {
        points * 25.4 / 72.0
    }

    /// Kaynağı hedefe oranını bozmadan ortalar. Taşma yok.
    public static func fit(source: Size, into dest: Size) -> Fit {
        let sw = max(source.width, 0.0001)
        let sh = max(source.height, 0.0001)
        let dw = max(dest.width, 0)
        let dh = max(dest.height, 0)
        guard dw > 0, dh > 0 else { return Fit(x: 0, y: 0, width: 0, height: 0) }
        let scale = min(dw / sw, dh / sh)
        let width = sw * scale
        let height = sh * scale
        return Fit(x: (dw - width) / 2, y: (dh - height) / 2, width: width, height: height)
    }

    /// 90° çevirmek boş kenarı belirgin azaltıyorsa true.
    public static func prefersQuarterTurn(page: Size, label: Size) -> Bool {
        let direct = slack(source: page, into: label)
        let turned = slack(source: Size(width: page.height, height: page.width), into: label)
        return turned + 0.02 < direct
    }

    /// Kargo ölçüsü, ya da sayfa etiketten büyükse, öğe etiketin tamamını kaplar.
    /// Çizim yine oran koruyarak kutunun içine oturur.
    public static func frame(pageMM: Size, labelMM: Size, cargoLabel: Bool) -> MMRect {
        let bleed = cargoLabel
            || pageMM.width > labelMM.width + 0.5
            || pageMM.height > labelMM.height + 0.5
        if bleed {
            return MMRect(x: 0, y: 0, width: max(0, labelMM.width), height: max(0, labelMM.height))
        }
        let fitted = fit(source: pageMM, into: labelMM)
        return MMRect(
            x: fitted.x,
            y: fitted.y,
            width: max(1, fitted.width),
            height: max(1, fitted.height)
        )
    }

    /// Seçili sayfa, ya da `allPages` iken her sayfa bir etiket. İndeks 0 tabanlı, aralıkta.
    public static func pages(count: Int, selected: Int, allPages: Bool) -> [Int] {
        let total = max(count, 1)
        if allPages, total > 1 { return Array(0..<total) }
        return [min(max(0, selected), total - 1)]
    }

    private static func slack(source: Size, into dest: Size) -> Double {
        let area = max(dest.width * dest.height, 0.0001)
        let fitted = fit(source: source, into: dest)
        return 1 - (fitted.width * fitted.height) / area
    }
}
