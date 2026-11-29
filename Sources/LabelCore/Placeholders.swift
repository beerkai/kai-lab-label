import Foundation

/// Alanlar sekmesinde tek tıkla eklenebilen yer tutucu.
public struct PlaceholderToken: Equatable, Identifiable {
    public var id: String { name }
    /// `{{name}}` içindeki ad.
    public var name: String
    public var title: String
    public var detail: String
    /// Bas formuna alan olarak da eklenir. Tarih/sayaç kendisi dolar.
    public var asksUser: Bool
    public var fieldKind: TemplateField.Kind

    public init(name: String, title: String, detail: String, asksUser: Bool, fieldKind: TemplateField.Kind = .text) {
        self.name = name
        self.title = title
        self.detail = detail
        self.asksUser = asksUser
        self.fieldKind = fieldKind
    }

    public var snippet: String { "{{\(name)}}" }
}

/// Yerleşik ve sık kullanılan yer tutucular. `{{tarih}}`, `{{saat}}`, `{{seri}}` zaten vardı.
public enum PlaceholderCatalog {
    public static let tokens: [PlaceholderToken] = [
        PlaceholderToken(name: "tarih", title: "Tarih", detail: "Baskı günü", asksUser: false, fieldKind: .date),
        PlaceholderToken(name: "saat", title: "Saat", detail: "Baskı saati", asksUser: false),
        PlaceholderToken(name: "seri", title: "Seri", detail: "Artan sayaç", asksUser: false, fieldKind: .number),
        PlaceholderToken(name: "sira", title: "Sıra", detail: "Bu baskıdaki sıra", asksUser: false, fieldKind: .number),
        PlaceholderToken(name: "adet", title: "Adet", detail: "Basılan adet", asksUser: true, fieldKind: .number),
        PlaceholderToken(name: "skt", title: "SKT", detail: "Son kullanma. {{skt+365}} gün ekler", asksUser: true, fieldKind: .date),
        PlaceholderToken(name: "uretim", title: "Üretim", detail: "Üretim tarihi, boşsa baskı günü", asksUser: true, fieldKind: .date),
        PlaceholderToken(name: "urun", title: "Ürün", detail: "Ürün adı", asksUser: true),
        PlaceholderToken(name: "var", title: "Varyasyon", detail: "Gramaj veya çeşit", asksUser: true),
        PlaceholderToken(name: "lot", title: "Lot", detail: "Lot numarası", asksUser: true),
        PlaceholderToken(name: "gram", title: "Gram", detail: "Gramaj", asksUser: true),
        PlaceholderToken(name: "agirlik", title: "Ağırlık", detail: "Ağırlık", asksUser: true),
        PlaceholderToken(name: "fiyat", title: "Fiyat", detail: "Satış fiyatı", asksUser: true),
        PlaceholderToken(name: "barkod", title: "Barkod", detail: "Barkod değeri", asksUser: true),
        PlaceholderToken(name: "marka", title: "Marka", detail: "Marka adı", asksUser: true),
        PlaceholderToken(name: "not", title: "Not", detail: "Serbest not", asksUser: true)
    ]

    public static func token(_ name: String) -> PlaceholderToken? {
        tokens.first { $0.name == name }
    }
}
