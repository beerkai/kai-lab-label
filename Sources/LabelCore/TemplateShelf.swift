import Foundation

/// Şablon klasörü ve favori. Dosya yerinde kalır; geçmişteki yol bozulmaz.
/// Kayıt: `Şablonlar/raf.json`, anahtar = dosya adı.
public struct TemplateShelf: Codable, Equatable {
    public struct Entry: Codable, Equatable {
        public var folder: String
        public var favorite: Bool

        public init(folder: String = "", favorite: Bool = false) {
            self.folder = folder
            self.favorite = favorite
        }
    }

    public struct Row: Equatable {
        public var fileName: String
        public var title: String
        public init(fileName: String, title: String) {
            self.fileName = fileName
            self.title = title
        }
    }

    public var entries: [String: Entry]
    /// İçinde şablon olmasa da görünen klasör adları.
    public var folders: [String]

    public init(entries: [String: Entry] = [:], folders: [String] = []) {
        self.entries = entries
        self.folders = folders
    }

    private enum CodingKeys: String, CodingKey { case entries, folders }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            entries: try c.decodeIfPresent([String: Entry].self, forKey: .entries) ?? [:],
            folders: try c.decodeIfPresent([String].self, forKey: .folders) ?? []
        )
    }

    public func entry(for fileName: String) -> Entry {
        entries[fileName] ?? Entry()
    }

    public mutating func setFolder(_ folder: String, for fileName: String) {
        var e = entry(for: fileName)
        let name = Self.clean(folder)
        e.folder = name
        entries[fileName] = e
        if !name.isEmpty { addFolder(name) }
    }

    public mutating func setFavorite(_ on: Bool, for fileName: String) {
        var e = entry(for: fileName)
        e.favorite = on
        entries[fileName] = e
    }

    @discardableResult
    public mutating func addFolder(_ raw: String) -> String? {
        let name = Self.clean(raw)
        guard !name.isEmpty else { return nil }
        if !folders.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) {
            folders.append(name)
            folders.sort { $0.localizedStandardCompare($1) == .orderedAscending }
        }
        return folders.first { $0.caseInsensitiveCompare(name) == .orderedSame }
    }

    public func filter(_ rows: [Row], folder: String?, favoritesOnly: Bool, query: String) -> [Row] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return rows.filter { row in
            let e = entry(for: row.fileName)
            if favoritesOnly && !e.favorite { return false }
            if let folder, e.folder != folder { return false }
            if q.isEmpty { return true }
            return row.title.localizedStandardContains(q) || e.folder.localizedStandardContains(q)
        }
    }

    public static func clean(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
