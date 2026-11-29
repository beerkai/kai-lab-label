import SwiftUI
import LabelCore

/// Ürün, varyasyon, barkod ve gramaj. CSV / JSON aynı ekrandan.
struct CatalogView: View {
    @EnvironmentObject private var model: EditorModel
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var selected: UUID?
    @State private var draftName = ""
    @State private var draftBarcode = ""
    @State private var draftGrams = ""

    private var visible: [ProductCatalog.Item] {
        model.catalog.search(query)
    }

    var body: some View {
        StudioSheet(maxWidth: 1080, fill: true) {
        VStack(spacing: 0) {
            HStack(spacing: Theme.Space.s12) {
                Text("Ürün kataloğu")
                    .font(Theme.Typo.panelTitle)
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Button("CSV içe") { model.importCatalog(csv: true) }
                Button("CSV dışa") { model.exportCatalog(csv: true) }
                Button("JSON içe") { model.importCatalog(csv: false) }
                Button("JSON dışa") { model.exportCatalog(csv: false) }
                Button("Kapat") { close() }
            }
            .buttonStyle(SecondaryButtonStyle())
            .padding(.horizontal, Theme.Space.s20)
            .padding(.vertical, Theme.Space.s12)
            .background(Theme.surface)

            Rectangle().fill(Theme.divider).frame(height: 1)

            HStack(spacing: 0) {
                list
                    .frame(width: 280)
                    .background(Theme.background)
                Rectangle().fill(Theme.divider).frame(width: 1)
                editor
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.surface)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear { selectFirst() }
        }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Ürünler")
                .font(Theme.Typo.sectionTitle)
                .foregroundStyle(Theme.textPrimary)
                .columnHeaderRow()
            TextField("Ara", text: $query)
                .textFieldStyle(.plain)
                .font(Theme.Typo.body)
                .foregroundStyle(Theme.textPrimary)
                .padding(Theme.Space.s10)
                .background(RoundedRectangle(cornerRadius: Theme.Radius.input).fill(Theme.fieldFill))
                .padding(.horizontal, Theme.Space.s16)
                .padding(.bottom, Theme.Space.s8)
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(visible) { item in
                        Button {
                            selected = item.id
                            loadDraft(item)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name)
                                    .font(Theme.Typo.bodySemibold)
                                    .foregroundStyle(selected == item.id ? Theme.selectedRowText : Theme.textPrimary)
                                    .lineLimit(1)
                                Text(item.variationNames.isEmpty ? "Varyasyon yok" : item.variationNames.joined(separator: ", "))
                                    .font(Theme.Typo.caption)
                                    .foregroundStyle(Theme.textSecondary)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, Theme.Space.s16)
                            .padding(.vertical, Theme.Space.s10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(selected == item.id ? Theme.selectedRowFill : Color.clear)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            Rectangle().fill(Theme.divider).frame(height: 1)
            Button {
                if let item = model.addCatalogProduct(name: "Yeni ürün") {
                    selected = item.id
                    loadDraft(item)
                }
            } label: {
                Label("Ürün ekle", systemImage: "plus")
                    .font(Theme.Typo.body)
                    .foregroundStyle(Theme.textPrimary)
                    .padding(.horizontal, Theme.Space.s16)
                    .frame(maxWidth: .infinity, minHeight: Theme.Metrics.touchTarget, alignment: .leading)
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private var editor: some View {
        if let id = selected, let item = model.catalog.item(id) {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.s16) {
                    Text("Ürün")
                        .font(Theme.Typo.sectionTitle)
                        .foregroundStyle(Theme.textPrimary)
                    field("Ad", text: $draftName, hint: "Ürün adı")
                    field("Barkod", text: $draftBarcode, hint: "Boş kalabilir")
                    field("Gramaj", text: $draftGrams, hint: "Boş kalabilir, ör. 850")
                    HStack(spacing: Theme.Space.s8) {
                        Button("Kaydet") { commit(id) }
                            .buttonStyle(AccentButtonStyle())
                        Button("Sil") {
                            model.deleteCatalogProduct(id)
                            selected = model.catalog.items.first?.id
                            if let selected, let next = model.catalog.item(selected) { loadDraft(next) }
                        }
                        .buttonStyle(SecondaryButtonStyle())
                        Spacer()
                    }
                    Text("Varyasyonlar")
                        .font(Theme.Typo.sectionTitle)
                        .foregroundStyle(Theme.textPrimary)
                    ForEach(item.variations) { variation in
                        VariationEditor(itemID: id, variation: variation)
                    }
                    Button("Varyasyon ekle") { model.addCatalogVariation(to: id) }
                        .buttonStyle(SecondaryButtonStyle())
                }
                .padding(Theme.Space.s20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            VStack(spacing: Theme.Space.s8) {
                Text("Ürün yok")
                    .font(Theme.Typo.sectionTitle)
                    .foregroundStyle(Theme.textPrimary)
                Text("Soldan ekle veya CSV ile içe aktar.")
                    .font(Theme.Typo.body)
                    .foregroundStyle(Theme.textSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func field(_ title: String, text: Binding<String>, hint: String) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s4) {
            Text(title)
                .font(Theme.Typo.label)
                .foregroundStyle(Theme.textSecondary)
            ZStack(alignment: .leading) {
                if text.wrappedValue.trimmingCharacters(in: .whitespaces).isEmpty {
                    Text(hint)
                        .font(Theme.Typo.input)
                        .foregroundStyle(Theme.textSecondary)
                        .padding(.horizontal, Theme.Space.s10)
                        .allowsHitTesting(false)
                }
                TextField("", text: text)
                    .textFieldStyle(.plain)
                    .font(Theme.Typo.input)
                    .foregroundStyle(Theme.textPrimary)
                    .padding(Theme.Space.s10)
            }
            .background(RoundedRectangle(cornerRadius: Theme.Radius.input).fill(Theme.fieldFill))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.input).stroke(Theme.border, lineWidth: 1))
        }
    }

    private func selectFirst() {
        if selected == nil { selected = visible.first?.id }
        if let selected, let item = model.catalog.item(selected) { loadDraft(item) }
    }

    private func loadDraft(_ item: ProductCatalog.Item) {
        draftName = item.name
        draftBarcode = item.barcode
        draftGrams = item.grams.map(ProductCatalog.gramsText) ?? ""
    }

    private func commit(_ id: UUID) {
        model.updateCatalogProduct(id, name: draftName, barcode: draftBarcode, grams: ProductCatalog.parseGrams(draftGrams))
    }

    private func close() {
        model.showCatalog = false
        if model.snapshotPage == .catalog { model.snapshotPage = nil }
        dismiss()
    }
}

private struct VariationEditor: View {
    @EnvironmentObject private var model: EditorModel
    let itemID: UUID
    let variation: ProductCatalog.Variation
    @State private var name = ""
    @State private var barcode = ""
    @State private var grams = ""

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s8) {
            HStack(spacing: Theme.Space.s8) {
                hintField("Ad", text: $name)
                hintField("barkod yok", text: $barcode)
                hintField("g", text: $grams)
                    .frame(width: 72)
                Button {
                    model.removeCatalogVariation(variation.name, from: itemID)
                } label: {
                    Image(systemName: "trash")
                        .foregroundStyle(Theme.textSecondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Varyasyonu sil")
            }
            .textFieldStyle(.plain)
            .font(Theme.Typo.body)
            .foregroundStyle(Theme.textPrimary)
        }
        .padding(Theme.Space.s10)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.input).fill(Theme.fieldFill))
        .onAppear {
            name = variation.name
            barcode = variation.barcode
            grams = variation.grams.map(ProductCatalog.gramsText) ?? ""
        }
        .onChange(of: name) { _, _ in commit() }
        .onChange(of: barcode) { _, _ in commit() }
        .onChange(of: grams) { _, _ in commit() }
    }

    private func hintField(_ hint: String, text: Binding<String>) -> some View {
        ZStack(alignment: .leading) {
            if text.wrappedValue.trimmingCharacters(in: .whitespaces).isEmpty {
                Text(hint)
                    .font(Theme.Typo.body)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .allowsHitTesting(false)
            }
            TextField("", text: text)
                .textFieldStyle(.plain)
                .font(Theme.Typo.body)
                .foregroundStyle(Theme.textPrimary)
        }
    }

    private func commit() {
        model.updateCatalogVariation(variation.id, in: itemID, name: name, barcode: barcode, grams: ProductCatalog.parseGrams(grams))
    }
}
