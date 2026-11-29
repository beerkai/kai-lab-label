import Foundation

/// Sanal yazıcı çıktı dosyalarının adlandırması: `<tarih>-<şablon>`.
public enum OutputNaming {
    /// Dosya adında sorun çıkaran karakterleri `-` yapar; boş kalırsa "etiket" döner.
    public static func sanitize(_ name: String) -> String {
        let bad = CharacterSet(charactersIn: "/\\:?%*|\"<>").union(.controlCharacters)
        let cleaned = name.unicodeScalars
            .map { bad.contains($0) ? "-" : String($0) }
            .joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "etiket" : cleaned
    }

    /// `2026-11-28-203015-Örnek Etiket`
    public static func fileBase(date: Date, templateName: String, timeZone: TimeZone = .current) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = timeZone
        f.dateFormat = "yyyy-MM-dd-HHmmss"
        return "\(f.string(from: date))-\(sanitize(templateName))"
    }
}
