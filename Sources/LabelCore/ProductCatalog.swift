import Foundation

/// Hızlı Bas ürün listesi. Dosya: `~/Documents/kai lab. label/Ürünler.json`
public struct ProductCatalog: Codable, Equatable {
    public struct Variation: Codable, Equatable, Identifiable {
        public var id: UUID
        public var name: String
        public var barcode: String
        public var grams: Double?

        public init(id: UUID = UUID(), name: String, barcode: String = "", grams: Double? = nil) {
            self.id = id
            self.name = name
            self.barcode = barcode
            self.grams = grams
        }

        private enum CodingKeys: String, CodingKey { case id, name, barcode, grams }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            self.init(
                id: try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID(),
                name: try c.decodeIfPresent(String.self, forKey: .name) ?? "",
                barcode: try c.decodeIfPresent(String.self, forKey: .barcode) ?? "",
                grams: try c.decodeIfPresent(Double.self, forKey: .grams)
            )
        }
    }

    public struct Item: Codable, Equatable, Identifiable {
        public var id: UUID
        public var name: String
        public var barcode: String
        public var grams: Double?
        public var variations: [Variation]

        public var variationNames: [String] { variations.map(\.name) }

        public init(id: UUID = UUID(), name: String, barcode: String = "", grams: Double? = nil, variations: [String] = []) {
            self.id = id
            self.name = name
            self.barcode = barcode
            self.grams = grams
            self.variations = variations.compactMap { raw in
                let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                return name.isEmpty ? nil : Variation(name: name)
            }
        }

        init(id: UUID, name: String, barcode: String, grams: Double?, details: [Variation]) {
            self.id = id
            self.name = name
            self.barcode = barcode
            self.grams = grams
            self.variations = details
        }

        private enum CodingKeys: String, CodingKey { case id, name, barcode, grams, variations }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            let wires = try c.decodeIfPresent([VariationWire].self, forKey: .variations) ?? []
            self.init(
                id: try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID(),
                name: try c.decode(String.self, forKey: .name),
                barcode: try c.decodeIfPresent(String.self, forKey: .barcode) ?? "",
                grams: try c.decodeIfPresent(Double.self, forKey: .grams),
                details: wires.map(\.variation)
            )
        }
    }

    public var items: [Item]

    public init(items: [Item] = []) {
        self.items = items
    }

    public static var defaultURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("kai lab. label", isDirectory: true)
            .appendingPathComponent("Ürünler.json")
    }

    public static func load(from url: URL = defaultURL) -> ProductCatalog {
        guard let data = try? Data(contentsOf: url),
              let catalog = try? JSONDecoder().decode(ProductCatalog.self, from: data) else {
            return ProductCatalog()
        }
        return catalog
    }

    public func save(to url: URL = defaultURL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(self).write(to: url, options: .atomic)
    }

    public func item(_ id: UUID) -> Item? { items.first { $0.id == id } }

    /// Ad, barkod, gramaj veya varyasyon. Boş sorgu hepsini döner.
    public func search(_ query: String) -> [Item] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return items }
        return items.filter { item in
            if item.name.localizedStandardContains(q) || item.barcode.localizedStandardContains(q) { return true }
            if let grams = item.grams, Self.gramsText(grams).localizedStandardContains(q) { return true }
            return item.variations.contains {
                $0.name.localizedStandardContains(q) || $0.barcode.localizedStandardContains(q)
                    || ($0.grams.map { Self.gramsText($0).localizedStandardContains(q) } ?? false)
            }
        }
    }

    @discardableResult
    public mutating func add(name: String, variations: [String] = []) -> Item? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let i = items.firstIndex(where: { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            return items[i]
        }
        let item = Item(name: trimmed, variations: unique(variations))
        items.append(item)
        items.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        return item
    }

    public mutating func addVariation(_ raw: String, to id: UUID, barcode: String = "", grams: Double? = nil) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let i = items.firstIndex(where: { $0.id == id }) else { return }
        if let j = items[i].variations.firstIndex(where: { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            if !barcode.isEmpty { items[i].variations[j].barcode = barcode }
            if grams != nil { items[i].variations[j].grams = grams }
            return
        }
        items[i].variations.append(Variation(name: trimmed, barcode: barcode, grams: grams))
    }

    public mutating func removeVariation(_ raw: String, from id: UUID) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        items[i].variations.removeAll { $0.name.caseInsensitiveCompare(raw) == .orderedSame }
    }

    public mutating func updateItem(_ id: UUID, name: String, barcode: String, grams: Double?) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        items[i].name = trimmed
        items[i].barcode = barcode.trimmingCharacters(in: .whitespacesAndNewlines)
        items[i].grams = grams
        items.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    public mutating func updateVariation(_ variationID: UUID, in itemID: UUID, name: String, barcode: String, grams: Double?) {
        guard let i = items.firstIndex(where: { $0.id == itemID }),
              let j = items[i].variations.firstIndex(where: { $0.id == variationID }) else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        items[i].variations[j].name = trimmed
        items[i].variations[j].barcode = barcode.trimmingCharacters(in: .whitespacesAndNewlines)
        items[i].variations[j].grams = grams
    }

    /// UTF-8 CSV. Türkçe Excel için `;`. İlk satır başlık.
    public func csvText() -> String {
        var lines = ["urun;varyasyon;barkod;gramaj"]
        for item in items {
            if item.variations.isEmpty {
                lines.append(Self.csvRow([item.name, "", item.barcode, item.grams.map(Self.gramsText) ?? ""]))
            } else {
                for v in item.variations {
                    let barcode = v.barcode.isEmpty ? item.barcode : v.barcode
                    let grams = (v.grams ?? item.grams).map(Self.gramsText) ?? ""
                    lines.append(Self.csvRow([item.name, v.name, barcode, grams]))
                }
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    public func jsonData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }

    /// Mevcut ürün adına ekler. Barkod ve gramaj boşsa dokunulmaz, doluysa yazar.
    public static func importCSV(_ text: String) -> ProductCatalog {
        var catalog = ProductCatalog()
        let lines = text.split(whereSeparator: \.isNewline).map(String.init).filter {
            !$0.trimmingCharacters(in: .whitespaces).isEmpty
        }
        guard let headerLine = lines.first else { return catalog }
        let delim: Character = headerLine.contains(";") ? ";" : ","
        let header = splitCSV(headerLine, delim).map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
        func column(_ names: [String]) -> Int? { header.firstIndex { names.contains($0) } }
        let iName = column(["urun", "ürün", "name", "product", "ad"]) ?? 0
        let iVar = column(["varyasyon", "variation", "var"])
        let iBar = column(["barkod", "barcode", "ean"])
        let iGram = column(["gramaj", "gram", "grams", "g"])
        let body = header.contains(where: { ["urun", "ürün", "name", "product"].contains($0) }) ? lines.dropFirst() : lines[...]
        for line in body {
            let fields = splitCSV(line, delim)
            func field(_ index: Int?) -> String {
                guard let index, index < fields.count else { return "" }
                return fields[index].trimmingCharacters(in: .whitespacesAndNewlines)
            }
            let name = field(iName)
            guard !name.isEmpty else { continue }
            guard let item = catalog.add(name: name) else { continue }
            let variation = field(iVar)
            let barcode = field(iBar)
            let grams = parseGrams(field(iGram))
            if variation.isEmpty {
                if let i = catalog.items.firstIndex(where: { $0.id == item.id }) {
                    if !barcode.isEmpty { catalog.items[i].barcode = barcode }
                    if grams != nil { catalog.items[i].grams = grams }
                }
            } else {
                catalog.addVariation(variation, to: item.id, barcode: barcode, grams: grams)
            }
        }
        return catalog
    }

    public static func importJSON(_ data: Data) -> ProductCatalog? {
        try? JSONDecoder().decode(ProductCatalog.self, from: data)
    }

    public static func gramsText(_ value: Double) -> String {
        if value.rounded() == value { return String(Int(value)) }
        return String(format: "%.2f", value)
    }

    public static func parseGrams(_ raw: String) -> Double? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let normalized = trimmed.replacingOccurrences(of: ",", with: ".")
        return Double(normalized)
    }

    public mutating func remove(id: UUID) {
        items.removeAll { $0.id == id }
    }

    private static func csvRow(_ fields: [String]) -> String {
        fields.map { field in
            if field.contains(";") || field.contains(",") || field.contains("\"") || field.contains("\n") {
                return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
            }
            return field
        }.joined(separator: ";")
    }

    private static func splitCSV(_ line: String, _ delim: Character) -> [String] {
        var out: [String] = []
        var token = ""
        var quoted = false
        var it = line.makeIterator()
        while let ch = it.next() {
            if ch == "\"" {
                if quoted, let peek = it.next() {
                    if peek == "\"" { token.append("\"") } else {
                        quoted = false
                        if peek == delim { out.append(token); token = "" } else { token.append(peek) }
                    }
                } else if quoted {
                    quoted = false
                } else {
                    quoted = true
                }
            } else if ch == delim && !quoted {
                out.append(token)
                token = ""
            } else {
                token.append(ch)
            }
        }
        out.append(token)
        return out
    }

    private func unique(_ values: [String]) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for raw in values {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let key = trimmed.lowercased()
            guard seen.insert(key).inserted else { continue }
            out.append(trimmed)
        }
        return out
    }
}

/// Eski katalog `variations` dizisini düz metin tutuyordu. Yeni kayıt nesne.
private struct VariationWire: Decodable {
    var variation: ProductCatalog.Variation

    init(from decoder: Decoder) throws {
        let box = try decoder.singleValueContainer()
        if let name = try? box.decode(String.self) {
            variation = ProductCatalog.Variation(name: name)
            return
        }
        variation = try box.decode(ProductCatalog.Variation.self)
    }
}

/// Hızlı Bas'ta hatırlanan son seçim.
public struct QuickMemory: Codable, Equatable {
    public var templatePath: String
    public var productID: UUID?
    public var variation: String
    public var offsetDays: Int

    public init(templatePath: String = "", productID: UUID? = nil, variation: String = "", offsetDays: Int = 730) {
        self.templatePath = templatePath
        self.productID = productID
        self.variation = variation
        self.offsetDays = offsetDays
    }

    public static let presetOffsets = [100, 365, 730]
}
