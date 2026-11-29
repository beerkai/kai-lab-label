import Foundation

/// Kalıcı uygulama durumu: baskı geçmişi, şablon başına seri sayacı, hatırlanan alan değerleri.
/// Dosya: `~/Library/Application Support/kai lab. label/state.json`
public struct PrintState: Codable, Equatable {
    public static let maxHistory = 50

    /// En yeni başta.
    public var history: [PrintRecord]
    /// Şablon yolu → bir sonraki seri numarası
    public var counters: [String: Int]
    /// Şablon yolu → son girilen alan değerleri (yalnızca `remember` açık alanlar)
    public var remembered: [String: [String: String]]
    /// Hızlı Bas'ın son şablon / ürün / varyasyon / gün ofseti
    public var quick: QuickMemory?
    /// Kuyruk kimliği → baskı kaydırması (mm)
    public var shifts: [String: QueueShift]
    /// Son toplu basım listesi.
    public var batch: BatchJob?

    public init(history: [PrintRecord] = [], counters: [String: Int] = [:], remembered: [String: [String: String]] = [:], quick: QuickMemory? = nil, shifts: [String: QueueShift] = [:], batch: BatchJob? = nil) {
        self.history = history
        self.counters = counters
        self.remembered = remembered
        self.quick = quick
        self.shifts = shifts
        self.batch = batch
    }

    private enum CodingKeys: String, CodingKey { case history, counters, remembered, quick, shifts, batch }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            history: try c.decodeIfPresent([PrintRecord].self, forKey: .history) ?? [],
            counters: try c.decodeIfPresent([String: Int].self, forKey: .counters) ?? [:],
            remembered: try c.decodeIfPresent([String: [String: String]].self, forKey: .remembered) ?? [:],
            quick: try c.decodeIfPresent(QuickMemory.self, forKey: .quick),
            shifts: try c.decodeIfPresent([String: QueueShift].self, forKey: .shifts) ?? [:],
            batch: try c.decodeIfPresent(BatchJob.self, forKey: .batch)
        )
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(history, forKey: .history)
        try c.encode(counters, forKey: .counters)
        try c.encode(remembered, forKey: .remembered)
        try c.encodeIfPresent(quick, forKey: .quick)
        try c.encode(shifts, forKey: .shifts)
        try c.encodeIfPresent(batch, forKey: .batch)
    }

    // MARK: Mantık

    public mutating func record(_ r: PrintRecord) {
        history.insert(r, at: 0)
        if history.count > Self.maxHistory { history.removeLast(history.count - Self.maxHistory) }
    }

    /// Yalnızca baskı kayıtlarını siler. Sayaç, şablon hafızası ve toplu liste durur.
    public mutating func clearHistory() {
        history = []
    }

    public func recent(_ limit: Int = 5) -> [PrintRecord] { Array(history.prefix(limit)) }

    public func counter(for path: String) -> Int? { counters[path] }

    public mutating func setCounter(_ value: Int, for path: String) { counters[path] = value }

    /// Şablon dosyası yeniden adlandırılınca sayaç / hafıza / geçmiş yeni yola taşınır.
    public mutating func renamePath(from old: String, to new: String) {
        guard old != new else { return }
        if let c = counters.removeValue(forKey: old) { counters[new] = c }
        if let r = remembered.removeValue(forKey: old) { remembered[new] = r }
        if quick?.templatePath == old { quick?.templatePath = new }
        for i in history.indices where history[i].templatePath == old { history[i].templatePath = new }
    }

    /// Yalnızca `remember` açık alanların değerlerini saklar.
    public mutating func remember(values: [String: String], fields: [TemplateField], for path: String) {
        var kept: [String: String] = [:]
        for f in fields where f.remember { kept[f.id] = values[f.id] ?? "" }
        if kept.isEmpty { remembered.removeValue(forKey: path) } else { remembered[path] = kept }
    }

    public mutating func rememberQuick(_ memory: QuickMemory) { quick = memory }

    public mutating func rememberBatch(_ job: BatchJob) { batch = job }

    public func shift(for queue: String) -> QueueShift? { shifts[queue] }

    public mutating func setShift(_ shift: QueueShift, for queue: String) {
        if shift.isDefaultPlacement {
            shifts.removeValue(forKey: queue)
        } else {
            shifts[queue] = shift
        }
    }

    // MARK: Dosya

    public static func encoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }

    public static func decoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }

    /// Dosya yoksa boş durum. Bozuksa `.bak` olarak kenara alınır, boş durum döner.
    public static func load(from url: URL) -> PrintState {
        guard let data = try? Data(contentsOf: url) else { return PrintState() }
        if let s = try? decoder().decode(PrintState.self, from: data) { return s }
        let bak = url.deletingPathExtension().appendingPathExtension("json.bak")
        try? FileManager.default.removeItem(at: bak)
        try? FileManager.default.moveItem(at: url, to: bak)
        return PrintState()
    }

    public func save(to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Self.encoder().encode(self).write(to: url, options: .atomic)
    }

    public static var defaultURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("kai lab. label", isDirectory: true)
            .appendingPathComponent("state.json")
    }
}

/// "az önce", "bugün 17:40", "dün 17:40", "26.11 17:40", "26.11.2025 17:40"
public enum RelativeTime {
    public static func describe(_ date: Date, now: Date = Date(), timeZone: TimeZone = .current) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = cal
        f.timeZone = timeZone

        let delta = now.timeIntervalSince(date)
        if delta >= 0 && delta < 60 { return "az önce" }

        f.dateFormat = "HH:mm"
        let time = f.string(from: date)
        if cal.isDate(date, inSameDayAs: now) { return "bugün \(time)" }
        if let y = cal.date(byAdding: .day, value: -1, to: now), cal.isDate(date, inSameDayAs: y) { return "dün \(time)" }
        let sameYear = cal.component(.year, from: date) == cal.component(.year, from: now)
        f.dateFormat = sameYear ? "dd.MM HH:mm" : "dd.MM.yyyy HH:mm"
        return f.string(from: date)
    }
}
