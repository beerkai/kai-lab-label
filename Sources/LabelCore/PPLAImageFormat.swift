import Foundation

/// PPLA grafik indirme biçimi. Ayarlar'daki gelişmiş seçenek.
///
/// Kılavuz (Argox PPLA, 4. basım, Aralık 2000, OS serisi): `<STX>Imbfad`.
/// `m` bellek (A = RAM), `b` kılavuzda 'A' (7-bit), `f` dosya türü
/// (`F` HEX, `b` 8-bit BMP, `B` ters BMP, `P`/`p` PCX, `I`/`i` IMG).
/// Ayrı bir "8-bit binary" `b` harfi yok; 8-bit olan dosyanın kendisi.
public enum PPLAImageFormat: String, Codable, CaseIterable, Equatable {
    /// `80xx` kayıtları bitişik, arada CR yok. `FFFF` ile biter.
    case hexPacked
    /// Her `80xx` kaydından sonra CR (v0.1.3). Sahada etiket çıkmadı.
    case hexLines
    /// `<STX>IAb` + 8-bit BMP.
    case bmp

    public var title: String {
        switch self {
        case .hexPacked: return "HEX bitişik"
        case .hexLines: return "HEX satır"
        case .bmp: return "BMP"
        }
    }
}
