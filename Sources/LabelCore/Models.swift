import Foundation

// MARK: - Belge

/// Bir etiket şablonu. `.kailabel` dosyası bunun JSON halidir.
/// Tüm konum/ölçüler milimetre (mm) cinsindendir; dot'a çevirme `Units` ile yapılır.
public struct LabelDocument: Codable, Equatable {
    /// Güncel dosya şeması.
    /// 1 → 2: `fields`. 2 → 3: metin sığdırma, görsel tonu, şekil stili, grup. Eski anahtarlar yoksa varsayılan.
    public static let currentFormatVersion = 3

    public var formatVersion: Int
    public var name: String
    public var widthMM: Double
    public var heightMM: Double
    /// Etiketler arası boşluk (die-cut). Sürekli rulo için 0.
    public var gapMM: Double
    public var dpi: Int
    public var printSettings: PrintSettings
    public var elements: [LabelElement]
    /// Kullanıcı değişkenlerinin varsayılan değerleri: `{{urun}}` → variables["urun"]
    public var variables: [String: String]
    /// Bas ekranında sorulan alanlar (sıra = form sırası). formatVersion ≥ 2.
    public var fields: [TemplateField]

    private enum CodingKeys: String, CodingKey {
        case formatVersion, name, widthMM, heightMM, gapMM, dpi, printSettings, elements, variables, fields
    }

    public init(
        formatVersion: Int = LabelDocument.currentFormatVersion,
        name: String = "Yeni Etiket",
        widthMM: Double = LabelSizePreset.bobin50.widthMM,
        heightMM: Double = LabelSizePreset.bobin50.heightMM,
        gapMM: Double = LabelDocument.defaultGapMM,
        dpi: Int = 203,
        printSettings: PrintSettings = PrintSettings(),
        elements: [LabelElement] = [],
        variables: [String: String] = [:],
        fields: [TemplateField] = []
    ) {
        self.formatVersion = formatVersion
        self.name = name
        self.widthMM = widthMM
        self.heightMM = heightMM
        self.gapMM = gapMM
        self.dpi = dpi
        self.printSettings = printSettings
        self.elements = elements
        self.variables = variables
        self.fields = fields
    }

    /// Geriye uyumlu okuma: `formatVersion` ve `fields` yoksa (v1) alanlar `variables` + belgedeki `{{değişken}}`'lerden türetilir.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let version = try c.decodeIfPresent(Int.self, forKey: .formatVersion) ?? 1
        let name = try c.decode(String.self, forKey: .name)
        let widthMM = try c.decode(Double.self, forKey: .widthMM)
        let heightMM = try c.decode(Double.self, forKey: .heightMM)
        let gapMM = try c.decode(Double.self, forKey: .gapMM)
        let dpi = try c.decode(Int.self, forKey: .dpi)
        let printSettings = try c.decode(PrintSettings.self, forKey: .printSettings)
        let elements = try c.decode([LabelElement].self, forKey: .elements)
        let variables = try c.decode([String: String].self, forKey: .variables)
        let fields = try c.decodeIfPresent([TemplateField].self, forKey: .fields)

        self.init(
            formatVersion: max(version, LabelDocument.currentFormatVersion),
            name: name, widthMM: widthMM, heightMM: heightMM, gapMM: gapMM, dpi: dpi,
            printSettings: printSettings, elements: elements, variables: variables,
            fields: fields ?? []
        )
        if fields == nil {
            self.fields = TemplateField.derived(from: self)
        }
    }
}

// MARK: - Bas ekranı alanları

/// Bas ekranında kullanıcıya sorulan bir alan: `{{id}}` değişkenine bağlanır.
public struct TemplateField: Codable, Equatable, Identifiable {
    public enum Kind: String, Codable, CaseIterable {
        case text, number, date, choice
    }

    /// Değişken adı: "urun" → `{{urun}}`
    public var id: String
    /// Formda görünen ad: "Ürün"
    public var label: String
    public var kind: Kind
    /// `.date` için boş = bugün; biçim `dd.MM.yyyy`.
    public var defaultValue: String
    /// `.choice` seçenekleri
    public var options: [String]
    /// Son girilen değeri hatırla
    public var remember: Bool
    /// Zorunlu alan: boşsa Yazdır devre dışı.
    public var isRequired: Bool

    public init(id: String, label: String, kind: Kind = .text, defaultValue: String = "",
                options: [String] = [], remember: Bool = false, isRequired: Bool = false) {
        self.id = id
        self.label = label
        self.kind = kind
        self.defaultValue = defaultValue
        self.options = options
        self.remember = remember
        self.isRequired = isRequired
    }

    private enum CodingKeys: String, CodingKey {
        case id, label, kind, defaultValue, options, remember, isRequired
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let id = try c.decode(String.self, forKey: .id)
        self.init(
            id: id,
            label: try c.decodeIfPresent(String.self, forKey: .label) ?? id,
            kind: try c.decodeIfPresent(Kind.self, forKey: .kind) ?? .text,
            defaultValue: try c.decodeIfPresent(String.self, forKey: .defaultValue) ?? "",
            options: try c.decodeIfPresent([String].self, forKey: .options) ?? [],
            remember: try c.decodeIfPresent(Bool.self, forKey: .remember) ?? false,
            isRequired: try c.decodeIfPresent(Bool.self, forKey: .isRequired) ?? false
        )
    }

    /// Değişken adından okunabilir ad: "urun" → "Urun".
    public static func defaultLabel(for name: String) -> String {
        guard let first = name.first else { return name }
        return String(first).uppercased() + name.dropFirst()
    }

    /// Belgedeki `{{değişken}}`'lerden (yerleşikler hariç) alan listesi; varsayılan `variables`'tan gelir.
    public static func derived(from doc: LabelDocument) -> [TemplateField] {
        doc.variableNames.map { name in
            TemplateField(id: name, label: defaultLabel(for: name), kind: .text, defaultValue: doc.variables[name] ?? "")
        }
    }
}

/// Bir baskının kaydı (geçmiş + "tekrar bas").
public struct PrintRecord: Codable, Identifiable, Equatable {
    public var id: UUID
    public var templateName: String
    public var templatePath: String
    public var date: Date
    public var count: Int
    public var values: [String: String]
    public var counterStart: Int?
    /// Baskı anındaki ürün adı. Eski kayıtlarda yok.
    public var productName: String?
    /// Baskı anındaki varyasyon. Yoksa `nil` veya boş.
    public var variation: String?

    public init(id: UUID = UUID(), templateName: String, templatePath: String, date: Date = Date(),
                count: Int, values: [String: String] = [:], counterStart: Int? = nil,
                productName: String? = nil, variation: String? = nil) {
        self.id = id
        self.templateName = templateName
        self.templatePath = templatePath
        self.date = date
        self.count = count
        self.values = values
        self.counterStart = counterStart
        self.productName = productName
        self.variation = variation
    }

    private enum CodingKeys: String, CodingKey {
        case id, templateName, templatePath, date, count, values, counterStart, productName, variation
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID(),
            templateName: try c.decodeIfPresent(String.self, forKey: .templateName) ?? "",
            templatePath: try c.decodeIfPresent(String.self, forKey: .templatePath) ?? "",
            date: try c.decodeIfPresent(Date.self, forKey: .date) ?? Date(),
            count: try c.decodeIfPresent(Int.self, forKey: .count) ?? 1,
            values: try c.decodeIfPresent([String: String].self, forKey: .values) ?? [:],
            counterStart: try c.decodeIfPresent(Int.self, forKey: .counterStart),
            productName: try c.decodeIfPresent(String.self, forKey: .productName),
            variation: try c.decodeIfPresent(String.self, forKey: .variation)
        )
    }

    /// Geçmiş satırının başlığı: şablon adı.
    public var historyTitle: String { templateName }

    /// İkinci satır. Ürün, varyasyon, adet ve seri aralığı; boş parçalar yazılmaz.
    public var historyDetail: String {
        var bits: [String] = []
        if let productName, !productName.trimmingCharacters(in: .whitespaces).isEmpty { bits.append(productName) }
        if let variation, !variation.trimmingCharacters(in: .whitespaces).isEmpty { bits.append(variation) }
        bits.append("\(max(count, 0)) adet")
        if let range = serialRange {
            bits.append("\(range.lowerBound)–\(range.upperBound)")
        }
        return bits.joined(separator: " · ")
    }
}

public extension LabelDocument {
    /// Şablon değişkenlerinin değerleri: `variables` → alan varsayılanları → `overrides` (formdan girilenler).
    func templateValues(overrides: [String: String] = [:]) -> [String: String] {
        var out = variables
        for f in fields where !f.defaultValue.isEmpty {
            out[f.id] = f.defaultValue
        }
        for (k, v) in overrides { out[k] = v }
        return out
    }
}

public struct PrintSettings: Codable, Equatable {
    /// Baskı koyuluğu (PPLB `D`): 0…15
    public var density: Int
    /// Baskı hızı (PPLB `S`). Geçerli değerler modele göre değişir; OS-214 plus için kılavuzdan doğrula.
    public var speed: Int
    /// Etiket başına kopya (PPLB `P`)
    public var copies: Int
    /// Referans noktası kaydırma (PPLB `R`) — kalibrasyon için
    public var offsetXmm: Double
    public var offsetYmm: Double
    /// true → `ZT` (üstten bas), false → `ZB`
    public var topFirst: Bool
    /// Satır sonu CRLF mi (true) yoksa sadece LF mi (false)
    public var useCRLF: Bool
    /// PPLB/EPL `GW` komutunda 0 biti = siyah. Baskı negatif çıkarsa bunu değiştir.
    public var gwZeroIsBlack: Bool
    /// Gri → siyah/beyaz eşiği (0…255). Küçük değer = daha az siyah.
    public var threshold: Int
    /// Ribonlu (termal transfer) veya direkt termal. Eski şablonlarda yoksa ribonlu.
    public var media: PrintMedia

    public init(
        density: Int = 8,
        speed: Int = 3,
        copies: Int = 1,
        offsetXmm: Double = 0,
        offsetYmm: Double = 0,
        topFirst: Bool = true,
        useCRLF: Bool = true,
        gwZeroIsBlack: Bool = true,
        threshold: Int = 128,
        media: PrintMedia = .ribbon
    ) {
        self.density = density
        self.speed = speed
        self.copies = copies
        self.offsetXmm = offsetXmm
        self.offsetYmm = offsetYmm
        self.topFirst = topFirst
        self.useCRLF = useCRLF
        self.gwZeroIsBlack = gwZeroIsBlack
        self.threshold = threshold
        self.media = media
    }

    private enum CodingKeys: String, CodingKey {
        case density, speed, copies, offsetXmm, offsetYmm, topFirst, useCRLF, gwZeroIsBlack, threshold, media
    }

    /// `media` yoksa ribonlu. Eski `.kailabel` dosyaları böyle açılır.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            density: try c.decodeIfPresent(Int.self, forKey: .density) ?? 8,
            speed: try c.decodeIfPresent(Int.self, forKey: .speed) ?? 3,
            copies: try c.decodeIfPresent(Int.self, forKey: .copies) ?? 1,
            offsetXmm: try c.decodeIfPresent(Double.self, forKey: .offsetXmm) ?? 0,
            offsetYmm: try c.decodeIfPresent(Double.self, forKey: .offsetYmm) ?? 0,
            topFirst: try c.decodeIfPresent(Bool.self, forKey: .topFirst) ?? true,
            useCRLF: try c.decodeIfPresent(Bool.self, forKey: .useCRLF) ?? true,
            gwZeroIsBlack: try c.decodeIfPresent(Bool.self, forKey: .gwZeroIsBlack) ?? true,
            threshold: try c.decodeIfPresent(Int.self, forKey: .threshold) ?? 128,
            media: try c.decodeIfPresent(PrintMedia.self, forKey: .media) ?? .ribbon
        )
    }
}

// MARK: - Öğeler

public struct MMRect: Codable, Equatable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x; self.y = y; self.width = width; self.height = height
    }
}

public enum Rotation: Int, Codable, CaseIterable {
    case r0 = 0, r90 = 90, r180 = 180, r270 = 270
}

public struct LabelElement: Codable, Identifiable, Equatable {
    public var id: UUID
    public var name: String
    /// Döndürülmemiş kutu; döndürme kutunun merkezi etrafında uygulanır.
    public var frame: MMRect
    public var rotation: Rotation
    public var content: ElementContent
    /// Önizleme ve baskıda çizilmez. Katman listesinde durur.
    public var isHidden: Bool
    /// Taşıma, yön tuşu ve hizalama bu öğeyi atlar.
    public var isLocked: Bool
    /// Aynı kimlikli öğeler birlikte taşınır, kilitlenir ve hizalanır. `nil` = grup yok.
    public var groupID: UUID?

    public init(id: UUID = UUID(), name: String, frame: MMRect, rotation: Rotation = .r0, content: ElementContent, isHidden: Bool = false, isLocked: Bool = false, groupID: UUID? = nil) {
        self.id = id
        self.name = name
        self.frame = frame
        self.rotation = rotation
        self.content = content
        self.isHidden = isHidden
        self.isLocked = isLocked
        self.groupID = groupID
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, frame, rotation, content, isHidden, isLocked, groupID
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try c.decode(UUID.self, forKey: .id),
            name: try c.decode(String.self, forKey: .name),
            frame: try c.decode(MMRect.self, forKey: .frame),
            rotation: try c.decodeIfPresent(Rotation.self, forKey: .rotation) ?? .r0,
            content: try c.decode(ElementContent.self, forKey: .content),
            isHidden: try c.decodeIfPresent(Bool.self, forKey: .isHidden) ?? false,
            isLocked: try c.decodeIfPresent(Bool.self, forKey: .isLocked) ?? false,
            groupID: try c.decodeIfPresent(UUID.self, forKey: .groupID)
        )
    }
}

public enum LabelTextAlignment: String, Codable, CaseIterable {
    case left, center, right
}

public struct TextContent: Codable, Equatable {
    /// `{{degisken}}`, `{{seri:0000}}`, `{{tarih}}` içerebilir.
    public var text: String
    public var fontName: String
    public var sizePt: Double
    public var bold: Bool
    public var alignment: LabelTextAlignment
    /// Kutunun genişliğinde satır kır.
    public var wraps: Bool
    /// Sığmazsa puntoyu `minSizePt` kadar küçült.
    public var shrinkToFit: Bool
    public var minSizePt: Double

    public init(text: String, fontName: String = "Helvetica", sizePt: Double = 12, bold: Bool = false, alignment: LabelTextAlignment = .left, wraps: Bool = false, shrinkToFit: Bool = false, minSizePt: Double = 6) {
        self.text = text
        self.fontName = fontName
        self.sizePt = sizePt
        self.bold = bold
        self.alignment = alignment
        self.wraps = wraps
        self.shrinkToFit = shrinkToFit
        self.minSizePt = minSizePt
    }

    private enum CodingKeys: String, CodingKey {
        case text, fontName, sizePt, bold, alignment, wraps, shrinkToFit, minSizePt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            text: try c.decodeIfPresent(String.self, forKey: .text) ?? "",
            fontName: try c.decodeIfPresent(String.self, forKey: .fontName) ?? "Helvetica",
            sizePt: try c.decodeIfPresent(Double.self, forKey: .sizePt) ?? 12,
            bold: try c.decodeIfPresent(Bool.self, forKey: .bold) ?? false,
            alignment: try c.decodeIfPresent(LabelTextAlignment.self, forKey: .alignment) ?? .left,
            wraps: try c.decodeIfPresent(Bool.self, forKey: .wraps) ?? false,
            shrinkToFit: try c.decodeIfPresent(Bool.self, forKey: .shrinkToFit) ?? false,
            minSizePt: try c.decodeIfPresent(Double.self, forKey: .minSizePt) ?? 6
        )
    }
}

public enum BarcodeSymbology: String, Codable, CaseIterable {
    case code128
    case ean13
}

public struct BarcodeContent: Codable, Equatable {
    public var value: String
    public var symbology: BarcodeSymbology
    /// Dar çubuk (modül) genişliği, dot. 0 = kutuya sığacak en büyük tam sayı.
    public var moduleDots: Int
    public var showText: Bool
    public var textSizePt: Double

    public init(value: String, symbology: BarcodeSymbology = .code128, moduleDots: Int = 0, showText: Bool = true, textSizePt: Double = 9) {
        self.value = value
        self.symbology = symbology
        self.moduleDots = moduleDots
        self.showText = showText
        self.textSizePt = textSizePt
    }
}

public enum QRCorrection: String, Codable, CaseIterable {
    case L, M, Q, H
}

public struct QRContent: Codable, Equatable {
    public var value: String
    /// Modül boyutu, dot. 0 = kutuya sığdır.
    public var moduleDots: Int
    public var correction: QRCorrection

    public init(value: String, moduleDots: Int = 0, correction: QRCorrection = .M) {
        self.value = value
        self.moduleDots = moduleDots
        self.correction = correction
    }
}

/// Görselin 1-bit'e inişi. Eşik logo için, dithering fotoğraf için.
public enum ImageTone: String, Codable, CaseIterable {
    case threshold
    case dither

    public var title: String {
        switch self {
        case .threshold: return "Eşik"
        case .dither: return "Dithering"
        }
    }
}

public struct ImageContent: Codable, Equatable {
    /// PNG, JPEG, PDF veya SVG baytları (JSON'da base64).
    public var data: Data
    public var tone: ImageTone
    /// 0…255. Küçük değer daha az siyah.
    public var threshold: Int
    /// PDF sayfası, 0 tabanlı. Tek sayfalık dosyada 0.
    public var pageIndex: Int
    /// Çok sayfalı PDF: her sayfa ayrı bir etiket.
    public var printAllPages: Bool
    /// Beyaz kenarı at, kalanı etikete sığdır. A4 üzerindeki kargo etiketi için.
    public var cropToContent: Bool
    /// Sayfayı kutuya sığdırmadan önce 90° sağa çevir. Etiket ölçüsü değişmez.
    /// Eski dosyalar için durur; asıl açı `pdfRotation`.
    public var quarterTurn: Bool
    /// PDF / kargo görseli ek dönüşü, saat yönü: 0, 90, 180, 270.
    public var pdfRotation: Int
    /// Sığdırırken bırakılan kenar boşluğu (mm). Kargo varsayılanı 2.
    public var fitMarginMM: Double

    public init(
        data: Data,
        tone: ImageTone = .threshold,
        threshold: Int = 128,
        pageIndex: Int = 0,
        printAllPages: Bool = false,
        cropToContent: Bool = false,
        quarterTurn: Bool = false,
        pdfRotation: Int = 0,
        fitMarginMM: Double = 0
    ) {
        self.data = data
        self.tone = tone
        self.threshold = threshold
        self.pageIndex = pageIndex
        self.printAllPages = printAllPages
        self.cropToContent = cropToContent
        self.quarterTurn = quarterTurn
        self.pdfRotation = PDFPlacement.normalizedRotation(pdfRotation)
        self.fitMarginMM = max(0, fitMarginMM)
    }

    /// Yeni dosya. PDF için varsayılan ton eşiktir; dithering kullanıcı seçerse kalır.
    public static func imported(_ data: Data) -> ImageContent {
        ImageContent(data: data, tone: .threshold, threshold: 128)
    }

    /// Çizimde kullanılan açı. `pdfRotation` yoksa eski `quarterTurn` 90° sağadır.
    public var effectivePDFRotation: Int {
        let turns = PDFPlacement.normalizedRotation(pdfRotation)
        if turns != 0 { return turns }
        return quarterTurn ? 90 : 0
    }

    public mutating func setPDFRotation(_ degrees: Int) {
        pdfRotation = PDFPlacement.normalizedRotation(degrees)
        quarterTurn = pdfRotation == 90
    }

    public mutating func turnPDF(by delta: Int) {
        setPDFRotation(effectivePDFRotation + delta)
    }

    private enum CodingKeys: String, CodingKey {
        case data, tone, threshold, pageIndex, printAllPages, cropToContent, quarterTurn, pdfRotation, fitMarginMM
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let turn = try c.decodeIfPresent(Bool.self, forKey: .quarterTurn) ?? false
        let stored = try c.decodeIfPresent(Int.self, forKey: .pdfRotation)
        self.init(
            data: try c.decodeIfPresent(Data.self, forKey: .data) ?? Data(),
            tone: try c.decodeIfPresent(ImageTone.self, forKey: .tone) ?? .threshold,
            threshold: try c.decodeIfPresent(Int.self, forKey: .threshold) ?? 128,
            pageIndex: try c.decodeIfPresent(Int.self, forKey: .pageIndex) ?? 0,
            printAllPages: try c.decodeIfPresent(Bool.self, forKey: .printAllPages) ?? false,
            cropToContent: try c.decodeIfPresent(Bool.self, forKey: .cropToContent) ?? false,
            quarterTurn: turn,
            pdfRotation: stored ?? (turn ? 90 : 0),
            fitMarginMM: try c.decodeIfPresent(Double.self, forKey: .fitMarginMM) ?? 0
        )
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(data, forKey: .data)
        try c.encode(tone, forKey: .tone)
        try c.encode(threshold, forKey: .threshold)
        try c.encode(pageIndex, forKey: .pageIndex)
        try c.encode(printAllPages, forKey: .printAllPages)
        try c.encode(cropToContent, forKey: .cropToContent)
        try c.encode(effectivePDFRotation == 90, forKey: .quarterTurn)
        try c.encode(effectivePDFRotation, forKey: .pdfRotation)
        try c.encode(fitMarginMM, forKey: .fitMarginMM)
    }
}

public struct LineContent: Codable, Equatable {
    public var thicknessMM: Double
    public init(thicknessMM: Double = 0.5) { self.thicknessMM = thicknessMM }
}

public enum RectStyle: String, Codable, CaseIterable {
    /// Keskin köşe. `filled` dolu ya da kontur.
    case rectangle
    /// `cornerRadiusMM` ile yuvarlatılmış kutu.
    case rounded
    /// Yalnızca kontur. Kalınlık mm.
    case frame

    public var title: String {
        switch self {
        case .rectangle: return "Dikdörtgen"
        case .rounded: return "Yuvarlatılmış"
        case .frame: return "Çerçeve"
        }
    }
}

public struct RectContent: Codable, Equatable {
    public var thicknessMM: Double
    public var filled: Bool
    public var cornerRadiusMM: Double
    public var style: RectStyle

    public init(thicknessMM: Double = 0.5, filled: Bool = false, cornerRadiusMM: Double = 0, style: RectStyle = .rectangle) {
        self.thicknessMM = thicknessMM
        self.filled = filled
        self.cornerRadiusMM = cornerRadiusMM
        self.style = style
    }

    private enum CodingKeys: String, CodingKey { case thicknessMM, filled, cornerRadiusMM, style }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            thicknessMM: try c.decodeIfPresent(Double.self, forKey: .thicknessMM) ?? 0.5,
            filled: try c.decodeIfPresent(Bool.self, forKey: .filled) ?? false,
            cornerRadiusMM: try c.decodeIfPresent(Double.self, forKey: .cornerRadiusMM) ?? 0,
            style: try c.decodeIfPresent(RectStyle.self, forKey: .style) ?? .rectangle
        )
    }
}

public enum ElementContent: Equatable {
    case text(TextContent)
    case barcode(BarcodeContent)
    case qr(QRContent)
    case image(ImageContent)
    case line(LineContent)
    case rect(RectContent)

    public enum Kind: String, Codable, CaseIterable {
        case text, barcode, qr, image, line, rect
    }

    public var kind: Kind {
        switch self {
        case .text: return .text
        case .barcode: return .barcode
        case .qr: return .qr
        case .image: return .image
        case .line: return .line
        case .rect: return .rect
        }
    }
}

// Okunaklı JSON: {"type":"text","data":{...}}
extension ElementContent: Codable {
    private enum CodingKeys: String, CodingKey { case type, data }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        switch try c.decode(Kind.self, forKey: .type) {
        case .text: self = .text(try c.decode(TextContent.self, forKey: .data))
        case .barcode: self = .barcode(try c.decode(BarcodeContent.self, forKey: .data))
        case .qr: self = .qr(try c.decode(QRContent.self, forKey: .data))
        case .image: self = .image(try c.decode(ImageContent.self, forKey: .data))
        case .line: self = .line(try c.decode(LineContent.self, forKey: .data))
        case .rect: self = .rect(try c.decode(RectContent.self, forKey: .data))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(kind, forKey: .type)
        switch self {
        case .text(let v): try c.encode(v, forKey: .data)
        case .barcode(let v): try c.encode(v, forKey: .data)
        case .qr(let v): try c.encode(v, forKey: .data)
        case .image(let v): try c.encode(v, forKey: .data)
        case .line(let v): try c.encode(v, forKey: .data)
        case .rect(let v): try c.encode(v, forKey: .data)
        }
    }
}

// MARK: - Dosya

public enum LabelFile {
    public static let fileExtension = "kailabel"

    public static func encode(_ doc: LabelDocument) throws -> Data {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try enc.encode(doc)
    }

    public static func decode(_ data: Data) throws -> LabelDocument {
        try JSONDecoder().decode(LabelDocument.self, from: data)
    }
}
