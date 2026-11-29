import Foundation

/// Kutuya sığdırma. Ölçümü çağıran verir (CoreText uygulamada, testte sahte).
public enum TextFit {
    public struct Box: Equatable {
        public var width: Double
        public var height: Double
        public init(width: Double, height: Double) {
            self.width = width
            self.height = height
        }
    }

    /// `shrink` kapalıysa `base` döner. Açıksa kutuya sığan en büyük punto, `minimum`un altına inmez.
    public static func pointSize(base: Double, minimum: Double, shrink: Bool, box: Box, measure: (Double) -> Box) -> Double {
        let floor = min(max(minimum, 1), base)
        guard shrink, base > floor, box.width > 0, box.height > 0 else { return base }
        if fits(measure(base), box) { return base }
        var lo = floor
        var hi = base
        var best = floor
        for _ in 0..<14 {
            let mid = (lo + hi) / 2
            if fits(measure(mid), box) {
                best = mid
                lo = mid
            } else {
                hi = mid
            }
        }
        return best
    }

    private static func fits(_ size: Box, _ box: Box) -> Bool {
        size.width <= box.width + 0.05 && size.height <= box.height + 0.05
    }
}

/// Tek satırın kutu içindeki yatay başlangıcı.
/// Kaydırma kapalıyken hizalama bu ofsetle yapılır. Çerçeveyi kutudan genişletmek
/// orta ve sağ hizayı kırpmanın dışına iter; glifler görünmez.
public enum TextLayout {
    /// Satırın sol kenarı, kutu soluna göre. Satır kutudan genişse orta/sağ negatif döner.
    /// Kutu veya satır ölçüsü sayı değilse ofset 0'dır; metin kutunun solunda kalır.
    public static func originX(alignment: LabelTextAlignment, boxWidth: Double, lineWidth: Double) -> Double {
        guard boxWidth.isFinite, lineWidth.isFinite else { return 0 }
        let line = max(0, lineWidth)
        switch alignment {
        case .left: return 0
        case .center: return (boxWidth - line) / 2
        case .right: return boxWidth - line
        }
    }
}
