import SwiftUI
import AppKit
import LabelCore
import PrinterKit

/// Bas modu sağ panel: "Bu baskı" — şablon alanları, seri, adet, Yazdır.
struct PrintPanel: View {
    @EnvironmentObject private var model: EditorModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Bu baskı")
                    .font(Theme.Typo.sectionTitle)
                    .foregroundStyle(Theme.textPrimary)
                    .columnHeaderRow()
                    .padding(.bottom, Theme.Space.s8)

                VStack(alignment: .leading, spacing: Theme.Space.s16) {
                    ForEach(model.document.fields) { field in
                        FieldInput(field: field)
                    }

                    if model.document.usesCounter {
                        SerialStartField()
                    }

                    VStack(alignment: .leading, spacing: Theme.Space.s6) {
                        Text("Adet").font(Theme.Typo.label).foregroundStyle(Theme.textSecondary)
                        CountStepper()
                    }

                    PrintButton()
                    PrinterHint()

                    RecentPrintsSection()
                }
                .padding(.horizontal, Theme.Space.s16)
                .padding(.bottom, Theme.Space.s16)
            }
        }
        .frame(width: Theme.Metrics.rightColumnWidth)
        .frame(maxHeight: .infinity)
        .background(Theme.surface)
    }
}

// MARK: - Alanlar

private struct FieldBox: ViewModifier {
    var invalid: Bool

    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            .font(Theme.Typo.input)
            .foregroundStyle(Theme.textPrimary)
            .padding(.vertical, 11)
            .padding(.horizontal, Theme.Space.s12)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.input).fill(Theme.surface))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Radius.input)
                    .stroke(invalid ? Theme.danger : Theme.border, lineWidth: invalid ? 1.5 : 1)
            )
    }
}

private extension View {
    func fieldBox(invalid: Bool = false) -> some View { modifier(FieldBox(invalid: invalid)) }
}

/// `TemplateField` türüne göre giriş: text / number / date / choice.
struct FieldInput: View {
    @EnvironmentObject private var model: EditorModel
    let field: TemplateField

    private var value: Binding<String> {
        Binding(
            get: { model.formValues[field.id] ?? field.defaultValue },
            set: { model.formValues[field.id] = $0 }
        )
    }

    private var productID: UUID? {
        let name = model.formValues["urun"] ?? ""
        return model.catalog.items.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }?.id
    }

    private var variations: [String] {
        guard let id = productID, let item = model.catalog.item(id) else { return [] }
        return item.variationNames
    }

    private var invalid: Bool {
        field.isRequired && value.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s6) {
            HStack(spacing: Theme.Space.s4) {
                Text(field.label).font(Theme.Typo.label).foregroundStyle(Theme.textSecondary)
                if field.isRequired { Text("*").font(Theme.Typo.label).foregroundStyle(Theme.danger) }
            }
            input
            if invalid {
                Text("Bu alan zorunlu").font(Theme.Typo.caption).foregroundStyle(Theme.danger)
            }
        }
    }

    @ViewBuilder
    private var input: some View {
        switch field.kind {
        case .text where field.id == "urun":
            ComboBox(
                placeholder: "Ürün seç",
                text: value,
                options: model.catalog.items.map(\.name),
                allowsCreate: true,
                pinnedOpen: model.snapshotPickerOpen,
                onCreate: { name in model.addQuickProduct(name: name) }
            )
        case .text where field.id == "var":
            ComboBox(
                placeholder: "Varyasyon",
                text: value,
                options: variations,
                allowsCreate: true,
                onCreate: { name in
                    if let id = productID { model.catalog.addVariation(name, to: id); try? model.catalog.save() }
                }
            )
        case .text:
            TextField("", text: value)
                .fieldBox(invalid: invalid)
                .accessibilityLabel(field.label)
        case .number:
            TextField("", text: Binding(
                get: { value.wrappedValue },
                set: { value.wrappedValue = $0.filter { "0123456789.,-".contains($0) } }
            ))
            .fieldBox(invalid: invalid)
            .accessibilityLabel(field.label)
        case .date:
            DatePicker("", selection: Binding(
                get: { TemplateField.parseDate(value.wrappedValue) ?? Date() },
                set: { value.wrappedValue = TemplateField.formatDate($0) }
            ), displayedComponents: .date)
            .labelsHidden()
            .datePickerStyle(.field)
            .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
            .accessibilityLabel(field.label)
        case .choice:
            ComboBox(placeholder: "Seç", text: value, options: field.options, allowsCreate: true)
        }
    }
}

struct SerialStartField: View {
    @EnvironmentObject private var model: EditorModel

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s6) {
            Text("Seri başlangıç").font(Theme.Typo.label).foregroundStyle(Theme.textSecondary)
            TextField("", value: $model.counterStart, format: .number.grouping(.never))
                .textFieldStyle(.plain)
                .font(Theme.Typo.monoLarge)
                .foregroundStyle(Theme.textPrimary)
                .padding(.vertical, 11)
                .padding(.horizontal, Theme.Space.s12)
                .background(RoundedRectangle(cornerRadius: Theme.Radius.input).fill(Theme.surface))
                .overlay(RoundedRectangle(cornerRadius: Theme.Radius.input).stroke(Theme.border, lineWidth: 1))
                .accessibilityLabel("Seri başlangıç numarası")
            Text("Baskıdan sonra otomatik ilerler.")
                .font(Theme.Typo.caption)
                .foregroundStyle(Theme.textSecondary)
        }
    }
}

// MARK: - Adet

struct CountStepper: View {
    @EnvironmentObject private var model: EditorModel

    var body: some View {
        HStack(spacing: Theme.Space.s12) {
            stepButton(icon: "minus", sign: -1, label: "Adedi azalt")
            TextField("", value: $model.labelCount, format: .number.grouping(.never))
                .textFieldStyle(.plain)
                .font(Theme.Typo.count)
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.center)
                .frame(minWidth: 80, maxWidth: .infinity)
                .accessibilityLabel("Etiket adedi")
            stepButton(icon: "plus", sign: 1, label: "Adedi artır")
        }
    }

    private func stepButton(icon: String, sign: Int, label: String) -> some View {
        Button {
            let step = NSEvent.modifierFlags.contains(.option) ? 10 : 1 // ⌥ tıklama ±10
            model.labelCount += sign * step
        } label: {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .frame(width: Theme.Metrics.touchTarget, height: Theme.Metrics.touchTarget)
                .background(RoundedRectangle(cornerRadius: Theme.Radius.stepper).fill(Theme.fieldFill))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .help("⌥ ile ±10")
    }
}

// MARK: - Yazdır

struct PrintButton: View {
    @EnvironmentObject private var model: EditorModel

    var body: some View {
        Button { model.printCurrent() } label: {
            HStack(spacing: Theme.Space.s8) {
                if model.isPrinting {
                    ProgressView().controlSize(.small).tint(Theme.surface)
                } else {
                    Image(systemName: model.lastSentCount != nil ? "checkmark" : "printer.fill")
                }
                Text(title)
            }
            .font(Theme.Typo.printButton)
            .foregroundStyle(Theme.onAccent)
            .frame(maxWidth: .infinity, minHeight: Theme.Metrics.printButtonMinHeight)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.printButton).fill(fill))
            .opacity(model.canPrint || model.isPrinting || model.lastSentCount != nil ? 1 : 0.4)
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.printButton))
        }
        .buttonStyle(.plain)
        .disabled(!model.canPrint)
        .keyboardShortcut(.return, modifiers: .command)
        .accessibilityLabel(title)
    }

    private var fill: Color { model.lastSentCount != nil ? Theme.successFill : Theme.accentFill }

    private var title: String {
        if model.isPrinting {
            if let p = model.printProgress { return "Yazdırılıyor \(p.done)/\(p.total)…" }
            return "Yazdırılıyor…"
        }
        if let n = model.lastSentCount { return "\(n) etiket gönderildi" }
        return "\(model.labelCount) etiket yazdır"
    }
}

/// Yazıcı yoksa / sanal yazıcıysa butonun altındaki bağlantı veya uyarı.
struct PrinterHint: View {
    @EnvironmentObject private var model: EditorModel

    var body: some View {
        switch model.printerIndicator {
        case .missing:
            Button("Yazıcı bulunamadı — Kur") { SystemSettings.openPrinters() }
                .buttonStyle(.plain)
                .font(Theme.Typo.label)
                .foregroundStyle(Theme.accent)
        case .virtual:
            Text("Sanal yazıcı seçili: baskı dosyaya kaydedilir (Çıktılar klasörü).")
                .font(Theme.Typo.caption)
                .foregroundStyle(Theme.textSecondary)
        default:
            if !model.missingRequired.isEmpty {
                Text("Zorunlu alanları doldur.")
                    .font(Theme.Typo.caption)
                    .foregroundStyle(Theme.danger)
            }
        }
    }
}


// MARK: - Son baskılar

/// En fazla 5 satır: "Şablon · N adet" + göreli zaman.
/// Serisiz kayıt: hemen geri yükle. Serili kayıt: her seferinde "devam et / aynı seriler" sorulur.
struct RecentPrintsSection: View {
    @EnvironmentObject private var model: EditorModel
    @State private var pending: PrintRecord?
    @State private var confirmClear = false

    var body: some View {
        let rows = model.printState.recent(5)
        let empty = model.printState.history.isEmpty
        VStack(alignment: .leading, spacing: Theme.Space.s8) {
            Rectangle().fill(Theme.dividerSoft).frame(height: 1)
            HStack(alignment: .firstTextBaseline) {
                Text("SON BASKILAR")
                    .font(Theme.Typo.overline)
                    .tracking(Theme.Typo.overlineTracking)
                    .foregroundStyle(Theme.textSecondary)
                Spacer()
                Button("Geçmişi sıfırla") { confirmClear = true }
                    .buttonStyle(.plain)
                    .font(Theme.Typo.caption)
                    .foregroundStyle(empty ? Theme.textSecondary : Theme.danger)
                    .disabled(empty)
            }
            .padding(.top, Theme.Space.s4)

            if !rows.isEmpty {
                ForEach(rows) { r in
                    Button { tap(r) } label: {
                        HistoryRow(record: r, time: RelativeTime.describe(r.date))
                            .background(RoundedRectangle(cornerRadius: Theme.Radius.input).fill(Theme.fieldFill))
                    }
                    .buttonStyle(.plain)
                    .help("Aynı baskıyı tekrar al")
                    .accessibilityLabel("\(r.historyTitle), \(r.historyDetail), \(RelativeTime.describe(r.date)). Tekrar bas")
                    .popover(isPresented: Binding(
                        get: { pending?.id == r.id },
                        set: { if !$0 { pending = nil } }
                    ), arrowEdge: .leading) {
                        if case .ask(let start) = Reprint.action(for: r) {
                            ReprintSerialChoicePopover(
                                record: r,
                                originalStart: start,
                                currentCounter: model.currentCounter(for: r),
                                onChoose: { choice in
                                    pending = nil
                                    model.reprint(r, serial: choice)
                                },
                                onCancel: { pending = nil }
                            )
                        }
                    }
                }
            }
        }
        .confirmationDialog("Geçmiş silinsin mi?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Sil", role: .destructive) { model.clearPrintHistory() }
            Button("Vazgeç", role: .cancel) {}
        } message: {
            Text("Tüm baskı geçmişi kalıcı olarak silinecek. Bu işlem geri alınamaz.")
        }
    }

    private func tap(_ record: PrintRecord) {
        switch Reprint.action(for: record) {
        case .restoreOnly:
            model.reprint(record)
        case .ask:
            pending = record
        }
    }
}

/// Theme belirteçleriyle seri seçimi. Sistem confirmationDialog kullanılmaz (stil uygulanamaz).
struct ReprintSerialChoicePopover: View {
    let record: PrintRecord
    let originalStart: Int
    let currentCounter: Int
    let onChoose: (Reprint.SerialChoice) -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s12) {
            Text("Tekrar bas")
                .font(Theme.Typo.sectionTitle)
                .foregroundStyle(Theme.textPrimary)
            Text("“\(record.templateName)” · \(record.count) adet")
                .font(Theme.Typo.body)
                .foregroundStyle(Theme.textSecondary)
            Text("Bu kayıtta seri numarası var. Değerler ve adet geri yüklenecek; seriyi sen seç.")
                .font(Theme.Typo.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            choiceButton(
                title: "Seriye devam et",
                detail: "Güncel sayaçtan başlar (\(currentCounter))",
                style: .accent
            ) { onChoose(.continueSeries) }

            choiceButton(
                title: "Aynı serileri bas",
                detail: "Orijinal aralık: \(originalStart)…\(record.serialRange?.upperBound ?? originalStart)",
                style: .secondary
            ) { onChoose(.reprintOriginal) }

            Button("Vazgeç", action: onCancel)
                .buttonStyle(.plain)
                .font(Theme.Typo.label)
                .foregroundStyle(Theme.textSecondary)
                .frame(maxWidth: .infinity)
                .accessibilityLabel("Vazgeç")
        }
        .padding(Theme.Space.s16)
        .frame(width: 280)
        .background(Theme.surface)
    }

    private enum Style { case accent, secondary }

    private func choiceButton(title: String, detail: String, style: Style, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: Theme.Space.s4) {
                Text(title)
                    .font(Theme.Typo.bodySemibold)
                Text(detail)
                    .font(Theme.Typo.caption)
            }
            .foregroundStyle(style == .accent ? Theme.onAccent : Theme.textPrimary)
            .padding(.horizontal, Theme.Space.s12)
            .padding(.vertical, Theme.Space.s10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Theme.Radius.input)
                    .fill(style == .accent ? Theme.accentFill : Theme.fieldFill)
            )
            .overlay {
                if style == .secondary {
                    RoundedRectangle(cornerRadius: Theme.Radius.input).stroke(Theme.border, lineWidth: 1)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.input))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title). \(detail)")
    }
}
