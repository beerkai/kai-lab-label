import Foundation

/// Baskı konumunun nokta hesabı. Bitmap kaydırılmaz ve kırpılmaz.
///
/// PPLA kılavuzu (4. basım):
/// - `Cxxxx` sol kenar boşluğudur; `C0100` = 1 inç (0,01 inç birimi, nokta değil). EEPROM'a yazılmaz
///   ama birimi `1Y` ile aynı değildir. Üretimde gönderilmez.
/// - `1Y11000yyyyxxxx` koordinatı, o anki `Dwh` pikselindedir. `D11` OS-214'te 0,0049 inç (1 nokta, 203 dpi).
///   `D22` her birimi 2 katına çıkar: merhaba `D22` + sütun `0100` ≈ 200 nokta ≈ 25 mm, yani ortaya yakın.
///   Üretim `D11` kalır; aksi halde bitmap de 2 kat büyür.
/// - Orijin sol alttır. X sağa, Y yukarı artar. Pozitif ince Y (aşağı) `yyyy`'den düşülür.
///
/// Varsayılan hiza **orta**: 50 mm etiket, kaydırmasız `D11` işi sütun 0'dan (kafanın solu) basıldığı için
/// etikette sola kaçıyordu. +23 mm denemesi ortaya yakındı. (104 − 50) / 2 = 27 mm.
public enum PrintPlacement {
    public static let defaultHeadWidthMM = 104.0

    /// `1Y` sütunu, D11 nokta. İnce ayar (`shift.xMM`) eklenir. Negatif dönebilir; kodlayıcı 0…9999'a kısar.
    public static func columnDots(labelWidthMM: Double, shift: QueueShift, dpi: Int) -> Int {
        let label = Units.dots(labelWidthMM, dpi: dpi)
        let head = Units.dots(shift.headWidthMM, dpi: dpi)
        let base: Int
        switch shift.horizontal {
        case .left:
            base = 0
        case .center:
            base = (head - label) / 2
        case .right:
            base = head - label
        case .custom:
            base = Units.dots(shift.customStartMM, dpi: dpi)
        }
        return base + Units.dots(shift.xMM, dpi: dpi)
    }

    /// PPLA `yyyy`. Pozitif ince ayar etikette aşağı iner.
    public static func pplaRowDots(templateYDots: Int, fineYMM: Double, dpi: Int) -> Int {
        templateYDots - Units.dots(fineYMM, dpi: dpi)
    }

    /// PPLB `R` düşey bileşeni. Orijin sol üst, Y aşağı. Komut biçimi değişmez.
    public static func pplbRowDots(templateYDots: Int, fineYMM: Double, dpi: Int) -> Int {
        templateYDots + Units.dots(fineYMM, dpi: dpi)
    }
}

/// Seçili öğelerin çerçevesini hizalar. Metin hizası (`LabelTextAlignment`) ayrıdır.
public enum AlignAxis: String, CaseIterable {
    case left, centerX, right, top, centerY, bottom
}

public enum AlignTarget {
    /// Etiketin kenarı.
    case label
    /// Seçimin çevreleyen kutusu.
    case selection
}

public enum ElementAlign {
    public static func apply(
        elements: inout [LabelElement],
        ids: Set<UUID>,
        axis: AlignAxis,
        target: AlignTarget,
        labelWidth: Double,
        labelHeight: Double
    ) {
        let indexes = elements.indices.filter { ids.contains(elements[$0].id) }
        guard !indexes.isEmpty else { return }
        let frames = indexes.map { elements[$0].frame }
        let boxX: Double
        let boxY: Double
        let boxW: Double
        let boxH: Double
        switch target {
        case .label:
            boxX = 0
            boxY = 0
            boxW = labelWidth
            boxH = labelHeight
        case .selection:
            boxX = frames.map(\.x).min() ?? 0
            boxY = frames.map(\.y).min() ?? 0
            let maxX = frames.map { $0.x + $0.width }.max() ?? boxX
            let maxY = frames.map { $0.y + $0.height }.max() ?? boxY
            boxW = maxX - boxX
            boxH = maxY - boxY
        }
        for i in indexes {
            var frame = elements[i].frame
            switch axis {
            case .left: frame.x = boxX
            case .centerX: frame.x = boxX + (boxW - frame.width) / 2
            case .right: frame.x = boxX + boxW - frame.width
            case .top: frame.y = boxY
            case .centerY: frame.y = boxY + (boxH - frame.height) / 2
            case .bottom: frame.y = boxY + boxH - frame.height
            }
            elements[i].frame = frame
        }
    }
}
