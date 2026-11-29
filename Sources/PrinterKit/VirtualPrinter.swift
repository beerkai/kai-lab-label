import Foundation

/// "Sanal yazıcı": yazıcı yokken PPLB baytlarını dosyaya kaydeder.
/// `~/Documents/kai lab. label/Çıktılar/<tarih>-<şablon>.prn`
public enum VirtualPrinter {
    /// `selectedQueue` içinde sanal yazıcıyı temsil eden değer (gerçek CUPS kuyruk adlarıyla çakışmaz).
    public static let queueID = "__kailabel_virtual__"
    public static let displayName = "Sanal yazıcı (dosyaya kaydet)"

    public static func isVirtual(_ queue: String?) -> Bool { queue == queueID }

    public static var outputDirectory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("kai lab. label", isDirectory: true)
            .appendingPathComponent("Çıktılar", isDirectory: true)
    }

    /// `.prn` dosyasını yazar ve URL'sini döner. Aynı ad varsa `-2`, `-3`… eklenir
    /// (aynı adla `.png` de yazılacağı için ikisi de boş olmalı).
    @discardableResult
    public static func save(_ data: Data, baseName: String, in directory: URL? = nil) throws -> URL {
        let dir = directory ?? outputDirectory
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var candidate = baseName
        var n = 1
        func taken(_ b: String) -> Bool {
            FileManager.default.fileExists(atPath: dir.appendingPathComponent(b + ".prn").path)
                || FileManager.default.fileExists(atPath: dir.appendingPathComponent(b + ".png").path)
        }
        while taken(candidate) {
            n += 1
            candidate = "\(baseName)-\(n)"
        }
        let url = dir.appendingPathComponent(candidate + ".prn")
        try data.write(to: url, options: .atomic)
        return url
    }
}
