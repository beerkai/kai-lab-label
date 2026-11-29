import SwiftUI
import AppKit
import CoreText

/// Tek yerde renk / font / aralık / yarıçap belirteçleri.
/// Kural: view'larda hex veya sabit font adı yazma; her şey buradan gelir.
enum Theme {
    /// Görünüm değişince yeniden çözülür. Araç çubuğu gövdesi yenilenmese de metin koyu zeminde kaybolmaz.
    private static func token(light: UInt32, dark: UInt32, lightOpacity: Double = 1, darkOpacity: Double = 1) -> Color {
        let dynamic = NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return nsColor(isDark ? dark : light, opacity: isDark ? darkOpacity : lightOpacity)
        }
        return Color(nsColor: dynamic)
    }

    private static func nsColor(_ hex: UInt32, opacity: Double) -> NSColor {
        NSColor(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: CGFloat(opacity)
        )
    }

    // MARK: Renkler — açık değerler ve koyu karşılıkları
    static var background: Color { token(light: 0xF6F6F3, dark: 0x14161C) }
    static var surface: Color { token(light: 0xFFFFFF, dark: 0x22242C) }
    static var fieldFill: Color { token(light: 0xF1F1EC, dark: 0x2C2F3A) }
    static var pillTrack: Color { token(light: 0xEAEAE4, dark: 0x2A2D36) }
    static var border: Color { token(light: 0xD9D9D3, dark: 0x3E4250) }
    static var divider: Color { token(light: 0xE2E2DC, dark: 0x343844) }
    static var dividerSoft: Color { token(light: 0xEDEDE8, dark: 0x2C303A) }
    static var textPrimary: Color { token(light: 0x14161C, dark: 0xF4F4F1) }
    static var textSecondary: Color { token(light: 0x555A66, dark: 0xC5C8D0) } // her iki zeminde ≥ 4.5:1
    /// Metin, çerçeve, bağlantı. Koyu zeminde açılır ki okunsun.
    static var accent: Color { token(light: 0x1F4FD1, dark: 0xA9C0FF) }
    /// Düğme dolgusu. Üstüne `onAccent` (beyaz) biner; her iki modda nazar mavisi.
    static var accentFill: Color { token(light: 0x1F4FD1, dark: 0x1F4FD1) }
    static var onAccent: Color { token(light: 0xFFFFFF, dark: 0xFFFFFF) }
    static var success: Color { token(light: 0x1F9D55, dark: 0x3DDB86) }
    /// Başarı düğmesi dolgusu: beyaz yazı okunur kalsın diye koyu yeşil.
    static var successFill: Color { token(light: 0x1F9D55, dark: 0x17864A) }
    static var warning: Color { token(light: 0xD9822B, dark: 0xF0A45A) }
    static var danger: Color { token(light: 0xD93025, dark: 0xFF6B63) }

    // Tasarla modu. Etiket kâğıdı (`labelPaper`) fiziksel etikettir: her iki modda beyaz.
    static var canvasBackground: Color { token(light: 0xEFEFEA, dark: 0x101114) }
    static var canvasDot: Color { token(light: 0xD9D9D3, dark: 0x3A3D46) }
    static var labelPaper: Color { token(light: 0xFFFFFF, dark: 0xFFFFFF) }
    static var selectedRowFill: Color { token(light: 0xE8EDFB, dark: 0x2A3358) }
    static var selectedRowText: Color { token(light: 0x163A9C, dark: 0xD6E2FF) }
    static var infoCardFill: Color { token(light: 0xF3F6FE, dark: 0x1C2744) }
    static var infoCardBorder: Color { token(light: 0xD5DEF7, dark: 0x3D4F80) }

    // Nazar logosu — marka, moda göre değişmez
    static let nazarOuter = Color(hex: 0x1F4FD1)
    static let nazarWhite = Color(hex: 0xFFFFFF)
    static let nazarLight = Color(hex: 0x7CC4F5)
    static let nazarPupil = Color(hex: 0x0B1020)

    static var scrim: Color { token(light: 0x14161C, dark: 0x000000, lightOpacity: 0.28, darkOpacity: 0.45) }
    static var controlShadow: Color { token(light: 0x14161C, dark: 0x000000, lightOpacity: 0.12, darkOpacity: 0.45) }
    static var previewShadow: Color { token(light: 0x14161C, dark: 0x000000, lightOpacity: 0.12, darkOpacity: 0.5) }
    static let previewShadowRadius: CGFloat = 20   // CSS blur 40 ≈ SwiftUI radius 20
    static let previewShadowY: CGFloat = 18

    // MARK: Yarıçaplar
    enum Radius {
        static let input: CGFloat = 10
        static let card: CGFloat = 12
        static let stepper: CGFloat = 12
        static let printButton: CGFloat = 14
        static let preview: CGFloat = 8
        static let pill: CGFloat = 999
    }

    // MARK: Aralık ölçeği: 4 · 6 · 8 · 10 · 12 · 16 · 18 · 20 · 32 · 40
    enum Space {
        static let s4: CGFloat = 4
        static let s6: CGFloat = 6
        static let s8: CGFloat = 8
        static let s10: CGFloat = 10
        static let s12: CGFloat = 12
        static let s16: CGFloat = 16
        static let s18: CGFloat = 18
        static let s20: CGFloat = 20
        static let s32: CGFloat = 32
        static let s40: CGFloat = 40
    }

    // MARK: Ölçüler
    enum Metrics {
        static let topBarHeight: CGFloat = 52
        static let leftColumnWidth: CGFloat = 250     // 240–260
        static let rightColumnWidth: CGFloat = 320    // 300–340
        static let minWindowWidth: CGFloat = 1000
        static let minWindowHeight: CGFloat = 620
        static let touchTarget: CGFloat = 44
        /// Şablonlar, Katmanlar, Bu baskı ve Öğe aynı satır yüksekliğinde.
        static let columnHeaderHeight: CGFloat = 44
        static let printButtonMinHeight: CGFloat = 56
        static let previewMaxWidth: CGFloat = 520
        /// Sheet, pencere kenarından ve araç çubuğundan en az bu kadar içeride.
        static let sheetMargin: CGFloat = 24
    }

    // MARK: Tipografi
    private enum GroteskFace: String {
        case regular = "SpaceGrotesk-Regular"
        case medium = "SpaceGrotesk-Medium"
        case bold = "SpaceGrotesk-Bold"
    }

    /// Space Grotesk paketli ise onu, değilse (ör. `swift run`) sistem fontunu kullanır.
    private static func grotesk(_ size: CGFloat, face: GroteskFace, fallback: Font.Weight) -> Font {
        if NSFont(name: face.rawValue, size: size) != nil {
            return .custom(face.rawValue, size: size)
        }
        return .system(size: size, weight: fallback)
    }

    enum Typo {
        /// Uygulama adı (eski başlık boyu). Üst çubuk `wordmark` kullanır.
        static let appName = Theme.grotesk(16, face: .bold, fallback: .bold)
        /// Hakkında penceresindeki büyük marka yazısı.
        static let display = Theme.grotesk(34, face: .bold, fallback: .bold)
        /// Tanıtım illüstrasyonundaki sembol. SF Symbol, sistem fontu.
        static let mark = Font.system(size: 36, weight: .semibold)
        /// Birleşik başlık çubuğu: küçük, semibold.
        static let wordmark = Font.system(size: 13, weight: .semibold)
        /// Panel başlığı: Space Grotesk 18 (semibold → paketli en yakın ağırlık: Bold)
        static let panelTitle = Theme.grotesk(18, face: .bold, fallback: .semibold)
        /// Bölüm başlığı: Space Grotesk 15 semibold
        static let sectionTitle = Theme.grotesk(15, face: .bold, fallback: .semibold)
        /// Adet sayısı: Space Grotesk 30 bold, tabular
        static let count = Theme.grotesk(30, face: .bold, fallback: .bold).monospacedDigit()
        /// Gövde: SF Pro 14
        static let body = Font.system(size: 14)
        static let bodySemibold = Font.system(size: 14, weight: .semibold)
        /// Input değeri: SF Pro 15
        static let input = Font.system(size: 15)
        /// Küçük etiket: SF Pro 12–13
        static let caption = Font.system(size: 12)
        static let label = Font.system(size: 13)
        /// Bölüm etiketi ("SON BASKILAR"): SF Pro 12 semibold, BÜYÜK HARF, +0.06em (≈0.72pt)
        static let overline = Font.system(size: 12, weight: .semibold)
        static let overlineTracking: CGFloat = 0.72
        /// Kod / seri / barkod değeri: SF Mono 12–15
        static let mono = Font.system(size: 13, design: .monospaced)
        static let monoSmall = Font.system(size: 12, design: .monospaced)
        static let monoLarge = Font.system(size: 15, design: .monospaced)
        static let monoTiny = Font.system(size: 10, design: .monospaced)
        /// Yazdır butonu: 17 semibold
        static let printButton = Font.system(size: 17, weight: .semibold)
    }

    // MARK: Font kaydı

    /// `Resources/Fonts/SpaceGrotesk-*.ttf` dosyalarını bu süreç için kaydeder (açılışta bir kez çağır).
    /// .app içinde: Contents/Resources/Fonts. Geliştirmede (swift run): çalışma dizinindeki Resources/Fonts.
    @discardableResult
    static func registerFonts() -> Int {
        var dirs: [URL] = []
        if let res = Bundle.main.resourceURL { dirs.append(res.appendingPathComponent("Fonts", isDirectory: true)) }
        dirs.append(URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Resources/Fonts", isDirectory: true))

        for dir in dirs {
            guard let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { continue }
            let fonts = files.filter { $0.pathExtension.lowercased() == "ttf" }
            guard !fonts.isEmpty else { continue }
            var registered = 0
            for url in fonts {
                var error: Unmanaged<CFError>?
                if CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error) { registered += 1 }
            }
            return registered
        }
        return 0
    }
}

private extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

// MARK: - Nazar logosu

/// Nazar işareti: iç içe 4 daire (accent r11, beyaz r7.5, açık mavi r4.5, koyu r2) — 22 pt tasarım ölçüsü.
struct NazarLogo: View {
    var size: CGFloat = 22

    var body: some View {
        let k = size / 22
        ZStack {
            Circle().fill(Theme.nazarOuter).frame(width: 22 * k, height: 22 * k)
            Circle().fill(Theme.nazarWhite).frame(width: 15 * k, height: 15 * k)
            Circle().fill(Theme.nazarLight).frame(width: 9 * k, height: 9 * k)
            Circle().fill(Theme.nazarPupil).frame(width: 4 * k, height: 4 * k)
        }
        .frame(width: size, height: size)
        .accessibilityLabel("KaiLabel")
    }
}

/// Paketteki gerçek uygulama ikonu (`AppIcon-1024`, maskeli 1024 görseli).
enum AppIconArtwork {
    static let image: NSImage? = load()

    private static func load() -> NSImage? {
        var urls: [URL] = []
        if let res = Bundle.main.resourceURL {
            urls.append(res.appendingPathComponent("AppIcon-1024.png"))
            urls.append(res.appendingPathComponent("AppIcon-1024-masked.png"))
        }
        let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        urls.append(cwd.appendingPathComponent("Resources/Icon/AppIcon-1024-masked.png"))
        urls.append(cwd.appendingPathComponent("Resources/Icon/AppIcon-1024.png"))
        for url in urls {
            if let image = NSImage(contentsOf: url), image.size.width > 0 { return image }
        }
        return nil
    }
}

/// Gerçek ikon. `filled` küçük araç çubuğu: saydam kenar kesilir, yuvarlatılmış kare.
struct AppIconMark: View {
    var size: CGFloat
    var filled: Bool = false

    var body: some View {
        let radius = size * 0.223
        Group {
            if let image = AppIconArtwork.image {
                let mark = Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .antialiased(true)
                    .frame(width: filled ? size * 1.28 : size, height: filled ? size * 1.28 : size)
                    .frame(width: size, height: size)
                if filled {
                    mark.clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                } else {
                    mark
                }
            } else {
                NazarLogo(size: size)
            }
        }
        .overlay {
            if filled {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(Theme.border, lineWidth: 0.5)
            }
        }
        .accessibilityLabel("KaiLabel")
    }
}
