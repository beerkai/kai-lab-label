import SwiftUI
import LabelCore

/// Bas modu (açılış ekranı): şablon galerisi | önizleme | baskı paneli.
struct BasModeView: View {
    @EnvironmentObject private var model: EditorModel
    @EnvironmentObject private var library: TemplateLibrary

    var body: some View {
        HStack(spacing: 0) {
            TemplateGalleryView()
                .frame(width: Theme.Metrics.leftColumnWidth)
                .background(Theme.background)
            Rectangle().fill(Theme.divider).frame(width: 1)

            if library.items.isEmpty {
                EmptyTemplatesView()
            } else {
                PreviewCard()
                Rectangle().fill(Theme.divider).frame(width: 1)
                PrintPanel()
            }
        }
        .background(Theme.background)
    }
}

/// Şablon yok: ilk açılış boş durumu.
struct EmptyTemplatesView: View {
    @EnvironmentObject private var model: EditorModel

    var body: some View {
        VStack(spacing: Theme.Space.s16) {
            NazarLogo(size: 44)
            Text("İlk şablonunu oluştur")
                .font(Theme.Typo.panelTitle)
                .foregroundStyle(Theme.textPrimary)
            Text("Şablon yoksa baskı yapılamaz. Tasarla modunda bir etiket çiz.")
                .font(Theme.Typo.body)
                .foregroundStyle(Theme.textSecondary)
            HStack(spacing: Theme.Space.s10) {
                Button("Yeni şablon") { model.newTemplate() }
                    .buttonStyle(AccentButtonStyle())
                Button("Kargo etiketi (PDF)") { model.newCargoTemplate(.shipping100x150) }
                    .buttonStyle(SecondaryButtonStyle())
                Button("Test deseni bas") { model.printTestPattern() }
                    .buttonStyle(SecondaryButtonStyle())
                    .disabled(model.isPrinting || model.selectedQueue == nil)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Seçili şablonun yazıcıya gidecek 1-bit görüntüsü (WYSIWYG), beyaz kart.
struct PreviewCard: View {
    @EnvironmentObject private var model: EditorModel

    var body: some View {
        VStack(spacing: Theme.Space.s16) {
            Spacer(minLength: 0)
            Group {
                if let img = model.preview?.monoImage {
                    Image(decorative: img, scale: 1)
                        .resizable()
                        .interpolation(.none)
                        .aspectRatio(CGFloat(img.width) / CGFloat(img.height), contentMode: .fit)
                } else {
                    Theme.surface
                }
            }
            .frame(maxWidth: Theme.Metrics.previewMaxWidth)
            .background(Theme.surface)
            .overlay { ShiftGuideOverlay() }
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.preview))
            .shadow(color: Theme.previewShadow, radius: Theme.previewShadowRadius, y: Theme.previewShadowY)
            .padding(.horizontal, Theme.Space.s32)
            .accessibilityLabel("Etiket önizlemesi: \(model.document.name)")

            PreviewNavigator()

            if let warn = model.renderError {
                Label(warn, systemImage: "exclamationmark.triangle.fill")
                    .font(Theme.Typo.caption)
                    .foregroundStyle(Theme.warning)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background)
        .focusable()
        .focusEffectDisabled()
        .onKeyPress(.leftArrow) { model.stepPreview(-1); return .handled }
        .onKeyPress(.rightArrow) { model.stepPreview(1); return .handled }
    }
}

/// `‹  1 / 12 · KAI-0042 → KAI-0053  ›` — adet > 1 ise her etiketi tek tek önizle.
struct PreviewNavigator: View {
    @EnvironmentObject private var model: EditorModel

    var body: some View {
        if model.labelCount > 1 {
            HStack(spacing: Theme.Space.s12) {
                navButton(icon: "chevron.left", delta: -1, label: "Önceki etiket", disabled: model.previewIndex == 0)
                Text(summary)
                    .font(Theme.Typo.label)
                    .foregroundStyle(Theme.textSecondary)
                    .monospacedDigit()
                navButton(icon: "chevron.right", delta: 1, label: "Sonraki etiket", disabled: model.previewIndex >= model.labelCount - 1)
            }
        }
    }

    private var summary: String {
        let n = model.labelCount
        let values = model.document.templateValues(overrides: model.formValues)
        if let first = model.document.serialLabel(counter: model.counterStart, values: values),
           let last = model.document.serialLabel(counter: model.counterStart + n - 1, values: values) {
            return "\(model.previewIndex + 1) / \(n) · \(first) → \(last)"
        }
        return "\(n) adet aynı etiket"
    }

    private func navButton(icon: String, delta: Int, label: String, disabled: Bool) -> some View {
        Button { model.stepPreview(delta) } label: {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .frame(width: 32, height: 32)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.35 : 1)
        .accessibilityLabel(label)
    }
}

/// İnce ayarın önizlemede nereye denk geldiği. Etiket içeriği yerinde kalır; sütun yazısı kafa konumunu söyler.
struct ShiftGuideOverlay: View {
    @EnvironmentObject private var model: EditorModel

    var body: some View {
        if model.showShiftGuide, let img = model.preview?.monoImage {
            let dx = Units.dots(model.printShiftXmm, dpi: model.document.dpi)
            let dy = Units.dots(model.printShiftYmm, dpi: model.document.dpi)
            GeometryReader { geo in
                let sx = geo.size.width / CGFloat(max(img.width, 1))
                let sy = geo.size.height / CGFloat(max(img.height, 1))
                RoundedRectangle(cornerRadius: 2)
                    .stroke(Theme.accent, lineWidth: 1.5)
                    .offset(x: CGFloat(dx) * sx, y: CGFloat(dy) * sy)
                Text(String(format: "Sütun %.1f mm", model.placementColumnMM))
                    .font(Theme.Typo.caption)
                    .foregroundStyle(Theme.accent)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Theme.surface.opacity(0.9))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .padding(6)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}
