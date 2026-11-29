import Foundation

/// Hazır etiket ölçüsü. Boşluk (gap) preset'e dahil değildir; belgedeki değer korunur.
public struct LabelSizePreset: Equatable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let widthMM: Double
    public let heightMM: Double

    public init(id: String, name: String, widthMM: Double, heightMM: Double) {
        self.id = id
        self.name = name
        self.widthMM = widthMM
        self.heightMM = heightMM
    }

    /// 50 × 50 mm kare, gap-sensing bobin (die-cut). Yeni şablonların varsayılanı.
    public static let bobin50 = LabelSizePreset(
        id: "50x50-bobin",
        name: "50 × 50 mm (bobin)",
        widthMM: 50,
        heightMM: 50
    )

    public static let all: [LabelSizePreset] = [
        .bobin50,
        LabelSizePreset(id: "100x50", name: "100 × 50 mm", widthMM: 100, heightMM: 50),
        LabelSizePreset(id: "58x40", name: "58 × 40 mm", widthMM: 58, heightMM: 40),
        LabelSizePreset(id: "50x30", name: "50 × 30 mm", widthMM: 50, heightMM: 30),
        LabelSizePreset(id: "40x25", name: "40 × 25 mm", widthMM: 40, heightMM: 25)
    ]

    public static func matching(widthMM: Double, heightMM: Double) -> LabelSizePreset? {
        all.first { abs($0.widthMM - widthMM) < 0.05 && abs($0.heightMM - heightMM) < 0.05 }
    }
}

public extension LabelDocument {
    /// Die-cut bobin için mevcut varsayılan boşluk. Kod ve belgeler 3 mm kullanıyor.
    static let defaultGapMM: Double = 3

    /// Yeni şablon: 50 × 50 mm bobin, gap = `defaultGapMM`.
    static func newTemplate(name: String = "Yeni Etiket") -> LabelDocument {
        LabelDocument(
            name: name,
            widthMM: LabelSizePreset.bobin50.widthMM,
            heightMM: LabelSizePreset.bobin50.heightMM,
            gapMM: defaultGapMM
        )
    }

    /// Ölçüyü hazır ayardan alır. Boşluğu değiştirmez.
    mutating func apply(_ preset: LabelSizePreset) {
        widthMM = preset.widthMM
        heightMM = preset.heightMM
    }
}
