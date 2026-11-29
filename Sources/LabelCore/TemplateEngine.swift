import Foundation

public struct TemplateContext {
    public var values: [String: String]
    public var counter: Int
    public var date: Date
    /// Gün hesabı bu saat diliminde. Varsayılan Avrupa/İstanbul, yoksa sistem.
    public var timeZone: TimeZone
    /// Doluysa şablondaki `{{tarih}}` ve `{{tarih±N}}` ofsetinin yerine bu kadar gün kullanılır.
    public var dateOffsetDays: Int?
    /// Bu baskıdaki 1 tabanlı sıra. Yoksa `{{sira}}` sayaca düşer.
    public var sequence: Int?
    /// Bu baskının adedi. `{{adet}}` için; alan değeri varsa o kazanır.
    public var quantity: Int?

    public init(
        values: [String: String] = [:],
        counter: Int = 1,
        date: Date = Date(),
        timeZone: TimeZone? = nil,
        dateOffsetDays: Int? = nil,
        sequence: Int? = nil,
        quantity: Int? = nil
    ) {
        self.values = values
        self.counter = counter
        self.date = date
        self.timeZone = timeZone ?? TimeZone(identifier: "Europe/Istanbul") ?? .current
        self.dateOffsetDays = dateOffsetDays
        self.sequence = sequence
        self.quantity = quantity
    }
}

/// Şablonda geçen bir tarih ofseti: `{{tarih+730}}`, `{{tarih+2y}}`.
public struct DateExpression: Equatable {
    /// Alan kimliği: `tarih+730`, `tarih-10`, `tarih+2y`, `tarih+6m`.
    public var key: String
    public var label: String
}

/// `{{ad}}` ve `{{ad:format}}` yer tutucularını çözer.
///
/// Yerleşik değişkenler:
/// - `{{seri}}` → sayaç, `{{seri:0000}}` → 0001
/// - `{{tarih}}` → 26.11.2026, `{{tarih:dd/MM/yy}}` → özel format
/// - `{{tarih+730}}` / `{{tarih-10}}` gün, `{{tarih+6m}}` ay, `{{tarih+2y}}` yıl
/// - `{{ tarih + 730 }}` boşlukları yok sayılır
/// - `{{saat}}` → 18:32
/// - `{{skt}}` / `{{uretim}}` tarih gibi; `{{skt+365}}` gün ekler. Hızlı Bas ofseti yalnızca `tarih`'i ezer.
/// - `{{sira}}` baskıdaki sıra, `{{adet}}` adet. `{{lot}}` ve benzeri boşsa boş metin.
/// Tanımsız ifade olduğu gibi bırakılır.
public enum TemplateEngine {
    public static let builtIns: Set<String> = ["seri", "tarih", "saat", "skt", "uretim", "sira"]
    /// Değer yoksa boş basılır. Bilinmeyen adlar buna girmez; oldukları gibi kalır.
    private static let blankIfMissing: Set<String> = ["lot", "gram", "agirlik", "fiyat", "barkod", "marka", "not", "adet"]
    private static let dateNames: Set<String> = ["tarih", "skt", "uretim"]

    private static let regex: NSRegularExpression = {
        // {{ isim }}, {{ isim:format }}, {{ tarih + 730 }}, {{ tarih+2y:dd/MM/yy }}
        try! NSRegularExpression(
            pattern: #"\{\{\s*([A-Za-z0-9_çğıöşüÇĞİÖŞÜ]+)(?:\s*([+-])\s*(\d+)\s*([dmyDMY])?)?\s*(?::\s*([^}]*?))?\s*\}\}"#
        )
    }()

    private static let looseDate: NSRegularExpression = {
        try! NSRegularExpression(pattern: #"\{\{[^}]*tarih[^}]*\}\}"#, options: [.caseInsensitive])
    }()

    public static func resolve(_ text: String, _ ctx: TemplateContext) -> String {
        let ns = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return text }

        var result = text as NSString
        for m in matches.reversed() {
            let name = ns.substring(with: m.range(at: 1))
            let sign = group(ns, m, 2)
            let amount = group(ns, m, 3).flatMap { Int($0) }
            let unit = group(ns, m, 4)
            let format = group(ns, m, 5)?.trimmingCharacters(in: .whitespaces)
            guard let value = value(name: name, sign: sign, amount: amount, unit: unit, format: format, ctx: ctx) else { continue }
            result = result.replacingCharacters(in: m.range, with: value) as NSString
        }
        return result as String
    }

    /// Metindeki kullanıcı değişkenlerinin adları (yerleşikler ve tarih ofsetleri hariç).
    public static func variableNames(in text: String) -> [String] {
        let ns = text as NSString
        let names = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
            .map { ns.substring(with: $0.range(at: 1)) }
            .filter { !builtIns.contains($0) }
        var seen = Set<String>()
        return names.filter { seen.insert($0).inserted }
    }

    /// `{{tarih+…}}` kalıpları, görünme sırasıyla, tekil.
    public static func dateExpressions(in text: String) -> [DateExpression] {
        let ns = text as NSString
        var seen = Set<String>()
        var out: [DateExpression] = []
        for m in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            let name = ns.substring(with: m.range(at: 1))
            guard name == "tarih", let sign = group(ns, m, 2), let amount = group(ns, m, 3) else { continue }
            let unit = group(ns, m, 4)
            let key = expressionKey(sign: sign, amount: amount, unit: unit)
            guard seen.insert(key).inserted else { continue }
            out.append(DateExpression(key: key, label: expressionLabel(sign: sign, amount: amount, unit: unit)))
        }
        return out
    }

    /// `{{tarih…}}` yazılmış ama çözülemeyen ifadeler. Olduğu gibi basılır.
    public static func invalidDateTokens(in text: String) -> [String] {
        let ns = text as NSString
        let full = NSRange(location: 0, length: ns.length)
        let valid = Set(regex.matches(in: text, range: full).map { ns.substring(with: $0.range) })
        return looseDate.matches(in: text, range: full)
            .map { ns.substring(with: $0.range) }
            .filter { token in
                let body = token.dropFirst(2).dropLast(2).trimmingCharacters(in: .whitespaces)
                return body.lowercased().hasPrefix("tarih") && !valid.contains(token)
            }
    }

    /// Alan kimliği bir tarih ofsetiyse (`tarih+730`) bugünün otomatik doldurulmaması için.
    public static func isDateOffsetField(_ id: String) -> Bool {
        guard let regex = try? NSRegularExpression(pattern: #"^(tarih|skt|uretim)[+-]\d+[dmy]?$"#) else { return false }
        let range = NSRange(location: 0, length: (id as NSString).length)
        return regex.firstMatch(in: id, range: range) != nil
    }

    private static func value(name: String, sign: String?, amount: Int?, unit: String?, format: String?, ctx: TemplateContext) -> String? {
        if sign != nil && !dateNames.contains(name) { return nil }
        switch name {
        case "seri":
            return padded(String(ctx.counter), format)
        case "sira":
            if let typed = typedValue(name, ctx) { return typed }
            return padded(String(ctx.sequence ?? ctx.counter), format)
        case "adet":
            if let typed = typedValue(name, ctx) { return typed }
            if let quantity = ctx.quantity { return String(quantity) }
            return ""
        case "tarih", "skt", "uretim":
            return dateValue(name: name, sign: sign, amount: amount, unit: unit, format: format, ctx: ctx)
        case "saat":
            return formatted(ctx.date, (format?.isEmpty == false) ? format! : "HH:mm", ctx.timeZone)
        default:
            if blankIfMissing.contains(name) { return ctx.values[name] ?? "" }
            return ctx.values[name]
        }
    }

    /// Dolu yazılmış değer. Boş veya yoksa nil; çağıran varsayılana düşer.
    private static func typedValue(_ name: String, _ ctx: TemplateContext) -> String? {
        guard let raw = ctx.values[name]?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        return raw
    }

    private static func padded(_ s: String, _ format: String?) -> String {
        if let f = format, !f.isEmpty, f.allSatisfy({ $0 == "0" }), s.count < f.count {
            return String(repeating: "0", count: f.count - s.count) + s
        }
        return s
    }

    private static func dateValue(name: String, sign: String?, amount: Int?, unit: String?, format: String?, ctx: TemplateContext) -> String {
        let pattern = (format?.isEmpty == false) ? format! : "dd.MM.yyyy"
        if name == "tarih", let forced = ctx.dateOffsetDays {
            return formatted(shift(ctx.date, days: forced, timeZone: ctx.timeZone), pattern, ctx.timeZone)
        }
        if let sign, let amount {
            let key = dateKey(name: name, sign: sign, amount: String(amount), unit: unit)
            if let typed = ctx.values[key]?.trimmingCharacters(in: .whitespacesAndNewlines), !typed.isEmpty {
                return typed
            }
            let moved = shift(ctx.date, sign: sign, amount: amount, unit: unit, timeZone: ctx.timeZone)
            return formatted(moved, pattern, ctx.timeZone)
        }
        if let typed = typedValue(name, ctx) { return typed }
        return formatted(ctx.date, pattern, ctx.timeZone)
    }

    private static func shift(_ date: Date, sign: String, amount: Int, unit: String?, timeZone: TimeZone) -> Date {
        let magnitude = sign == "-" ? -amount : amount
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let component: Calendar.Component
        switch unit?.lowercased() {
        case "y": component = .year
        case "m": component = .month
        default: component = .day
        }
        return cal.date(byAdding: component, value: magnitude, to: date) ?? date
    }

    private static func shift(_ date: Date, days: Int, timeZone: TimeZone) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        return cal.date(byAdding: .day, value: days, to: date) ?? date
    }

    private static func expressionKey(sign: String, amount: String, unit: String?) -> String {
        dateKey(name: "tarih", sign: sign, amount: amount, unit: unit)
    }

    private static func dateKey(name: String, sign: String, amount: String, unit: String?) -> String {
        let u = unit?.lowercased() ?? ""
        let suffix = (u.isEmpty || u == "d") ? "" : u
        return "\(name)\(sign)\(amount)\(suffix)"
    }

    private static func expressionLabel(sign: String, amount: String, unit: String?) -> String {
        let n = amount
        switch unit?.lowercased() {
        case "y": return "Tarih \(sign)\(n) yıl"
        case "m": return "Tarih \(sign)\(n) ay"
        default: return "Tarih \(sign)\(n) gün"
        }
    }

    private static func group(_ ns: NSString, _ m: NSTextCheckingResult, _ index: Int) -> String? {
        let r = m.range(at: index)
        guard r.location != NSNotFound else { return nil }
        return ns.substring(with: r)
    }

    private static func formatted(_ date: Date, _ format: String, _ timeZone: TimeZone) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "tr_TR")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = timeZone
        f.dateFormat = format
        return f.string(from: date)
    }
}

public extension LabelDocument {
    /// Belgedeki tüm kullanıcı değişkenleri.
    var variableNames: [String] {
        var seen = Set<String>()
        var out: [String] = []
        for text in placeholderTexts {
            for n in TemplateEngine.variableNames(in: text) where seen.insert(n).inserted {
                out.append(n)
            }
        }
        return out
    }

    /// Belgedeki `{{tarih+…}}` kalıpları.
    var dateExpressions: [DateExpression] {
        var seen = Set<String>()
        var out: [DateExpression] = []
        for text in placeholderTexts {
            for expr in TemplateEngine.dateExpressions(in: text) where seen.insert(expr.key).inserted {
                out.append(expr)
            }
        }
        return out
    }

    var invalidDateTokens: [String] {
        var seen = Set<String>()
        var out: [String] = []
        for text in placeholderTexts {
            for token in TemplateEngine.invalidDateTokens(in: text) where seen.insert(token).inserted {
                out.append(token)
            }
        }
        return out
    }

    /// Belge seri numarası kullanıyor mu?
    var usesCounter: Bool {
        placeholderTexts.contains { $0.contains("{{seri") }
    }

    private var placeholderTexts: [String] {
        elements.compactMap { el in
            switch el.content {
            case .text(let t): return t.text
            case .barcode(let b): return b.value
            case .qr(let q): return q.value
            default: return nil
            }
        }
    }
}
