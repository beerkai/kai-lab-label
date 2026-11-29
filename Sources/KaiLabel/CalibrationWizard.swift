import SwiftUI
import LabelCore

/// Etiket boyu, boşluk, konum ve koyuluk. Ham konsol son adımda, Gelişmiş bölümünde.
struct CalibrationWizard: View {
    @EnvironmentObject private var model: EditorModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        StudioSheet(maxWidth: 920, fill: true) {
        VStack(spacing: 0) {
            HStack {
                Text("Kalibrasyon")
                    .font(Theme.Typo.panelTitle)
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Button("Kapat") { close() }
                    .buttonStyle(SecondaryButtonStyle())
            }
            .padding(.horizontal, Theme.Space.s20)
            .padding(.vertical, Theme.Space.s12)
            .background(Theme.surface)
            Rectangle().fill(Theme.divider).frame(height: 1)
            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: Theme.Space.s4) {
                    ForEach(CalibrationStep.allCases) { step in
                        stepButton(step)
                    }
                    Spacer(minLength: 0)
                }
                .padding(Theme.Space.s16)
                .frame(width: 200, alignment: .topLeading)
                .background(Theme.background)
                Rectangle().fill(Theme.divider).frame(width: 1)
                stepBody
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .background(Theme.surface)
            }
        }
        }
    }

    private func stepButton(_ step: CalibrationStep) -> some View {
        let on = model.calibrationStep == step
        return Button {
            model.calibrationStep = step
        } label: {
            Text(step.title)
                .font(Theme.Typo.bodySemibold)
                .foregroundStyle(on ? Theme.selectedRowText : Theme.textPrimary)
                .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                .padding(.horizontal, Theme.Space.s12)
                .background(RoundedRectangle(cornerRadius: Theme.Radius.input).fill(on ? Theme.selectedRowFill : Color.clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var stepBody: some View {
        if model.calibrationStep == .advanced {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.s8) {
                    Text(CalibrationStep.advanced.title)
                        .font(Theme.Typo.sectionTitle)
                        .foregroundStyle(Theme.textPrimary)
                    Text(CalibrationStep.advanced.detail)
                        .font(Theme.Typo.body)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    RawConsoleView(preset: model.consolePreset, embedded: true)
                }
                .padding(Theme.Space.s16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            VStack(alignment: .leading, spacing: Theme.Space.s16) {
                Text(model.calibrationStep.title)
                    .font(Theme.Typo.sectionTitle)
                    .foregroundStyle(Theme.textPrimary)
                Text(model.calibrationStep.detail)
                    .font(Theme.Typo.body)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                controls
                Button("Test deseni bas") { model.printCalibrationPattern() }
                    .buttonStyle(AccentButtonStyle())
                    .disabled(model.isPrinting || model.selectedQueue == nil)
                Text("Desen çerçeve, artı ve ölçü yazar. Şablonunun öğelerine dokunmaz.")
                    .font(Theme.Typo.caption)
                    .foregroundStyle(Theme.textSecondary)
                Spacer(minLength: 0)
            }
            .padding(Theme.Space.s20)
        }
    }

    @ViewBuilder
    private var controls: some View {
        switch model.calibrationStep {
        case .length:
            mm("Yükseklik", value: $model.document.heightMM, range: 10...300)
            mm("Genişlik", value: $model.document.widthMM, range: 10...104)
        case .gap:
            mm("Boşluk", value: $model.document.gapMM, range: 0...30)
        case .offset:
            mm("X", value: $model.document.printSettings.offsetXmm, range: -20...20)
            mm("Y", value: $model.document.printSettings.offsetYmm, range: -20...20)
        case .density:
            VStack(alignment: .leading, spacing: Theme.Space.s8) {
                Text("Koyuluk \(model.document.printSettings.density)")
                    .font(Theme.Typo.label)
                    .foregroundStyle(Theme.textPrimary)
                Slider(value: Binding(
                    get: { Double(model.document.printSettings.density) },
                    set: { model.document.printSettings.density = Int($0.rounded()) }
                ), in: 0...15, step: 1)
            }
            .frame(maxWidth: 360)
        case .advanced:
            EmptyView()
        }
    }

    private func mm(_ title: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        HStack(spacing: Theme.Space.s8) {
            Text(title)
                .font(Theme.Typo.label)
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 88, alignment: .leading)
            TextField("0", value: value, format: .number.precision(.fractionLength(0...2)))
                .textFieldStyle(.plain)
                .font(Theme.Typo.mono)
                .foregroundStyle(Theme.textPrimary)
                .padding(Theme.Space.s8)
                .frame(width: 88)
                .background(RoundedRectangle(cornerRadius: Theme.Radius.input).fill(Theme.fieldFill))
                .overlay(RoundedRectangle(cornerRadius: Theme.Radius.input).stroke(Theme.border, lineWidth: 1))
            Stepper("", value: value, in: range, step: 0.1)
                .labelsHidden()
            Text("mm")
                .font(Theme.Typo.caption)
                .foregroundStyle(Theme.textSecondary)
        }
    }

    private func close() {
        model.showCalibration = false
        if model.snapshotPage?.rawValue.hasPrefix("cal") == true { model.snapshotPage = nil }
        dismiss()
    }
}
