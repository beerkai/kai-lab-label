import SwiftUI
import AppKit
import LabelCore

/// Kargo sekmesi: bırak, 1-bit önizle, yazdır. Şablon listesine dosya eklemez.
struct CargoModeView: View {
    @EnvironmentObject private var model: EditorModel
    @State private var dropTargeted = false

    var body: some View {
        HStack(spacing: 0) {
            cargoStage
            Rectangle().fill(Theme.divider).frame(width: 1)
            CargoPanel()
        }
        .background(Theme.background)
        .dropDestination(for: URL.self) { urls, _ in
            model.importDroppedFiles(urls, ontoCanvas: false)
        } isTargeted: { dropTargeted = $0 }
        .overlay {
            if dropTargeted {
                RoundedRectangle(cornerRadius: Theme.Radius.card)
                    .stroke(Theme.accent, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                    .padding(Theme.Space.s8)
                    .allowsHitTesting(false)
            }
        }
    }

    @ViewBuilder
    private var cargoStage: some View {
        if model.cargoLoaded, let img = model.preview?.monoImage {
            VStack(spacing: Theme.Space.s16) {
                Spacer(minLength: 0)
                Image(decorative: img, scale: 1)
                    .resizable()
                    .interpolation(.none)
                    .aspectRatio(CGFloat(img.width) / CGFloat(max(img.height, 1)), contentMode: .fit)
                    .frame(maxWidth: Theme.Metrics.previewMaxWidth)
                    .background(Theme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.preview))
                    .shadow(color: Theme.previewShadow, radius: Theme.previewShadowRadius, y: Theme.previewShadowY)
                    .padding(.horizontal, Theme.Space.s32)
                    .accessibilityLabel("Kargo önizlemesi")
                Text("\(fmt(model.cargoDocument.widthMM))×\(fmt(model.cargoDocument.heightMM)) mm · \(model.cargoDocument.widthDots)×\(model.cargoDocument.heightDots) dot · 203 dpi")
                    .font(Theme.Typo.caption)
                    .foregroundStyle(Theme.textSecondary)
                if let warn = model.renderError {
                    Label(warn, systemImage: "exclamationmark.triangle.fill")
                        .font(Theme.Typo.caption)
                        .foregroundStyle(Theme.warning)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(spacing: Theme.Space.s16) {
                Image(systemName: "shippingbox")
                    .font(.system(size: 28, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
                Text("Kargo PDF'ini buraya bırak")
                    .font(Theme.Typo.panelTitle)
                    .foregroundStyle(Theme.textPrimary)
                Text("100×140 mm, direkt termal. Kırpılır, gerekirse 90° sola döner.")
                    .font(Theme.Typo.body)
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
                Button("Dosya seç…") { model.addCargoPDF() }
                    .buttonStyle(AccentButtonStyle())
            }
            .padding(Theme.Space.s32)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// Sağ panel: adet, sayfa, yön, ölçü, baskı türü, Yazdır.
struct CargoPanel: View {
    @EnvironmentObject private var model: EditorModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Kargo")
                    .font(Theme.Typo.sectionTitle)
                    .foregroundStyle(Theme.textPrimary)
                    .columnHeaderRow()
                    .padding(.bottom, Theme.Space.s8)

                VStack(alignment: .leading, spacing: Theme.Space.s16) {
                    if model.cargoLoaded {
                        loadedControls
                    } else {
                        Text("PDF veya görsel bırakınca önizleme burada hazırlanır. Şablon listesine eklenmez.")
                            .font(Theme.Typo.caption)
                            .foregroundStyle(Theme.textSecondary)
                        sizePicker
                        mediaPicker
                    }

                    VStack(alignment: .leading, spacing: Theme.Space.s6) {
                        Text("Adet").font(Theme.Typo.label).foregroundStyle(Theme.textSecondary)
                        cargoCountStepper
                    }

                    cargoPrintButton
                    PrinterHint()
                }
                .padding(.horizontal, Theme.Space.s16)
                .padding(.bottom, Theme.Space.s16)
            }
        }
        .frame(width: Theme.Metrics.rightColumnWidth)
        .frame(maxHeight: .infinity)
        .background(Theme.surface)
    }

    @ViewBuilder
    private var loadedControls: some View {
        if let image = model.cargoImage {
            HStack(spacing: Theme.Space.s6) {
                Button("90° sola") { model.turnCargo(by: 90) }
                Button("90° sağa") { model.turnCargo(by: 270) }
                Button("180°") { model.turnCargo(by: 180) }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Toggle("Kırp", isOn: Binding(
                get: { image.cropToContent },
                set: { value in model.updateCargoImage { $0.cropToContent = value } }
            ))

            if model.cargoPageCount > 1 {
                Stepper(value: Binding(
                    get: { image.pageIndex },
                    set: { value in model.updateCargoImage { $0.pageIndex = value } }
                ), in: 0...(model.cargoPageCount - 1)) {
                    Text("Sayfa \(min(image.pageIndex, model.cargoPageCount - 1) + 1) / \(model.cargoPageCount)")
                }
                Toggle("Tüm sayfaları bas", isOn: Binding(
                    get: { image.printAllPages },
                    set: { value in model.updateCargoImage { $0.printAllPages = value } }
                ))
            }
        }

        sizePicker
        mediaPicker

        HStack(spacing: Theme.Space.s8) {
            Button("Başka PDF") { model.addCargoPDF() }
                .buttonStyle(SecondaryButtonStyle())
            Button("Temizle") { model.clearCargo() }
                .buttonStyle(SecondaryButtonStyle())
        }
    }

    private var sizePicker: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s6) {
            Text("Boyut").font(Theme.Typo.label).foregroundStyle(Theme.textSecondary)
            HStack(spacing: Theme.Space.s6) {
                ForEach(LabelSizePreset.cargoChoices) { preset in
                    let on = model.cargoPreset.id == preset.id
                    Button(shortName(preset)) { model.applyCargoPreset(preset) }
                        .buttonStyle(.plain)
                        .font(Theme.Typo.caption)
                        .foregroundStyle(on ? Theme.selectedRowText : Theme.textPrimary)
                        .padding(.horizontal, Theme.Space.s8)
                        .frame(minHeight: 28)
                        .background(Capsule().fill(on ? Theme.selectedRowFill : Theme.fieldFill))
                }
            }
        }
    }

    private var mediaPicker: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s6) {
            Text("Baskı türü").font(Theme.Typo.label).foregroundStyle(Theme.textSecondary)
            Picker("Baskı türü", selection: Binding(
                get: { model.cargoDocument.printSettings.media },
                set: { model.setCargoMedia($0) }
            )) {
                ForEach(PrintMedia.allCases, id: \.self) { media in
                    Text(media.title).tag(media)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
    }

    private var cargoCountStepper: some View {
        HStack(spacing: Theme.Space.s12) {
            cargoStep(icon: "minus", sign: -1, label: "Adedi azalt")
            TextField("", value: $model.cargoCount, format: .number.grouping(.never))
                .textFieldStyle(.plain)
                .font(Theme.Typo.count)
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.center)
                .frame(minWidth: 80, maxWidth: .infinity)
                .accessibilityLabel("Etiket adedi")
            cargoStep(icon: "plus", sign: 1, label: "Adedi artır")
        }
    }

    private func cargoStep(icon: String, sign: Int, label: String) -> some View {
        Button {
            let step = NSEvent.modifierFlags.contains(.option) ? 10 : 1
            model.cargoCount += sign * step
        } label: {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .frame(width: Theme.Metrics.touchTarget, height: Theme.Metrics.touchTarget)
                .background(RoundedRectangle(cornerRadius: Theme.Radius.stepper).fill(Theme.fieldFill))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private var cargoPrintButton: some View {
        Button { model.printCurrent() } label: {
            HStack(spacing: Theme.Space.s8) {
                if model.isPrinting {
                    ProgressView().controlSize(.small).tint(Theme.surface)
                } else {
                    Image(systemName: model.lastSentCount != nil ? "checkmark" : "printer.fill")
                }
                Text(printTitle)
            }
            .font(Theme.Typo.printButton)
            .foregroundStyle(Theme.onAccent)
            .frame(maxWidth: .infinity, minHeight: Theme.Metrics.printButtonMinHeight)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.printButton).fill(model.lastSentCount != nil ? Theme.successFill : Theme.accentFill))
            .opacity(model.canPrint || model.isPrinting || model.lastSentCount != nil ? 1 : 0.4)
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.printButton))
        }
        .buttonStyle(.plain)
        .disabled(!model.canPrint)
        .keyboardShortcut(.return, modifiers: .command)
        .accessibilityLabel(printTitle)
    }

    private var printTitle: String {
        if model.isPrinting {
            if let p = model.printProgress { return "Yazdırılıyor \(p.done)/\(p.total)…" }
            return "Yazdırılıyor…"
        }
        if let n = model.lastSentCount { return "\(n) etiket gönderildi" }
        return "Yazdır"
    }

    private func shortName(_ preset: LabelSizePreset) -> String {
        "\(Int(preset.widthMM))×\(Int(preset.heightMM))"
    }
}
