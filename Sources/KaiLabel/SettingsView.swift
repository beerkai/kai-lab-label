import SwiftUI
import LabelCore

/// Ayarlar (⌘,): görünüm. Sistem Picker kullanılmaz; etiketler her zaman görünür.
struct SettingsView: View {
    @EnvironmentObject private var model: EditorModel
    @Environment(\.kaiSnapshotEmbed) private var snapshotEmbed

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.s16) {
                Text("Görünüm")
                    .font(Theme.Typo.panelTitle)
                    .foregroundStyle(Theme.textPrimary)
                PillPicker(items: AppAppearance.allCases, selection: $model.appearance, title: \.title)
                Text("Açık, koyu veya sistem ayarı. Etiket kâğıdı her iki modda da beyaz kalır.")
                    .font(Theme.Typo.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Yazıcı dili")
                    .font(Theme.Typo.panelTitle)
                    .foregroundStyle(Theme.textPrimary)
                PillPicker(items: PrinterLanguage.allCases, selection: $model.printerLanguage, title: \.title)
                Text("Bitmap bu dille gider. Bu yazıcı PPLA (Ap4.04). Kuyruk adında PPLA veya PPLB varsa, siz seçene kadar o önerilir.")
                    .font(Theme.Typo.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("PPLA grafik")
                    .font(Theme.Typo.panelTitle)
                    .foregroundStyle(Theme.textPrimary)
                PillPicker(items: PPLAImageFormat.allCases, selection: $model.pplaImageFormat, title: \.title)
                Text("Varsayılan bitişik HEX. Bu yazıcıda normal Yazdır bu yolla basıldı. Eski V1–V4 denemeleri Konsol’da Gelişmiş / Teşhis altındadır.")
                    .font(Theme.Typo.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                PrintShiftFields()
                    .id("print-shift")
                Toggle("Yeni sürümü kontrol et", isOn: $model.checksForUpdates)
                    .toggleStyle(.checkbox)
                    .font(Theme.Typo.label)
                    .foregroundStyle(Theme.textPrimary)
                    .onChange(of: model.checksForUpdates) { _, on in
                        if on { model.refreshUpdateOffer() } else { model.updateOffer = nil }
                    }
                Text("GitHub’daki sürüme bakar. Özel depo veya ağ yoksa sessizce geçer.")
                    .font(Theme.Typo.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(Theme.Space.s20)
        }
        .onAppear {
            guard snapshotEmbed else { return }
            DispatchQueue.main.async {
                proxy.scrollTo("print-shift", anchor: .bottom)
            }
        }
        }
        .frame(width: 460, alignment: .topLeading)
        .frame(maxHeight: snapshotEmbed ? .infinity : 980, alignment: .topLeading)
        .background(Theme.background)
        .preferredColorScheme(model.appearance.colorScheme)
    }
}

/// Ayarlar ve yazıcı popover'ı. Değer bu kuyrukta kalır.
struct PrintShiftFields: View {
    @EnvironmentObject private var model: EditorModel

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s8) {
            Text("Etiket yatay konumu")
                .font(Theme.Typo.panelTitle)
                .foregroundStyle(Theme.textPrimary)
            HStack(spacing: Theme.Space.s8) {
                Text("Kafa")
                    .font(Theme.Typo.label)
                    .foregroundStyle(Theme.textSecondary)
                TextField("104", value: $model.headWidthMM, format: .number.precision(.fractionLength(0...1)))
                    .textFieldStyle(.plain)
                    .font(Theme.Typo.monoSmall)
                    .frame(width: 56)
                    .padding(Theme.Space.s8)
                    .background(RoundedRectangle(cornerRadius: Theme.Radius.input).fill(Theme.surface))
                    .overlay(RoundedRectangle(cornerRadius: Theme.Radius.input).stroke(Theme.border, lineWidth: 1))
                    .accessibilityLabel("Kafa genişliği milimetre")
                Text("mm")
                    .font(Theme.Typo.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            PillPicker(items: LabelHorizontalAlign.allCases, selection: $model.horizontalAlign, title: \.title)
            if model.horizontalAlign == .custom {
                shiftField("Başlangıç", value: $model.customStartMM, step: 0.1, range: -20...200, label: "Özel başlangıç milimetre")
            }
            Toggle("1 mm ızgaraya yapış", isOn: $model.gridSnap)
                .toggleStyle(.checkbox)
                .font(Theme.Typo.label)
            Text(placementCaption)
                .font(Theme.Typo.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("İnce ayar")
                .font(Theme.Typo.label)
                .foregroundStyle(Theme.textSecondary)
            HStack(spacing: Theme.Space.s12) {
                shiftField("X", value: $model.printShiftXmm, step: 0.1, range: -200...200, label: "İnce ayar X milimetre")
                shiftField("Y", value: $model.printShiftYmm, step: 0.1, range: -200...200, label: "İnce ayar Y milimetre")
            }
            Text("±0,1 mm. Negatif X sola, negatif Y yukarı. Konum 1Y sütununa eklenir; görüntü kırpılmaz. Yalnızca bu kuyruk.")
                .font(Theme.Typo.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Toggle("Önizlemede kılavuz", isOn: $model.showShiftGuide)
                .font(Theme.Typo.label)
                .foregroundStyle(Theme.textPrimary)
            Text("Koparma konumu")
                .font(Theme.Typo.panelTitle)
                .foregroundStyle(Theme.textPrimary)
            Toggle("Açık", isOn: $model.tearEnabled)
                .toggleStyle(.checkbox)
                .font(Theme.Typo.label)
                .foregroundStyle(Theme.textPrimary)
            if model.tearEnabled {
                HStack(alignment: .bottom, spacing: Theme.Space.s12) {
                    shiftField("Mesafe", value: $model.tearMM, step: 0.1, range: PPLAStopPosition.minMM...PPLAStopPosition.maxMM, label: "Koparma konumu milimetre")
                    Button("Test et") { model.printTearTest() }
                        .buttonStyle(SecondaryButtonStyle())
                        .disabled(model.selectedQueue == nil || model.isPrinting)
                        .accessibilityLabel("Koparma testi, iki etiket")
                }
            }
            Text("Baskıdan sonra etiketin boşluğu çıtaya gelene kadar artırın")
                .font(Theme.Typo.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var placementCaption: String {
        let mm = model.placementColumnMM
        let text = String(format: "Sol kenar kafada %.1f mm.", mm)
        return text + " Varsayılan orta: 50 mm etiket 104 mm kafada ~27 mm’den başlar."
    }

    private func shiftField(_ title: String, value: Binding<Double>, step: Double, range: ClosedRange<Double>, label: String) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s4) {
            Text(title).font(Theme.Typo.label).foregroundStyle(Theme.textSecondary)
            HStack(spacing: 4) {
                TextField("0", value: value, format: .number.precision(.fractionLength(0...2)))
                    .textFieldStyle(.plain)
                    .font(Theme.Typo.monoSmall)
                    .padding(Theme.Space.s8)
                    .background(RoundedRectangle(cornerRadius: Theme.Radius.input).fill(Theme.surface))
                    .overlay(RoundedRectangle(cornerRadius: Theme.Radius.input).stroke(Theme.border, lineWidth: 1))
                Stepper("", value: value, in: range, step: step)
                    .labelsHidden()
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(label)
        }
    }
}
