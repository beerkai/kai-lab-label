import Foundation

public extension LabelDocument {
    /// "100 × 50 mm"
    var sizeSummary: String {
        "\(Self.trimmed(widthMM)) × \(Self.trimmed(heightMM)) mm"
    }

    /// Öğe türlerinin kısa özeti: "seri + barkod + QR". Çizgi/kutu sayılmaz.
    var elementSummary: String {
        var parts: [String] = []
        if usesCounter { parts.append("seri") }
        if elements.contains(where: { $0.content.kind == .barcode }) { parts.append("barkod") }
        if elements.contains(where: { $0.content.kind == .qr }) { parts.append("QR") }
        if elements.contains(where: { $0.content.kind == .image }) { parts.append("görsel") }
        if parts.isEmpty {
            parts.append(elements.contains(where: { $0.content.kind == .text }) ? "metin" : "boş")
        }
        return parts.joined(separator: " + ")
    }

    /// Şablon kartı alt satırı: "100 × 50 mm · seri + QR"
    var cardSubtitle: String { "\(sizeSummary) · \(elementSummary)" }

    private static func trimmed(_ v: Double) -> String {
        v.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(v)) : String(format: "%.1f", v)
    }
}
