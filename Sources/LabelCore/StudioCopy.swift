import Foundation

// MARK: - Sürüm

public enum AppRelease {
    public static let marketingVersion = "1.2.2"
    public static let repository = "beerkai/kai-lab-label"
    public static let releasesURL = URL(string: "https://github.com/beerkai/kai-lab-label/releases")!

    public static func parseLatestTag(from data: Data) -> String? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let tag = (obj["tag_name"] as? String) ?? (obj["name"] as? String) ?? ""
        let trimmed = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// `remote`, `local`'den büyükse true. `1.0.0-dev` yayınlanmış `1.0.0`'dan eskidir.
    public static func isNewer(_ remote: String, than local: String) -> Bool {
        compare(remote, local) == .orderedDescending
    }

    public static func compare(_ a: String, _ b: String) -> ComparisonResult {
        let av = parts(a)
        let bv = parts(b)
        let n = max(av.numbers.count, bv.numbers.count)
        for i in 0..<n {
            let l = i < av.numbers.count ? av.numbers[i] : 0
            let r = i < bv.numbers.count ? bv.numbers[i] : 0
            if l < r { return .orderedAscending }
            if l > r { return .orderedDescending }
        }
        if av.pre.isEmpty && !bv.pre.isEmpty { return .orderedDescending }
        if !av.pre.isEmpty && bv.pre.isEmpty { return .orderedAscending }
        if av.pre == bv.pre { return .orderedSame }
        return av.pre.compare(bv.pre, options: .caseInsensitive)
    }

    private struct Ver { var numbers: [Int]; var pre: String }

    private static func parts(_ raw: String) -> Ver {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.lowercased().hasPrefix("v") { s.removeFirst() }
        let bits = s.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        let numbers = bits.first.map { piece in
            piece.split(separator: ".").map { Int($0.filter(\.isNumber)) ?? 0 }
        } ?? []
        let pre = bits.count > 1 ? String(bits[1]) : ""
        return Ver(numbers: numbers, pre: pre)
    }
}

// MARK: - Kısayollar

public struct ShortcutItem: Equatable, Identifiable {
    public var id: String { keys + action }
    public var keys: String
    public var action: String
    public var group: String

    public init(keys: String, action: String, group: String) {
        self.keys = keys
        self.action = action
        self.group = group
    }
}

public enum ShortcutCatalog {
    public static let all: [ShortcutItem] = [
        ShortcutItem(keys: "⌘1", action: "Bas", group: "Mod"),
        ShortcutItem(keys: "⌘2", action: "Tasarla", group: "Mod"),
        ShortcutItem(keys: "⌘3", action: "Toplu", group: "Mod"),
        ShortcutItem(keys: "⌘4", action: "Kargo", group: "Mod"),
        ShortcutItem(keys: "⌘N", action: "Yeni etiket", group: "Dosya"),
        ShortcutItem(keys: "⌘O", action: "Aç", group: "Dosya"),
        ShortcutItem(keys: "⌘S", action: "Kaydet", group: "Dosya"),
        ShortcutItem(keys: "⇧⌘S", action: "Farklı kaydet", group: "Dosya"),
        ShortcutItem(keys: "⌘P", action: "Yazdır", group: "Dosya"),
        ShortcutItem(keys: "⌘,", action: "Ayarlar", group: "Dosya"),
        ShortcutItem(keys: "⌘Z", action: "Geri al", group: "Düzen"),
        ShortcutItem(keys: "⇧⌘Z", action: "Yinele", group: "Düzen"),
        ShortcutItem(keys: "⌘C", action: "Kopyala", group: "Düzen"),
        ShortcutItem(keys: "⌘X", action: "Kes", group: "Düzen"),
        ShortcutItem(keys: "⌘V", action: "Yapıştır", group: "Düzen"),
        ShortcutItem(keys: "⌘D", action: "Çoğalt", group: "Düzen"),
        ShortcutItem(keys: "⌘G", action: "Grupla", group: "Düzen"),
        ShortcutItem(keys: "⇧⌘G", action: "Grubu çöz", group: "Düzen"),
        ShortcutItem(keys: "⌘F", action: "Şablon ara", group: "Görünüm"),
        ShortcutItem(keys: "⌘R", action: "Izgara yapışması", group: "Görünüm"),
        ShortcutItem(keys: "⌘⌥←", action: "Sola hizala", group: "Hizala"),
        ShortcutItem(keys: "⌘⌥H", action: "Yatay ortala", group: "Hizala"),
        ShortcutItem(keys: "⌘⌥→", action: "Sağa hizala", group: "Hizala"),
        ShortcutItem(keys: "⌘⌥↑", action: "Üste hizala", group: "Hizala"),
        ShortcutItem(keys: "⌘⌥V", action: "Dikey ortala", group: "Hizala"),
        ShortcutItem(keys: "⌘⌥↓", action: "Alta hizala", group: "Hizala"),
        ShortcutItem(keys: "Ok", action: "0,5 mm kaydır", group: "Tuval"),
        ShortcutItem(keys: "⇧Ok", action: "5 mm kaydır", group: "Tuval"),
        ShortcutItem(keys: "⌥sürükle", action: "Yapışmayı kapat", group: "Tuval")
    ]

    public static var groups: [String] {
        var seen: [String] = []
        for item in all where !seen.contains(item.group) { seen.append(item.group) }
        return seen
    }
}

// MARK: - Yenilikler ve tanıtım

public struct ReleaseHighlight: Equatable, Identifiable {
    public var id: String { symbol + title }
    public var symbol: String
    public var title: String
    public var line: String

    public init(symbol: String, title: String, line: String) {
        self.symbol = symbol
        self.title = title
        self.line = line
    }
}

public struct ReleaseCard: Equatable, Identifiable {
    public var id: String { version }
    public var version: String
    public var title: String
    public var points: [String]
    public var highlights: [ReleaseHighlight]

    public init(version: String, title: String, points: [String], highlights: [ReleaseHighlight] = []) {
        self.version = version
        self.title = title
        self.points = points
        self.highlights = highlights
    }
}

public enum ReleaseStory {
    public static let cards: [ReleaseCard] = [
        ReleaseCard(
            version: "1.2.2",
            title: "Koparma konumu",
            points: [
                "Kuyruk ayarı: baskıdan sonra etiket boşluğu çıtaya gelsin.",
                "Kapalıyken komut gitmez; mevcut durma aynı kalır.",
                "Açıkken PPLA işinin başına <STX>f eklenir. Test et iki etiket basar.",
                "Konsolda durma noktası hazır komutları vardır."
            ],
            highlights: [
                ReleaseHighlight(symbol: "scissors", title: "Koparma", line: "Boşluk çıtaya gelsin."),
                ReleaseHighlight(symbol: "arrow.uturn.backward", title: "Geri besleme", line: "Sonraki etiket başa döner."),
                ReleaseHighlight(symbol: "printer.fill", title: "Test et", line: "İki TEAR TEST etiketi."),
                ReleaseHighlight(symbol: "terminal", title: "Konsol", line: "f220 ve +mm denenebilir.")
            ]
        ),
        ReleaseCard(
            version: "1.2.1",
            title: "Kargo sekmesi",
            points: [
                "Kargo sekmesi: PDF veya görseli bırak, şablon listesine eklemeden yazdır.",
                "Varsayılan ölçü 100×140 mm. 100×150 stokta boş etiket atlamaz.",
                "Baskı türü direkt termal. Ribon gerekmez.",
                "Kırpma, 90° sola, 2 mm pay ve eşik aynı kalır. 100×150 ve 100×100 seçilir."
            ],
            highlights: [
                ReleaseHighlight(symbol: "shippingbox", title: "Kargo", line: "Bırak, 100×140 hazır."),
                ReleaseHighlight(symbol: "thermometer.medium", title: "Direkt termal", line: "Ribonsuz, KI70."),
                ReleaseHighlight(symbol: "crop", title: "Kırp", line: "Boş kenar gider, 2 mm kalır."),
                ReleaseHighlight(symbol: "printer.fill", title: "Yazdır", line: "Kargo sekmesinden tek tuş.")
            ]
        ),
        ReleaseCard(
            version: "1.2.0",
            title: "Kargo çevirici",
            points: [
                "PDF veya görseli bırak: 100×150 mm kargo etiketi hazırlanır.",
                "Beyaz kenar kırpılır, 2 mm baskı payı kalır.",
                "Yatay içerik 90° sola döner. 90° sağa, 180° ve kırpma elle değişir.",
                "Varsayılan ton eşik. Çok sayfa tek tek veya hepsi basılır."
            ],
            highlights: [
                ReleaseHighlight(symbol: "shippingbox", title: "Kargo", line: "Bırak, 100×150 hazır."),
                ReleaseHighlight(symbol: "crop", title: "Kırp", line: "Boş kenar gider, 2 mm kalır."),
                ReleaseHighlight(symbol: "rotate.left", title: "Yön", line: "Yatay etiket 90° sola."),
                ReleaseHighlight(symbol: "barcode", title: "Eşik", line: "Barkod 203 dpi'de keskin.")
            ]
        ),
        ReleaseCard(
            version: "1.1.0",
            title: "Kargo etiketi",
            points: [
                "Baskı türü: ribonlu veya direkt termal. PPLA'da değişince bir kez gider.",
                "100×150 ve 100×100. PDF tuvale bırakılınca etikete sığar.",
                "PDF 203 dpi'de vektörden çizilir. Varsayılan ton eşik.",
                "Çok sayfa: bir sayfa seç veya her sayfayı ayrı etiket bas."
            ],
            highlights: [
                ReleaseHighlight(symbol: "thermometer.medium", title: "Baskı türü", line: "Ribonlu veya direkt termal."),
                ReleaseHighlight(symbol: "shippingbox", title: "Kargo", line: "100×150 ve 100×100 PDF."),
                ReleaseHighlight(symbol: "doc.viewfinder", title: "Keskin PDF", line: "203 dpi, eşik. Beyaz kenar kırpılır."),
                ReleaseHighlight(symbol: "terminal", title: "Konsol", line: "KI70 ve KI71 hazır komut.")
            ]
        ),
        ReleaseCard(
            version: "1.0.1",
            title: "Etiket masası",
            points: [
                "Açılış turu tek pencerede, sabit ölçüde açılır.",
                "DMG penceresinde «Uygulamalar klasörüne sürükle» kesilmez. Uygulama adı KaiLabel.",
                "Geçmişi sıfırla sayacı silmez. Toplu listede Listeyi temizle.",
                "Yer tutucular: SKT, üretim, sıra, adet, lot, gram, fiyat, barkod, marka, not.",
                "Ortalı ve sağa yaslı metin kutunun içinde kalır."
            ],
            highlights: [
                ReleaseHighlight(symbol: "square.grid.2x2", title: "Katalog", line: "Ürün, varyasyon, barkod, gramaj. CSV ve JSON."),
                ReleaseHighlight(symbol: "photo", title: "Logo", line: "PNG, SVG, PDF. Eşik ya da dithering, önizleme 1-bit."),
                ReleaseHighlight(symbol: "square.on.square", title: "Şekiller", line: "Çizgi, kutu, yuvarlatılmış kutu, çerçeve."),
                ReleaseHighlight(symbol: "textformat.size", title: "Metin sığar", line: "Satır kaydırır, kutuya otomatik küçülür."),
                ReleaseHighlight(symbol: "clock.arrow.circlepath", title: "Tekrar bas", line: "Şablon, ürün, adet ve seri. Tek tık."),
                ReleaseHighlight(symbol: "slider.horizontal.3", title: "Kalibrasyon", line: "Boy, boşluk, konum, koyuluk. Grupla ⌘G.")
            ]
        ),
        ReleaseCard(
            version: "0.2.0",
            title: "Sade denetçi",
            points: [
                "Üst çubuk iki satır: logo ve tema, altında Bas, Toplu, Tasarla.",
                "Aranabilir ürün listesi. Katmanlar, ızgara, geri al.",
                "Bitişik HEX baskı yolu aynı kaldı."
            ]
        ),
        ReleaseCard(
            version: "0.1.6",
            title: "Hizalama",
            points: [
                "Sola, ortaya, sağa, üste ve alta hizala.",
                "Ok tuşu 0,5 mm, Shift ile 5 mm. Taşıma geri alınır."
            ]
        ),
        ReleaseCard(
            version: "0.1.5",
            title: "Tarih ve toplu",
            points: [
                "Tarih ofseti: {{tarih+730}}.",
                "Toplu bas: birden fazla ürün satırı ve adet."
            ]
        ),
        ReleaseCard(
            version: "0.1.4",
            title: "Bitişik HEX",
            points: [
                "PPLA bitmap teşhisi.",
                "HEX satırları bitişik gider; kesik komut yazıcıda boşa düşmez."
            ]
        ),
        ReleaseCard(
            version: "0.1.3",
            title: "PPLA",
            points: [
                "Varsayılan yazıcı dili PPLA.",
                "Tam sayfa bitmap, yazıcının kendi fontuna kalmadan."
            ]
        ),
        ReleaseCard(
            version: "0.1.2",
            title: "Pencere",
            points: [
                "1024 genişlikte düzen. 50×50 bobin ölçüsü.",
                "Uygulama ikonu. Açık, koyu ve sistem görünümü."
            ]
        )
    ]
}

public struct OnboardingStep: Equatable, Identifiable {
    public var id: Int { index }
    public var index: Int
    public var title: String
    public var body: String
    public var symbol: String

    public init(index: Int, title: String, body: String, symbol: String) {
        self.index = index
        self.title = title
        self.body = body
        self.symbol = symbol
    }
}

public enum OnboardingStory {
    public static let steps: [OnboardingStep] = [
        OnboardingStep(index: 0, title: "Bas", body: "Şablonu seç, ürünü yaz, adedi çevir. Yazdır tek tuş. Seri numarası kaldığı yerden devam eder.", symbol: "printer.fill"),
        OnboardingStep(index: 1, title: "Tasarla", body: "Metin, barkod, çizgi, kutu ve logo. Önizleme yazıcıya giden 1-bit görüntüdür.", symbol: "square.and.pencil"),
        OnboardingStep(index: 2, title: "Bir kez ayarla", body: "Kalibrasyon sihirbazı etiket boyunu, boşluğu, kaydırmayı ve koyuluğu test deseniyle oturtur.", symbol: "ruler"),
        OnboardingStep(index: 3, title: "Şablon senin", body: "Klasörle, favorile, .kailabel olarak paylaş. Çift tıkla yeniden açılır.", symbol: "folder.fill")
    ]
}

// MARK: - Kalibrasyon

public enum CalibrationStep: String, CaseIterable, Identifiable, Codable {
    case length, gap, offset, density, advanced

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .length: return "Etiket boyu"
        case .gap: return "Boşluk"
        case .offset: return "Konum"
        case .density: return "Koyuluk"
        case .advanced: return "Gelişmiş"
        }
    }

    public var detail: String {
        switch self {
        case .length: return "Etiketin yüksekliği. Test deseni kenarlara değmeli, kesilmemeli."
        case .gap: return "Etiketler arası boşluk. Sürekli ruloysa 0. Bir etiket bir boşluk kadar ilerlemeli."
        case .offset: return "İnce kaydırma. Negatif X sola, negatif Y yukarı. Çerçeve ortaya gelsin."
        case .density: return "Düşük soluk, yüksek yayılır. Barkod okunur, zemin beyaz kalsın."
        case .advanced: return "Ham komut ve eski tanı denemeleri. Günlük baskıda gerekmez."
        }
    }
}

public enum CalibrationPattern {
    /// Mevcut bitmap öğeleriyle test deseni. Kodlayıcıya özel komut yok.
    public static func document(widthMM: Double, heightMM: Double, gapMM: Double, density: Int, offsetXmm: Double, offsetYmm: Double) -> LabelDocument {
        let w = max(10, widthMM)
        let h = max(10, heightMM)
        var doc = LabelDocument(name: "Kalibrasyon", widthMM: w, heightMM: h, gapMM: max(0, gapMM))
        doc.printSettings.density = min(15, max(0, density))
        doc.printSettings.offsetXmm = offsetXmm
        doc.printSettings.offsetYmm = offsetYmm
        let label = String(format: "%.0f × %.0f", w, h)
        doc.elements = [
            LabelElement(name: "Çerçeve", frame: MMRect(x: 1, y: 1, width: w - 2, height: h - 2),
                         content: .rect(RectContent(thicknessMM: 0.4, filled: false, style: .frame))),
            LabelElement(name: "Yatay", frame: MMRect(x: 2, y: h / 2 - 0.2, width: w - 4, height: 0.4),
                         content: .line(LineContent(thicknessMM: 0.3))),
            LabelElement(name: "Dikey", frame: MMRect(x: w / 2 - 0.2, y: 2, width: 0.4, height: h - 4),
                         content: .line(LineContent(thicknessMM: 0.3))),
            LabelElement(name: "Köşe", frame: MMRect(x: 2, y: 2, width: 4, height: 4),
                         content: .rect(RectContent(thicknessMM: 0.3, filled: false, cornerRadiusMM: 1, style: .rounded))),
            LabelElement(name: "Ölçü", frame: MMRect(x: 3, y: 3, width: max(12, w - 8), height: 5),
                         content: .text(TextContent(text: label + " mm", sizePt: 9, bold: true, shrinkToFit: true)))
        ]
        return doc
    }
}
