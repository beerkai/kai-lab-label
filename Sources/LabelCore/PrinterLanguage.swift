import Foundation

/// Yazıcı komut dili. Belgeye yazılmaz; uygulama ayarıdır.
/// Sahadaki Argox OS-214 plus (Ap4.04) PPLA modunda: PPLB işleri yok sayılıyor.
public enum PrinterLanguage: String, Codable, CaseIterable, Equatable {
    case ppla
    case pplb

    public var title: String {
        switch self {
        case .ppla: return "PPLA"
        case .pplb: return "PPLB"
        }
    }

    /// Kuyruk adından öneri. Varsayılan PPLA. Ad hem PPLA hem PPLB içerirse PPLA.
    public static func suggested(queueName: String?) -> PrinterLanguage {
        let name = queueName?.lowercased() ?? ""
        if name.contains("ppla") { return .ppla }
        if name.contains("pplb") { return .pplb }
        return .ppla
    }
}
