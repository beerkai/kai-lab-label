import SwiftUI
import LabelCore

enum SnapshotPage: String {
    case catalog, history
    case calLength, calGap, calOffset, calDensity, calAdvanced
    case shortcuts, about, whatsNew, onboarding, dmg, console, consoleStop, settings
}

struct SnapshotStage: View {
    @EnvironmentObject private var model: EditorModel
    let page: SnapshotPage

    var body: some View {
        ZStack {
            Theme.scrim
            sheet
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .environment(\.kaiSnapshotEmbed, true)
    }

    @ViewBuilder
    private var sheet: some View {
        switch page {
        case .catalog:
            CatalogView()
        case .history:
            HistoryBoard(records: model.snapshotHistory)
        case .calLength, .calGap, .calOffset, .calDensity, .calAdvanced:
            CalibrationWizard()
        case .shortcuts:
            ShortcutsView()
        case .about:
            AboutView()
        case .whatsNew:
            WhatsNewView()
        case .onboarding:
            OnboardingView()
        case .dmg:
            DMGPreview()
        case .console:
            StudioSheet(maxWidth: 720, fill: false) {
                RawConsoleView(preset: 0)
            }
        case .consoleStop:
            StudioSheet(maxWidth: 720, fill: false) {
                RawConsoleView(preset: RawConsoleView.presetIndex(titled: "Durma noktası: varsayılan"))
            }
        case .settings:
            SettingsView()
                .frame(maxHeight: 720)
        }
    }
}

private struct SnapshotEmbedKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var kaiSnapshotEmbed: Bool {
        get { self[SnapshotEmbedKey.self] }
        set { self[SnapshotEmbedKey.self] = newValue }
    }
}

/// Pencereye sığan sheet. Üst ve alt kenarda en az `sheetMargin` boşluk kalır; taşan içerik kayar.
/// Gerçek `.sheet` içinde GeometryReader kullanılmaz: ilk ölçüm yüksekliği ~110 pt'ye kilitler.
struct StudioSheet<Content: View>: View {
    var maxWidth: CGFloat
    /// Kart, pay düşülmüş alanın tamamını kullanır. Aksi halde içerik kadar yükselir.
    var fill: Bool = false
    @ViewBuilder var content: () -> Content
    @Environment(\.kaiSnapshotEmbed) private var embedded

    var body: some View {
        if embedded {
            clamped
        } else {
            content()
                .frame(width: maxWidth, height: fill ? 640 : nil, alignment: .top)
                .fixedSize(horizontal: true, vertical: !fill)
                .background(Theme.background)
        }
    }

    private var clamped: some View {
        GeometryReader { geo in
            let margin = Theme.Metrics.sheetMargin
            let capW = min(maxWidth, max(280, geo.size.width - margin * 2))
            let capH = max(240, geo.size.height - margin * 2)
            content()
                .frame(maxWidth: .infinity, maxHeight: fill ? .infinity : nil, alignment: .top)
                .frame(width: capW, height: fill ? capH : nil)
                .background(Theme.background)
                .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                        .stroke(Theme.border, lineWidth: 1)
                )
                .shadow(color: Theme.previewShadow, radius: Theme.previewShadowRadius, y: 10)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

struct HistoryRow: View {
    let record: PrintRecord
    let time: String

    var body: some View {
        HStack(alignment: .center, spacing: Theme.Space.s12) {
            VStack(alignment: .leading, spacing: Theme.Space.s4) {
                Text(record.historyTitle)
                    .font(Theme.Typo.bodySemibold)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                Text(record.historyDetail)
                    .font(Theme.Typo.body)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: Theme.Space.s8)
            Text(time)
                .font(Theme.Typo.caption)
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
            Image(systemName: "arrow.clockwise")
                .font(Theme.Typo.label)
                .foregroundStyle(Theme.accent)
                .frame(width: 28, height: 28)
                .background(Circle().fill(Theme.selectedRowFill))
                .accessibilityHidden(true)
        }
        .padding(.horizontal, Theme.Space.s12)
        .padding(.vertical, Theme.Space.s12)
        .frame(minHeight: 64)
        .contentShape(Rectangle())
    }
}

struct HistoryBoard: View {
    @EnvironmentObject private var model: EditorModel
    let records: [PrintRecord]
    @State private var confirmClear = false

    var body: some View {
        StudioSheet(maxWidth: 760, fill: false) {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Son baskılar")
                    .font(Theme.Typo.panelTitle)
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Button("Geçmişi sıfırla") { confirmClear = true }
                    .buttonStyle(.plain)
                    .font(Theme.Typo.caption)
                    .foregroundStyle(records.isEmpty ? Theme.textSecondary : Theme.danger)
                    .disabled(records.isEmpty)
            }
            Text("Şablon, ürün, adet ve seri. Satır aynı baskıyı yeniden alır.")
                .font(Theme.Typo.body)
                .foregroundStyle(Theme.textSecondary)
                .padding(.top, Theme.Space.s4)
                .padding(.bottom, Theme.Space.s16)
            VStack(spacing: Theme.Space.s8) {
                ForEach(records) { record in
                    HistoryRow(record: record, time: RelativeTime.describe(record.date))
                        .background(RoundedRectangle(cornerRadius: Theme.Radius.input).fill(Theme.fieldFill))
                }
            }
        }
        .padding(Theme.Space.s20)
        .frame(width: 760, alignment: .topLeading)
        .confirmationDialog("Geçmiş silinsin mi?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Sil", role: .destructive) { model.clearPrintHistory() }
            Button("Vazgeç", role: .cancel) {}
        } message: {
            Text("Tüm baskı geçmişi kalıcı olarak silinecek. Bu işlem geri alınamaz.")
        }
        }
    }
}

struct ShortcutsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var model: EditorModel

    var body: some View {
        StudioSheet(maxWidth: 640, fill: true) {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Klavye kısayolları")
                    .font(Theme.Typo.panelTitle)
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Button("Kapat") { close() }
                    .buttonStyle(SecondaryButtonStyle())
            }
            .padding(.horizontal, Theme.Space.s20)
            .padding(.vertical, Theme.Space.s16)
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.s16) {
                    ForEach(ShortcutCatalog.groups, id: \.self) { group in
                        VStack(alignment: .leading, spacing: Theme.Space.s8) {
                            Text(group.uppercased())
                                .font(Theme.Typo.overline)
                                .tracking(Theme.Typo.overlineTracking)
                                .foregroundStyle(Theme.textSecondary)
                            ForEach(ShortcutCatalog.all.filter { $0.group == group }) { item in
                                HStack {
                                    Text(item.action)
                                        .font(Theme.Typo.body)
                                        .foregroundStyle(Theme.textPrimary)
                                    Spacer()
                                    Text(item.keys)
                                        .font(Theme.Typo.mono)
                                        .foregroundStyle(Theme.selectedRowText)
                                        .lineLimit(1)
                                        .fixedSize(horizontal: true, vertical: true)
                                        .padding(.horizontal, Theme.Space.s10)
                                        .padding(.vertical, Theme.Space.s4)
                                        .background(Capsule().fill(Theme.selectedRowFill))
                                }
                            }
                        }
                        .padding(Theme.Space.s16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: Theme.Radius.card).fill(Theme.surface))
                        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card).stroke(Theme.border, lineWidth: 1))
                    }
                }
                .padding(.horizontal, Theme.Space.s20)
                .padding(.bottom, Theme.Space.s20)
            }
        }
        }
    }

    private func close() {
        model.showShortcuts = false
        if model.snapshotPage == .shortcuts { model.snapshotPage = nil }
        dismiss()
    }
}

struct AboutView: View {
    @EnvironmentObject private var model: EditorModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var spin = false

    var body: some View {
        StudioSheet(maxWidth: 520, fill: false) {
        ZStack {
            Theme.background
            RadialGradient(
                colors: [Theme.infoCardFill, Theme.background],
                center: .init(x: 0.5, y: 0.28),
                startRadius: 20,
                endRadius: 280
            )
            VStack(spacing: Theme.Space.s12) {
                halo
                Text("KaiLabel")
                    .font(Theme.Typo.display)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                Text(AppRelease.marketingVersion)
                    .font(Theme.Typo.bodySemibold)
                    .foregroundStyle(Theme.selectedRowText)
                    .padding(.horizontal, Theme.Space.s12)
                    .padding(.vertical, Theme.Space.s4)
                    .background(Capsule().fill(Theme.selectedRowFill))
                Text("Ekranda gördüğün, yazıcıya giden 1-bit görüntüdür.")
                    .font(Theme.Typo.body)
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 360)
                HStack(spacing: Theme.Space.s20) {
                    aboutPoint("square.grid.2x2", "Katalog")
                    aboutPoint("photo", "Logo")
                    aboutPoint("clock.arrow.circlepath", "Tekrar")
                }
                .padding(.top, Theme.Space.s4)
                Text("KaiLabel · kai dept.")
                    .font(Theme.Typo.caption)
                    .foregroundStyle(Theme.textSecondary)
                HStack(spacing: Theme.Space.s8) {
                    Button("Yenilikler") { model.presentWhatsNew() }
                        .buttonStyle(AccentButtonStyle())
                    Button("Sürümler") { model.openReleases() }
                        .buttonStyle(SecondaryButtonStyle())
                    Button("Kapat") { close() }
                        .buttonStyle(SecondaryButtonStyle())
                }
            }
            .padding(Theme.Space.s32)
        }
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 16).repeatForever(autoreverses: false)) {
                spin = true
            }
        }
    }

    private var halo: some View {
        ZStack {
            Circle()
                .fill(Theme.infoCardFill)
                .frame(width: 196, height: 196)
            Circle()
                .stroke(
                    AngularGradient(
                        colors: [Theme.accent, Theme.nazarLight, Theme.infoCardBorder, Theme.accent],
                        center: .center
                    ),
                    lineWidth: 8
                )
                .frame(width: 176, height: 176)
                .rotationEffect(.degrees(reduceMotion ? 24 : (spin ? 384 : 24)))
            AppIconMark(size: 128)
        }
        .frame(width: 200, height: 200)
    }

    private func aboutPoint(_ symbol: String, _ title: String) -> some View {
        VStack(spacing: Theme.Space.s6) {
            Image(systemName: symbol)
                .font(Theme.Typo.bodySemibold)
                .foregroundStyle(Theme.accent)
                .frame(width: 36, height: 36)
                .background(Circle().fill(Theme.surface))
                .overlay(Circle().stroke(Theme.infoCardBorder, lineWidth: 1))
            Text(title)
                .font(Theme.Typo.caption)
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    private func close() {
        model.showAbout = false
        if model.snapshotPage == .about { model.snapshotPage = nil }
        dismiss()
    }
}

struct WhatsNewView: View {
    @EnvironmentObject private var model: EditorModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        StudioSheet(maxWidth: 720, fill: true) {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: Theme.Space.s12) {
                AppIconMark(size: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Yenilikler")
                        .font(Theme.Typo.panelTitle)
                        .foregroundStyle(Theme.textPrimary)
                    Text("KaiLabel")
                        .font(Theme.Typo.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                Button("Kapat") { close() }
                    .buttonStyle(SecondaryButtonStyle())
            }
            .padding(.horizontal, Theme.Space.s20)
            .padding(.vertical, Theme.Space.s16)
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.s16) {
                    if let hero = ReleaseStory.cards.first(where: { !$0.highlights.isEmpty }) {
                        heroCard(hero)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(ReleaseStory.cards.filter { $0.highlights.isEmpty }.enumerated()), id: \.element.id) { index, card in
                            timelineRow(card, last: index == ReleaseStory.cards.filter { $0.highlights.isEmpty }.count - 1)
                        }
                    }
                }
                .padding(.horizontal, Theme.Space.s20)
                .padding(.bottom, Theme.Space.s20)
            }
        }
        }
    }

    private func heroCard(_ card: ReleaseCard) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s12) {
            HStack(spacing: Theme.Space.s8) {
                Text(card.version)
                    .font(Theme.Typo.bodySemibold)
                    .foregroundStyle(Theme.onAccent)
                    .padding(.horizontal, Theme.Space.s10)
                    .padding(.vertical, Theme.Space.s4)
                    .background(Capsule().fill(Theme.accentFill))
                Text(card.title)
                    .font(Theme.Typo.sectionTitle)
                    .foregroundStyle(Theme.textPrimary)
            }
            let columns = [GridItem(.flexible(), spacing: Theme.Space.s12), GridItem(.flexible(), spacing: Theme.Space.s12)]
            LazyVGrid(columns: columns, alignment: .leading, spacing: Theme.Space.s12) {
                ForEach(card.highlights) { item in
                    HStack(alignment: .top, spacing: Theme.Space.s8) {
                        Image(systemName: item.symbol)
                            .font(Theme.Typo.bodySemibold)
                            .foregroundStyle(Theme.accent)
                            .frame(width: 28, height: 28)
                            .background(RoundedRectangle(cornerRadius: Theme.Radius.input).fill(Theme.surface))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title)
                                .font(Theme.Typo.bodySemibold)
                                .foregroundStyle(Theme.textPrimary)
                                .lineLimit(1)
                            Text(item.line)
                                .font(Theme.Typo.caption)
                                .foregroundStyle(Theme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if !card.points.isEmpty {
                VStack(alignment: .leading, spacing: Theme.Space.s6) {
                    ForEach(card.points, id: \.self) { point in
                        Text(point)
                            .font(Theme.Typo.body)
                            .foregroundStyle(Theme.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .padding(Theme.Space.s16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.card).fill(Theme.infoCardFill))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card).stroke(Theme.infoCardBorder, lineWidth: 1))
    }

    private func timelineRow(_ card: ReleaseCard, last: Bool) -> some View {
        HStack(alignment: .top, spacing: Theme.Space.s12) {
            Circle()
                .fill(Theme.accentFill)
                .frame(width: 10, height: 10)
                .padding(.top, Theme.Space.s8)
            VStack(alignment: .leading, spacing: Theme.Space.s6) {
                HStack(spacing: Theme.Space.s8) {
                    Text(card.version)
                        .font(Theme.Typo.bodySemibold)
                        .foregroundStyle(Theme.accent)
                    Text(card.title)
                        .font(Theme.Typo.bodySemibold)
                        .foregroundStyle(Theme.textPrimary)
                }
                ForEach(card.points, id: \.self) { point in
                    Text(point)
                        .font(Theme.Typo.body)
                        .foregroundStyle(Theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(Theme.Space.s12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.card).fill(Theme.surface))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card).stroke(Theme.border, lineWidth: 1))
            .padding(.bottom, last ? 0 : Theme.Space.s12)
        }
    }

    private func close() {
        model.showWhatsNew = false
        if model.snapshotPage == .whatsNew { model.snapshotPage = nil }
        dismiss()
    }
}

struct OnboardingArt: View {
    let step: OnboardingStep

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                .fill(Theme.infoCardFill)
            RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                .stroke(Theme.infoCardBorder, lineWidth: 1)
            HStack(spacing: Theme.Space.s16) {
                AppIconMark(size: 96)
                VStack(alignment: .leading, spacing: Theme.Space.s8) {
                    Image(systemName: step.symbol)
                        .font(Theme.Typo.sectionTitle)
                        .foregroundStyle(Theme.accent)
                    Text(caption)
                        .font(Theme.Typo.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(Theme.Space.s20)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 168)
    }

    private var caption: String {
        switch step.index {
        case 0: return "Şablon, ürün, adet. Tek tuş."
        case 1: return "1-bit önizleme, yazıcıya giden görüntü."
        case 2: return "Boy, boşluk, konum, koyuluk."
        default: return "Klasör, favori, .kailabel."
        }
    }
}

struct OnboardingView: View {
    @EnvironmentObject private var model: EditorModel
    @Environment(\.dismiss) private var dismiss
    @State private var hideForever = false

    private var step: OnboardingStep {
        let steps = OnboardingStory.steps
        let index = min(max(model.onboardingPage, 0), steps.count - 1)
        return steps[index]
    }

    var body: some View {
        StudioSheet(maxWidth: 480, fill: false) {
        VStack(alignment: .leading, spacing: Theme.Space.s12) {
            HStack {
                AppIconMark(size: 22, filled: true)
                Text("KaiLabel")
                    .font(Theme.Typo.bodySemibold)
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Text("\(model.onboardingPage + 1) / \(OnboardingStory.steps.count)")
                    .font(Theme.Typo.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            OnboardingArt(step: step)
            Text(step.title)
                .font(Theme.Typo.panelTitle)
                .foregroundStyle(Theme.textPrimary)
            Text(step.body)
                .font(Theme.Typo.body)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: Theme.Space.s6) {
                ForEach(OnboardingStory.steps) { item in
                    Capsule()
                        .fill(item.index == model.onboardingPage ? Theme.accentFill : Theme.pillTrack)
                        .frame(width: item.index == model.onboardingPage ? 22 : 8, height: 8)
                }
            }
            Toggle("Bir daha gösterme", isOn: $hideForever)
                .toggleStyle(.checkbox)
                .font(Theme.Typo.label)
                .foregroundStyle(Theme.textPrimary)
            HStack {
                Button("Atla") { finish(forceHide: false) }
                    .buttonStyle(SecondaryButtonStyle())
                Spacer()
                if model.onboardingPage > 0 {
                    Button("Geri") { model.onboardingPage -= 1 }
                        .buttonStyle(SecondaryButtonStyle())
                }
                Button(model.onboardingPage == OnboardingStory.steps.count - 1 ? "Başla" : "İleri") {
                    if model.onboardingPage == OnboardingStory.steps.count - 1 {
                        finish(forceHide: true)
                    } else {
                        model.onboardingPage += 1
                    }
                }
                .buttonStyle(AccentButtonStyle())
            }
        }
        .padding(Theme.Space.s20)
        .frame(width: 480, alignment: .topLeading)
        .frame(minWidth: 480, idealWidth: 480, minHeight: 460, idealHeight: 460, alignment: .topLeading)
        .fixedSize(horizontal: true, vertical: true)
        }
    }

    private func finish(forceHide: Bool) {
        if hideForever || forceHide {
            UserDefaults.standard.set(true, forKey: EditorModel.onboardingKey)
        }
        model.showOnboarding = false
        if model.snapshotPage == .onboarding { model.snapshotPage = nil }
        dismiss()
    }
}

struct DMGPreview: View {
    var body: some View {
        StudioSheet(maxWidth: 680, fill: false) {
        VStack(spacing: 0) {
            HStack(spacing: Theme.Space.s6) {
                Circle().fill(Theme.danger).frame(width: 10, height: 10)
                Circle().fill(Theme.warning).frame(width: 10, height: 10)
                Circle().fill(Theme.success).frame(width: 10, height: 10)
                Text("KaiLabel")
                    .font(Theme.Typo.wordmark)
                    .foregroundStyle(Theme.textPrimary)
                    .padding(.leading, Theme.Space.s8)
                Spacer()
            }
            .padding(.horizontal, Theme.Space.s16)
            .frame(height: 40)
            .background(Theme.surface)
            Rectangle().fill(Theme.divider).frame(height: 1)
            ZStack {
                Theme.background
                HStack(spacing: Theme.Space.s40) {
                    icon(title: "KaiLabel", app: true)
                    Image(systemName: "arrow.right")
                        .font(Theme.Typo.panelTitle)
                        .foregroundStyle(Theme.accent)
                    icon(title: "Uygulamalar", app: false)
                }
            }
            Text("Uygulamalar klasörüne sürükle")
                .font(Theme.Typo.body)
                .foregroundStyle(Theme.textSecondary)
                .padding(.bottom, Theme.Space.s20)
                .frame(maxWidth: .infinity)
                .background(Theme.background)
        }
        .frame(width: 680, height: 440)
        }
    }

    private func icon(title: String, app: Bool) -> some View {
        VStack(spacing: Theme.Space.s8) {
            ZStack {
                if app {
                    AppIconMark(size: 88)
                } else {
                    RoundedRectangle(cornerRadius: Theme.Radius.card)
                        .fill(Theme.surface)
                        .frame(width: 88, height: 88)
                        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card).stroke(Theme.border, lineWidth: 1))
                    Image(systemName: "folder.fill")
                        .font(Theme.Typo.panelTitle)
                        .foregroundStyle(Theme.accent)
                }
            }
            Text(title)
                .font(Theme.Typo.body)
                .foregroundStyle(Theme.textPrimary)
        }
    }
}

struct UpdateBanner: View {
    @EnvironmentObject private var model: EditorModel

    var body: some View {
        if let offer = model.updateOffer {
            HStack(spacing: Theme.Space.s12) {
                Text("Yeni sürüm \(offer)")
                    .font(Theme.Typo.bodySemibold)
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Button("Sürümler") { model.openReleases() }
                    .buttonStyle(AccentButtonStyle())
                Button("Kapat") { model.updateOffer = nil }
                    .buttonStyle(SecondaryButtonStyle())
            }
            .padding(.horizontal, Theme.Space.s16)
            .padding(.vertical, Theme.Space.s8)
            .background(Theme.infoCardFill)
            .overlay(Rectangle().frame(height: 1).foregroundStyle(Theme.infoCardBorder), alignment: .bottom)
        }
    }
}
