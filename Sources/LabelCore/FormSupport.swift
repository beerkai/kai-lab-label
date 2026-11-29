import Foundation

// Bas ekranı formunun saf mantığı (UI'dan bağımsız, test edilebilir).

public extension TemplateField {
    /// `.date` alanlarının değer biçimi
    static let dateFormat = "dd.MM.yyyy"

    static func formatDate(_ date: Date, timeZone: TimeZone = .current) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = timeZone
        f.dateFormat = dateFormat
        return f.string(from: date)
    }

    static func parseDate(_ string: String, timeZone: TimeZone = .current) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = timeZone
        f.dateFormat = dateFormat
        return f.date(from: string)
    }
}

public extension LabelDocument {
    /// Şablon açıldığında formun başlangıç değerleri.
    /// Sıra: hatırlanan değer (`remember` açıksa) → alan varsayılanı → tür varsayılanı (tarih: bugün, seçim: ilk seçenek).
    func initialFormValues(today: Date = Date(), remembered: [String: String] = [:], timeZone: TimeZone = .current) -> [String: String] {
        var out: [String: String] = [:]
        for f in fields {
            var v = f.defaultValue
            if f.remember, let r = remembered[f.id], !r.isEmpty { v = r }
            if v.isEmpty {
                switch f.kind {
                case .date:
                    // {{tarih+N}} kendi hesabını yapsın; boş alan bugünü yazıp ofseti ezmesin.
                    if !TemplateEngine.isDateOffsetField(f.id) {
                        v = TemplateField.formatDate(today, timeZone: timeZone)
                    }
                case .choice: v = f.options.first ?? ""
                case .text, .number: break
                }
            }
            out[f.id] = v
        }
        return out
    }

    /// Zorunlu olup boş olan alanlar (formda kırmızı çerçeve, Yazdır devre dışı).
    func missingRequiredFields(values: [String: String]) -> [TemplateField] {
        fields.filter { f in
            f.isRequired && (values[f.id] ?? f.defaultValue).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    /// Önizleme gezinmesi için seri etiketi: ilk `{{seri…}}` içeren öğenin çözülmüş metni
    /// (öncelik: barkod → metin → QR). Seri kullanılmıyorsa nil.
    func serialLabel(counter: Int, values: [String: String], date: Date = Date()) -> String? {
        let ctx = TemplateContext(values: values, counter: counter, date: date)
        func candidates(_ pick: (ElementContent) -> String?) -> String? {
            for el in elements {
                if let t = pick(el.content), t.contains("{{seri") { return TemplateEngine.resolve(t, ctx) }
            }
            return nil
        }
        return candidates { if case .barcode(let b) = $0 { return b.value } else { return nil } }
            ?? candidates { if case .text(let t) = $0 { return t.text } else { return nil } }
            ?? candidates { if case .qr(let q) = $0 { return q.value } else { return nil } }
    }
}

// MARK: - Tasarla › Alanlar: otomatik öneri

public extension LabelDocument {
    /// Belgedeki `{{değişken}}`'ler içinde henüz alanı olmayanlar için önerilen alanlar (görünme sırasıyla).
    var suggestedFields: [TemplateField] {
        let existing = Set(fields.map(\.id))
        let plain = variableNames
            .filter { !existing.contains($0) }
            .map { TemplateField(id: $0, label: TemplateField.defaultLabel(for: $0), defaultValue: variables[$0] ?? "") }
        let dates = dateExpressions
            .filter { !existing.contains($0.key) }
            .map { TemplateField(id: $0.key, label: $0.label, kind: .date) }
        return plain + dates
    }

    /// Alanı olup belgede artık kullanılmayan değişkenler (listede "kullanılmıyor" uyarısı için).
    var unusedFieldIDs: [String] {
        let used = Set(variableNames).union(dateExpressions.map(\.key))
        return fields.map(\.id).filter { !used.contains($0) }
    }

    mutating func addSuggestedFields() {
        fields.append(contentsOf: suggestedFields)
    }
}
