import SwiftUI

/// Araç çubuğu, trafik ışıklarıyla aynı satır: logo ve tema tuşu.
struct ToolbarLeading: View {
    var body: some View {
        HStack(spacing: Theme.Space.s12) {
            HStack(spacing: Theme.Space.s6) {
                AppIconMark(size: 18, filled: true)
                Text("KaiLabel")
                    .font(Theme.Typo.wordmark)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("KaiLabel")
            AppearanceButton()
        }
        .fixedSize(horizontal: true, vertical: false)
    }
}

/// Açık, koyu ve sistem görünümü arasında geçer.
struct AppearanceButton: View {
    @EnvironmentObject private var model: EditorModel

    var body: some View {
        Button(action: cycle) {
            Image(systemName: model.appearance.symbol)
                .font(Theme.Typo.body)
                .foregroundStyle(Theme.textPrimary)
                .frame(width: 28, height: 28)
                .background(RoundedRectangle(cornerRadius: Theme.Radius.preview).fill(Theme.fieldFill))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Görünüm: \(model.appearance.title)")
        .accessibilityLabel("Görünüm: \(model.appearance.title)")
    }

    private func cycle() {
        let all = AppAppearance.allCases
        let index = all.firstIndex(of: model.appearance) ?? 0
        model.appearance = all[(index + 1) % all.count]
    }
}

/// Trafik ışıklarının altı, tam genişlik: mod, dosya adı, Tasarla eylemleri, yazıcı.
struct ContextBar: View {
    @EnvironmentObject private var model: EditorModel

    var body: some View {
        HStack(alignment: .center, spacing: Theme.Space.s12) {
            ModeSwitch(mode: $model.mode)
                .fixedSize(horizontal: true, vertical: false)
            documentTitle
            Spacer(minLength: Theme.Space.s8)
            if model.mode == .design {
                Button("Test baskısı") { model.printTest() }
                    .buttonStyle(SecondaryButtonStyle())
                    .disabled(model.isPrinting || model.selectedQueue == nil)
                    .help("Tek etiket bas")
                Button("Bitti, Bas'a dön") { model.saveNow(); model.mode = .print }
                    .buttonStyle(AccentButtonStyle())
            }
            PrinterStatusButton()
                .frame(minWidth: 44, maxWidth: 240, alignment: .trailing)
        }
        .padding(.horizontal, Theme.Space.s16)
        .padding(.vertical, Theme.Space.s8)
        .background(Theme.background)
    }

    private var documentTitle: some View {
        HStack(spacing: Theme.Space.s6) {
            Text(model.mode == .cargo ? (model.cargoLoaded ? model.cargoDocument.name : "Kargo") : model.document.name)
                .font(Theme.Typo.sectionTitle)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .truncationMode(.tail)
            Text("· \(fmt(model.mode == .cargo ? model.cargoDocument.widthMM : model.document.widthMM))×\(fmt(model.mode == .cargo ? model.cargoDocument.heightMM : model.document.heightMM)) mm")
                .font(Theme.Typo.caption)
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            if model.mode == .design, model.fileURL != nil {
                Text(model.isDirty ? "Kaydedilmedi" : "Kaydedildi")
                    .font(Theme.Typo.caption)
                    .foregroundStyle(model.isDirty ? Theme.warning : Theme.success)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .layoutPriority(0)
    }
}
