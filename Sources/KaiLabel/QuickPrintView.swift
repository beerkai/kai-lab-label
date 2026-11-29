import SwiftUI
import AppKit
import LabelCore

/// Toplu Bas. Tek satır hâlâ tek tıkla basılır; liste kaydedilir.
struct QuickPrintView: View {
    @EnvironmentObject private var model: EditorModel
    @EnvironmentObject private var library: TemplateLibrary
    @State private var confirmClearList = false

    var body: some View {
        HStack(spacing: 0) {
            templateColumn
            Rectangle().fill(Theme.divider).frame(width: 1)
            PreviewCard()
            Rectangle().fill(Theme.divider).frame(width: 1)
            formColumn
        }
        .background(Theme.background)
        .confirmationDialog("Liste temizlensin mi?", isPresented: $confirmClearList, titleVisibility: .visible) {
            Button("Temizle", role: .destructive) { model.clearBatchList() }
            Button("Vazgeç", role: .cancel) {}
        } message: {
            Text("Toplu baskı listesindeki tüm satırlar silinecek.")
        }
        .onKeyPress(.return) {
            guard NSApp.keyWindow?.firstResponder is NSTextView == false else { return .ignored }
            guard !model.isPrinting else { return .ignored }
            model.printBatch(onlySelected: true)
            return .handled
        }
    }

    private var templateColumn: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Şablon")
                .font(Theme.Typo.sectionTitle)
                .foregroundStyle(Theme.textPrimary)
                .columnHeaderRow()
                .padding(.bottom, Theme.Space.s8)
            ScrollView {
                VStack(spacing: Theme.Space.s6) {
                    ForEach(library.items) { item in
                        let selected = model.fileURL == item.url
                        Button { model.loadTemplate(item) } label: {
                            Text(item.document.name)
                                .font(selected ? Theme.Typo.bodySemibold : Theme.Typo.body)
                                .foregroundStyle(selected ? Theme.selectedRowText : Theme.textPrimary)
                                .lineLimit(2)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(Theme.Space.s10)
                                .background(RoundedRectangle(cornerRadius: Theme.Radius.input).fill(selected ? Theme.selectedRowFill : Theme.surface))
                                .overlay(RoundedRectangle(cornerRadius: Theme.Radius.input).stroke(selected ? Theme.accent : Theme.border, lineWidth: selected ? 1.5 : 1))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(item.document.name)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                .padding(.horizontal, Theme.Space.s16)
                .padding(.bottom, Theme.Space.s16)
            }
        }
        .frame(width: 220)
        .background(Theme.background)
    }

    private var formColumn: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Toplu bas")
                        .font(Theme.Typo.sectionTitle)
                        .foregroundStyle(Theme.textPrimary)
                        .columnHeaderRow()
                        .padding(.bottom, Theme.Space.s8)

                    VStack(alignment: .leading, spacing: Theme.Space.s12) {
                        HStack(alignment: .firstTextBaseline) {
                            Text("\(model.batchRows.count) satır · \(model.batchJobTotal) etiket")
                                .font(Theme.Typo.caption)
                                .foregroundStyle(Theme.textSecondary)
                            Spacer()
                            Button("Listeyi temizle") { confirmClearList = true }
                                .buttonStyle(.plain)
                                .font(Theme.Typo.caption)
                                .foregroundStyle(model.batchListIsBlank ? Theme.textSecondary : Theme.danger)
                                .disabled(model.batchListIsBlank)
                        }

                        ForEach(model.batchRows) { row in
                            batchLine(row)
                        }
                        Button("Satır ekle") { model.addBatchRow() }
                            .buttonStyle(SecondaryButtonStyle())

                        if let row = model.selectedBatchRow {
                            productEditor(row)
                            dateEditor(row)
                        }
                        PrinterHint()
                    }
                    .padding(.horizontal, Theme.Space.s16)
                    .padding(.bottom, Theme.Space.s16)
                }
            }
            Rectangle().fill(Theme.divider).frame(height: 1)
            actionFooter
        }
        .frame(width: Theme.Metrics.rightColumnWidth)
        .frame(maxHeight: .infinity)
        .background(Theme.surface)
    }

    private var actionFooter: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s8) {
            if model.isPrinting {
                Button("İptal") { model.cancelPrint() }
                    .buttonStyle(SecondaryButtonStyle())
                if let progress = model.printProgress {
                    Text("\(progress.done)/\(progress.total)")
                        .font(Theme.Typo.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
            } else {
                Button("Bu satırı bas") { model.printBatch(onlySelected: true) }
                    .buttonStyle(AccentButtonStyle())
                    .disabled(!model.canPrint)
                Button("Tümünü bas") { model.printBatch(onlySelected: false) }
                    .buttonStyle(SecondaryButtonStyle())
                    .disabled(!model.canPrint || model.batchRows.isEmpty)
            }
            Text("Enter seçili satırı basar. Liste bu kuyrukta kalır. Seri numarası satırlar arasında ilerler.")
                .font(Theme.Typo.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, Theme.Space.s16)
        .padding(.vertical, Theme.Space.s12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface)
    }

    private func batchLine(_ row: BatchRow) -> some View {
        let on = model.batchRowID == row.id || (model.batchRowID == nil && model.batchRows.first?.id == row.id)
        return Button {
            model.batchRowID = row.id
            model.apply(row)
        } label: {
            HStack {
                Text(row.productName.isEmpty ? "Ürün seç" : row.productName)
                    .font(Theme.Typo.body)
                    .foregroundStyle(on ? Theme.selectedRowText : Theme.textPrimary)
                    .lineLimit(1)
                if !row.variation.isEmpty {
                    Text(row.variation)
                        .font(Theme.Typo.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                }
                Spacer()
                Text("×\(row.labelCount)")
                    .font(Theme.Typo.monoSmall)
                    .foregroundStyle(Theme.textSecondary)
                Text("\(row.offsetDays)g")
                    .font(Theme.Typo.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            .padding(.horizontal, Theme.Space.s10)
            .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.input).fill(on ? Theme.selectedRowFill : Theme.fieldFill))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func productEditor(_ row: BatchRow) -> some View {
        let productName = Binding<String>(
            get: { row.productName },
            set: { name in
                var next = row
                next.productName = name
                if let item = model.catalog.items.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
                    model.quickProductID = item.id
                    if !item.variationNames.contains(next.variation) { next.variation = item.variationNames.first ?? "" }
                }
                model.replaceBatchRow(next)
                model.apply(next)
            }
        )
        let variation = Binding<String>(
            get: { row.variation },
            set: { name in
                var next = row
                next.variation = name
                model.replaceBatchRow(next)
                model.apply(next)
            }
        )
        let variations = model.catalog.items.first { $0.name.caseInsensitiveCompare(row.productName) == .orderedSame }?.variationNames ?? []
        return VStack(alignment: .leading, spacing: Theme.Space.s8) {
            Text("Ürün").font(Theme.Typo.label).foregroundStyle(Theme.textSecondary)
            ComboBox(
                placeholder: "Ürün seç",
                text: productName,
                options: model.catalog.items.map(\.name),
                allowsCreate: true,
                onCreate: { model.addQuickProduct(name: $0) }
            )
            Text("Varyasyon").font(Theme.Typo.label).foregroundStyle(Theme.textSecondary)
            ComboBox(
                placeholder: "Varyasyon",
                text: variation,
                options: variations,
                allowsCreate: true,
                onCreate: { name in
                    if let id = model.quickProductID { model.catalog.addVariation(name, to: id); try? model.catalog.save() }
                }
            )
            VStack(alignment: .leading, spacing: Theme.Space.s6) {
                Text("Adet").font(Theme.Typo.label).foregroundStyle(Theme.textSecondary)
                HStack(spacing: Theme.Space.s8) {
                    Text("\(row.labelCount)")
                        .font(Theme.Typo.mono)
                        .foregroundStyle(Theme.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Stepper(value: Binding(
                        get: { row.count },
                        set: { value in
                            var next = row
                            next.count = value
                            model.replaceBatchRow(next)
                            model.labelCount = next.labelCount
                        }
                    ), in: 1...999) {
                        Text("Adet")
                    }
                    .labelsHidden()
                    .controlSize(.small)
                    Button { model.deleteBatchRow(row.id) } label: {
                        Image(systemName: "trash")
                            .foregroundStyle(Theme.textSecondary)
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Satırı sil")
                }
                .padding(.horizontal, Theme.Space.s12)
                .frame(maxWidth: .infinity, minHeight: 36)
                .background(RoundedRectangle(cornerRadius: Theme.Radius.input).fill(Theme.surface))
                .overlay(RoundedRectangle(cornerRadius: Theme.Radius.input).stroke(Theme.border, lineWidth: 1))
            }
        }
    }

    private func dateEditor(_ row: BatchRow) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s6) {
            Text("Tarih ofseti").font(Theme.Typo.label).foregroundStyle(Theme.textSecondary)
            HStack(spacing: Theme.Space.s6) {
                ForEach(QuickMemory.presetOffsets, id: \.self) { days in
                    let on = row.offsetDays == days
                    Button("\(days)") {
                        var next = row
                        next.offsetDays = days
                        model.replaceBatchRow(next)
                        model.quickOffsetDays = days
                    }
                    .buttonStyle(.plain)
                    .font(on ? Theme.Typo.bodySemibold : Theme.Typo.body)
                    .foregroundStyle(on ? Theme.onAccent : Theme.textPrimary)
                    .padding(.horizontal, Theme.Space.s10)
                    .frame(minHeight: 32)
                    .background(Capsule().fill(on ? Theme.accentFill : Theme.fieldFill))
                    .contentShape(Capsule())
                }
            }
            Text(model.quickDateText)
                .font(Theme.Typo.bodySemibold)
                .foregroundStyle(Theme.textPrimary)
        }
    }
}
