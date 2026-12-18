import SwiftUI
import AppKit
import LabelCore
import LabelRender

struct InspectorPane: View {
    @EnvironmentObject private var model: EditorModel

    enum Tab: String, CaseIterable, Hashable {
        case element = "Öğe", data = "Alanlar", label = "Etiket"
    }

    private var tab: Binding<Tab> {
        Binding(
            get: { Tab(rawValue: model.inspectorTab) ?? .element },
            set: { model.inspectorTab = $0.rawValue }
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            PillPicker(items: Tab.allCases, selection: tab, title: \.rawValue)
                .columnHeaderRow()
                .padding(.bottom, Theme.Space.s8)
            Rectangle().fill(Theme.dividerSoft).frame(height: 1)

            Group {
                switch tab.wrappedValue {
                case .element:
                    if let i = model.selectedIndex {
                        VStack(spacing: 0) {
                            AlignToolbar()
                            ElementInspector(element: $model.document.elements[i])
                                .id(model.document.elements[i].id)
                        }
                    } else {
                        VStack(spacing: 0) {
                            VStack(alignment: .leading, spacing: Theme.Space.s8) {
                                Text("Öğe seçilmedi")
                                    .font(Theme.Typo.bodySemibold)
                                    .foregroundStyle(Theme.textPrimary)
                                Text("Tuvalden veya listeden bir öğe seç. Ölçü ve boşluk aşağıda.")
                                    .font(Theme.Typo.caption)
                                    .foregroundStyle(Theme.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, Theme.Space.s16)
                            .padding(.top, Theme.Space.s12)
                            LabelSetupForm()
                        }
                    }
                case .label:
                    LabelSetupForm()
                case .data:
                    DataForm()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.surface)
        .onChange(of: model.selection) { _, id in
            if id != nil { model.inspectorTab = Tab.element.rawValue }
        }
    }
}

// MARK: - Öğe

struct ElementInspector: View {
    @EnvironmentObject private var model: EditorModel
    @Binding var element: LabelElement

    var body: some View {
        Form {
            Section {
                TextField("Ad", text: $element.name)
            }

            Section("Konum ve boyut") {
                Grid(horizontalSpacing: Theme.Space.s8, verticalSpacing: Theme.Space.s6) {
                    GridRow {
                        compactMM("X", $element.frame.x)
                        compactMM("Y", $element.frame.y)
                    }
                    GridRow {
                        compactMM("G", $element.frame.width)
                        compactMM("Yük", $element.frame.height)
                    }
                }
                Picker("Döndür", selection: $element.rotation) {
                    ForEach(Rotation.allCases, id: \.self) { Text("\($0.rawValue)°").tag($0) }
                }
            }

            contentSection
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(Theme.surface)
    }

    private func compactMM(_ title: String, _ value: Binding<Double>) -> some View {
        HStack(spacing: 4) {
            Text(title)
                .font(Theme.Typo.caption)
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 22, alignment: .leading)
            TextField("", value: value, format: .number.precision(.fractionLength(0...2)))
                .textFieldStyle(.roundedBorder)
                .multilineTextAlignment(.trailing)
            Text("mm")
                .font(Theme.Typo.caption)
                .foregroundStyle(Theme.textSecondary)
        }
    }

    @ViewBuilder
    private var contentSection: some View {
        switch element.content {
        case .text(let t):
            TextInspector(content: Binding(get: { t }, set: { element.content = .text($0) }))
        case .barcode(let b):
            BarcodeInspector(content: Binding(get: { b }, set: { element.content = .barcode($0) }))
        case .qr(let q):
            QRInspector(content: Binding(get: { q }, set: { element.content = .qr($0) }))
        case .image(let img):
            Section("Görsel") {
                Text(img.data.isEmpty ? "Dosya yok" : "\(max(1, img.data.count / 1024)) KB")
                    .font(Theme.Typo.caption)
                    .foregroundStyle(Theme.textSecondary)
                Text("PNG, SVG veya PDF. Önizleme 1-bit.")
                    .font(Theme.Typo.caption)
                    .foregroundStyle(Theme.textSecondary)
                if ImageKind.isPDF(img.data) || img.cropToContent || img.fitMarginMM > 0 || img.effectivePDFRotation != 0 {
                    cargoControls(img)
                }
                PillPicker(items: ImageTone.allCases, selection: Binding(
                    get: { img.tone },
                    set: { var copy = img; copy.tone = $0; element.content = .image(copy) }
                ), title: \.title)
                HStack {
                    Text("Eşik")
                    Slider(value: Binding(
                        get: { Double(img.threshold) },
                        set: { var copy = img; copy.threshold = Int($0); element.content = .image(copy) }
                    ), in: 40...220)
                    Text("\(img.threshold)").font(Theme.Typo.monoSmall).frame(width: 32)
                }
                Button("Dosyayı değiştir…") { model.addImage() }
            }
        case .line(let l):
            Section("Çizgi") {
                MMField("Kalınlık", value: Binding(get: { l.thicknessMM }, set: { element.content = .line(LineContent(thicknessMM: $0)) }))
            }
        case .rect(let r):
            Section(r.style.title) {
                PillPicker(items: RectStyle.allCases, selection: Binding(
                    get: { r.style },
                    set: { element.content = .rect(RectContent(thicknessMM: r.thicknessMM, filled: r.filled, cornerRadiusMM: r.cornerRadiusMM, style: $0)) }
                ), title: \.title)
                MMField("Kalınlık", value: Binding(
                    get: { r.thicknessMM },
                    set: { element.content = .rect(RectContent(thicknessMM: $0, filled: r.filled, cornerRadiusMM: r.cornerRadiusMM, style: r.style)) }
                ))
                if r.style == .rounded || r.style == .frame {
                    MMField("Köşe", value: Binding(
                        get: { r.cornerRadiusMM },
                        set: { element.content = .rect(RectContent(thicknessMM: r.thicknessMM, filled: r.filled, cornerRadiusMM: $0, style: r.style)) }
                    ))
                }
                if r.style != .frame {
                    Toggle("Dolu", isOn: Binding(
                        get: { r.filled },
                        set: { element.content = .rect(RectContent(thicknessMM: r.thicknessMM, filled: $0, cornerRadiusMM: r.cornerRadiusMM, style: r.style)) }
                    ))
                }
            }
        }
    }
}

extension ElementInspector {
    @ViewBuilder
    fileprivate func cargoControls(_ img: ImageContent) -> some View {
        let pages = ImageKind.isPDF(img.data) ? PDFPages.pageCount(img.data) : 1
        if let info = PDFPages.info(img.data, page: min(img.pageIndex, max(0, pages - 1))) {
            Text(String(format: "Sayfa %.0f × %.0f mm", info.displayWidthMM.rounded(), info.displayHeightMM.rounded()))
                .font(Theme.Typo.caption)
                .foregroundStyle(Theme.textSecondary)
        }
        HStack(spacing: Theme.Space.s6) {
            Button("90° sola") { turnCargo(img, by: 270) }
            Button("90° sağa") { turnCargo(img, by: 90) }
            Button("180°") { turnCargo(img, by: 180) }
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        if pages > 1 {
            Stepper(value: Binding(
                get: { img.pageIndex },
                set: { var copy = img; copy.pageIndex = $0; element.content = .image(copy) }
            ), in: 0...(pages - 1)) {
                Text("Sayfa \(min(img.pageIndex, pages - 1) + 1) / \(pages)")
            }
            Toggle("Her sayfa bir etiket", isOn: Binding(
                get: { img.printAllPages },
                set: { var copy = img; copy.printAllPages = $0; element.content = .image(copy) }
            ))
        }
        Toggle("İçeriğe kırp", isOn: Binding(
            get: { img.cropToContent },
            set: { var copy = img; copy.cropToContent = $0; element.content = .image(copy) }
        ))
        HStack {
            Text("Kenar boşluğu")
            Spacer()
            TextField("", value: Binding(
                get: { img.fitMarginMM },
                set: { var copy = img; copy.fitMarginMM = max(0, $0); element.content = .image(copy) }
            ), format: .number.precision(.fractionLength(0...1)))
            .frame(width: 48)
            .multilineTextAlignment(.trailing)
            Text("mm")
                .font(Theme.Typo.caption)
                .foregroundStyle(Theme.textSecondary)
        }
        Text("Beyaz kenarı atar, 100×150'ye sığdırır. Gerekirse 90° sola çevir.")
            .font(Theme.Typo.caption)
            .foregroundStyle(Theme.textSecondary)
    }

    private func turnCargo(_ img: ImageContent, by delta: Int) {
        var copy = img
        copy.turnPDF(by: delta)
        element.content = .image(copy)
    }
}

struct TextInspector: View {
    @Binding var content: TextContent
    private let fonts = ["Helvetica", "Helvetica Neue", "Arial", "Avenir Next", "Futura", "Menlo", "Courier New", "Georgia", "Times New Roman"]

    var body: some View {
        Section("Metin") {
            TextField("İçerik", text: $content.text, axis: .vertical)
                .lineLimit(2...8)
            Text("Değişken ekle")
                .font(Theme.Typo.caption)
                .foregroundStyle(Theme.textSecondary)
            variableChips
            Picker("Font", selection: $content.fontName) {
                ForEach(fonts + (fonts.contains(content.fontName) ? [] : [content.fontName]), id: \.self) { Text($0).tag($0) }
            }
            HStack {
                Text("Boyut")
                Spacer()
                TextField("", value: $content.sizePt, format: .number)
                    .frame(width: 60)
                    .multilineTextAlignment(.trailing)
                Text("pt").foregroundStyle(Theme.textSecondary)
                Stepper("", value: $content.sizePt, in: 4...200, step: 1).labelsHidden()
            }
            Toggle("Kalın", isOn: $content.bold)
            Toggle("Satır kaydır", isOn: $content.wraps)
            Toggle("Kutuya sığdır", isOn: $content.shrinkToFit)
            if content.shrinkToFit {
                HStack {
                    Text("En küçük")
                    Spacer()
                    TextField("", value: $content.minSizePt, format: .number)
                        .frame(width: 60)
                        .multilineTextAlignment(.trailing)
                    Text("pt").foregroundStyle(Theme.textSecondary)
                }
            }
            HStack {
                Text("Hizalama")
                Spacer()
                alignmentButton("text.alignleft", .left, "Sola hizala")
                alignmentButton("text.aligncenter", .center, "Ortala")
                alignmentButton("text.alignright", .right, "Sağa hizala")
            }
        }
    }

    private var variableChips: some View {
        let tokens = ["{{urun}}", "{{var}}", "{{seri:0000}}", "{{tarih}}", "{{tarih+730}}"]
        return FlowLayout(spacing: Theme.Space.s6) {
            ForEach(tokens, id: \.self) { token in
                Button {
                    if content.text.isEmpty { content.text = token }
                    else { content.text += " " + token }
                } label: {
                    Text(token)
                        .font(Theme.Typo.monoSmall)
                        .foregroundStyle(Theme.selectedRowText)
                        .lineLimit(1)
                        .padding(.horizontal, Theme.Space.s8)
                        .frame(minHeight: 26)
                        .background(Capsule().fill(Theme.selectedRowFill))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(token) ekle")
            }
        }
    }

    private func alignmentButton(_ symbol: String, _ alignment: LabelTextAlignment, _ label: String) -> some View {
        let on = content.alignment == alignment
        return Button {
            content.alignment = alignment
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(on ? Theme.selectedRowText : Theme.textPrimary)
                .frame(width: 32, height: 28)
                .background(RoundedRectangle(cornerRadius: 8).fill(on ? Theme.selectedRowFill : Theme.fieldFill))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct BarcodeInspector: View {
    @Binding var content: BarcodeContent

    var body: some View {
        Section("Barkod") {
            Picker("Tür", selection: $content.symbology) {
                Text("Code 128").tag(BarcodeSymbology.code128)
                Text("EAN-13").tag(BarcodeSymbology.ean13)
            }
            TextField("Değer", text: $content.value)
            Stepper(value: $content.moduleDots, in: 0...10) {
                Text(content.moduleDots == 0 ? "Çubuk: otomatik" : "Çubuk: \(content.moduleDots) dot")
            }
            Toggle("Altında metin", isOn: $content.showText)
            if content.showText {
                Stepper(value: $content.textSizePt, in: 5...24, step: 1) {
                    Text("Metin: \(Int(content.textSizePt)) pt")
                }
            }
        }
    }
}

struct QRInspector: View {
    @Binding var content: QRContent

    var body: some View {
        Section("QR Kod") {
            TextField("İçerik", text: $content.value, axis: .vertical)
                .lineLimit(1...4)
            Stepper(value: $content.moduleDots, in: 0...20) {
                Text(content.moduleDots == 0 ? "Modül: otomatik" : "Modül: \(content.moduleDots) dot")
            }
            Text("Hata düzeltme")
                .font(Theme.Typo.caption)
                .foregroundStyle(Theme.textSecondary)
            PillPicker(items: QRCorrection.allCases, selection: $content.correction, title: \.rawValue)
                .accessibilityLabel("Hata düzeltme")
        }
    }
}

// MARK: - Etiket ayarları

struct LabelSetupForm: View {
    @EnvironmentObject private var model: EditorModel

    var body: some View {
        Form {
            Section("Etiket") {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Baskı türü")
                        .font(Theme.Typo.label)
                    Picker("Baskı türü", selection: $model.document.printSettings.media) {
                        ForEach(PrintMedia.allCases, id: \.self) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    Text("PPLA: değişince bir kez gönderilir.")
                        .font(Theme.Typo.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Baskı türü")
                TextField("Ad", text: $model.document.name)
                Text(LabelSizePreset.matching(widthMM: model.document.widthMM, heightMM: model.document.heightMM)?.name ?? "Özel ölçü")
                    .font(Theme.Typo.bodySemibold)
                    .foregroundStyle(Theme.textPrimary)
                if LabelSizePreset.shipping(widthMM: model.document.widthMM, heightMM: model.document.heightMM) {
                    Text("Kargo PDF veya görselini bırak. Kırpılır, gerekirse 90° sola döner, 100×150'ye sığar.")
                        .font(Theme.Typo.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
                FlowLayout(spacing: Theme.Space.s6) {
                    ForEach(LabelSizePreset.all) { preset in
                        let on = LabelSizePreset.matching(widthMM: model.document.widthMM, heightMM: model.document.heightMM)?.id == preset.id
                        Button(preset.name) { model.document.apply(preset) }
                            .buttonStyle(.plain)
                            .font(Theme.Typo.caption)
                            .foregroundStyle(on ? Theme.selectedRowText : Theme.textPrimary)
                            .lineLimit(1)
                            .padding(.horizontal, Theme.Space.s8)
                            .frame(minHeight: 28)
                            .background(Capsule().fill(on ? Theme.selectedRowFill : Theme.fieldFill))
                            .contentShape(Capsule())
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                MMField("Genişlik", value: $model.document.widthMM)
                MMField("Yükseklik", value: $model.document.heightMM)
                MMField("Boşluk", value: $model.document.gapMM)
                Text("\(model.document.widthDots) × \(model.document.heightDots) dot · boşluk \(model.document.gapDots) dot · \(model.document.dpi) dpi")
                    .font(Theme.Typo.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(2)
                if model.document.widthDots > 832 {
                    Text("Genişlik 104 mm'yi aşıyor; kafa bu kısmı basmaz.")
                        .font(Theme.Typo.caption)
                        .foregroundStyle(Theme.warning)
                }
            }

            Section("Baskı") {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Koyuluk: \(model.document.printSettings.density)")
                        .font(Theme.Typo.label)
                    Slider(value: Binding(
                        get: { Double(model.document.printSettings.density) },
                        set: { model.document.printSettings.density = Int($0.rounded()) }
                    ), in: 0...15, step: 1)
                }
                Stepper(value: $model.document.printSettings.speed, in: 1...6) {
                    Text("Hız: \(model.document.printSettings.speed) ips")
                }
                Stepper(value: $model.document.printSettings.copies, in: 1...99) {
                    Text("Kopya: \(model.document.printSettings.copies)")
                }
                Toggle(isOn: $model.document.printSettings.topFirst) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Üstten bas")
                        Text("Açıkken baskı etiketin üst kenarından başlar.")
                            .font(Theme.Typo.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .toggleStyle(.checkbox)
            }

            Section {
                DisclosureGroup("Gelişmiş") {
                Toggle("Satır sonu CRLF", isOn: $model.document.printSettings.useCRLF)
                Toggle("GW: 0 biti = siyah", isOn: $model.document.printSettings.gwZeroIsBlack)
                Text("Baskı negatif (siyah zemin) çıkarsa GW ayarını değiştir.")
                    .font(Theme.Typo.caption).foregroundStyle(Theme.textSecondary)
                Button("PPLB çıktısını .prn olarak kaydet…") { model.exportPRN() }
                MMField("X kaydır", value: $model.document.printSettings.offsetXmm)
                MMField("Y kaydır", value: $model.document.printSettings.offsetYmm)
                HStack {
                    Text("Eşik")
                    Slider(value: Binding(
                        get: { Double(model.document.printSettings.threshold) },
                        set: { model.document.printSettings.threshold = Int($0) }
                    ), in: 40...220)
                    Text("\(model.document.printSettings.threshold)").monospacedDigit().frame(width: 32)
                }
                Text("Kalibrasyon ve yazıcı dili. Günlük baskıda gerekmez.")
                    .font(Theme.Typo.caption)
                    .foregroundStyle(Theme.textSecondary)
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(Theme.surface)
    }
}

// MARK: - Alanlar (Bas ekranı formu)

/// Tasarla › Alanlar: şablonun `TemplateField`'ları. Sürükleyerek sıralanır = Bas ekranındaki form sırası.
/// Belgedeki `{{değişken}}`'ler için alan otomatik önerilir.
struct DataForm: View {
    @EnvironmentObject private var model: EditorModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            placeholderPicker
            suggestionBanner
            if !model.document.invalidDateTokens.isEmpty {
                Text("Geçersiz tarih ifadesi olduğu gibi kalır: \(model.document.invalidDateTokens.joined(separator: " "))")
                    .font(Theme.Typo.caption)
                    .foregroundStyle(Theme.warning)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Theme.Space.s12)
            }

            if model.document.fields.isEmpty {
                VStack(spacing: Theme.Space.s8) {
                    Text("Henüz alan yok")
                        .font(Theme.Typo.bodySemibold)
                        .foregroundStyle(Theme.textPrimary)
                    Text("Metin, barkod veya QR içine {{isim}} yaz; burada alan olarak önerilir.")
                        .font(Theme.Typo.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                }
                .padding(Theme.Space.s20)
                .frame(maxWidth: .infinity)
            }

            List {
                ForEach($model.document.fields) { $field in
                    FieldEditorRow(
                        field: $field,
                        unused: model.document.unusedFieldIDs.contains(field.id),
                        onDelete: { model.document.fields.removeAll { $0.id == field.id } }
                    )
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: Theme.Space.s4, leading: Theme.Space.s16, bottom: Theme.Space.s4, trailing: Theme.Space.s16))
                }
                .onMove { from, to in model.document.fields.move(fromOffsets: from, toOffset: to) }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)

            if model.document.usesCounter {
                Rectangle().fill(Theme.dividerSoft).frame(height: 1)
                HStack {
                    Text("Seri başlangıcı (önizleme)").font(Theme.Typo.label).foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Stepper(value: $model.counterStart, in: 0...9_999_999) {
                        Text("\(model.counterStart)").font(Theme.Typo.monoSmall)
                    }
                }
                .padding(Theme.Space.s12)
            }
        }
    }

    private var placeholderPicker: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s8) {
            Text("Yer tutucular")
                .font(Theme.Typo.caption)
                .foregroundStyle(Theme.textSecondary)
            FlowLayout(spacing: Theme.Space.s6) {
                ForEach(PlaceholderCatalog.tokens) { token in
                    Button {
                        model.insertPlaceholder(token.name)
                    } label: {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(token.snippet)
                                .font(Theme.Typo.monoSmall)
                                .foregroundStyle(Theme.selectedRowText)
                            Text(token.detail)
                                .font(Theme.Typo.caption)
                                .foregroundStyle(Theme.textSecondary)
                                .lineLimit(2)
                        }
                        .padding(.horizontal, Theme.Space.s8)
                        .padding(.vertical, Theme.Space.s6)
                        .background(RoundedRectangle(cornerRadius: Theme.Radius.input).fill(Theme.selectedRowFill))
                    }
                    .buttonStyle(.plain)
                    .help(token.detail)
                    .accessibilityLabel("\(token.title): \(token.detail)")
                }
            }
        }
        .padding(Theme.Space.s12)
    }

    @ViewBuilder
    private var suggestionBanner: some View {
        let suggestions = model.document.suggestedFields
        if !suggestions.isEmpty {
            VStack(alignment: .leading, spacing: Theme.Space.s8) {
                Text("Önerilen alanlar")
                    .font(Theme.Typo.caption)
                    .foregroundStyle(Theme.textSecondary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Theme.Space.s6) {
                        ForEach(suggestions) { s in
                            HStack(spacing: 4) {
                                Text(s.id)
                                    .font(Theme.Typo.monoSmall)
                                    .foregroundStyle(Theme.selectedRowText)
                                Button("Ekle") {
                                    model.document.fields.append(s)
                                }
                                .buttonStyle(.plain)
                                .font(Theme.Typo.caption)
                                .foregroundStyle(Theme.accent)
                            }
                            .padding(.horizontal, Theme.Space.s8)
                            .frame(minHeight: 28)
                            .background(Capsule().fill(Theme.selectedRowFill))
                        }
                    }
                }
            }
            .padding(Theme.Space.s12)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.card).fill(Theme.infoCardFill))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card).stroke(Theme.infoCardBorder, lineWidth: 1))
            .padding(Theme.Space.s16)
        }
    }
}

/// Tek alan: etiket, tür, varsayılan, seçenekler, hatırla, zorunlu.
struct FieldEditorRow: View {
    @Binding var field: TemplateField
    let unused: Bool
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s8) {
            HStack(spacing: Theme.Space.s8) {
                Image(systemName: "line.3.horizontal")
                    .foregroundStyle(Theme.textSecondary)
                    .accessibilityHidden(true)
                Text("{{\(field.id)}}")
                    .font(Theme.Typo.monoSmall)
                    .foregroundStyle(Theme.selectedRowText)
                if unused {
                    Text("kullanılmıyor")
                        .font(Theme.Typo.caption)
                        .foregroundStyle(Theme.warning)
                }
                Spacer()
                Button(role: .destructive, action: onDelete) {
                    Image(systemName: "trash").foregroundStyle(Theme.textSecondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(field.label) alanını sil")
            }

            TextField("Formda görünen ad", text: $field.label)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel("Alan adı")

            kindPicker

            if field.kind == .choice {
                OptionChipField(options: $field.options, defaultValue: $field.defaultValue)
            } else {
                TextField(field.kind == .date ? "Varsayılan (boş = bugün)" : "Varsayılan değer", text: $field.defaultValue)
                    .textFieldStyle(.roundedBorder)
            }

            HStack(alignment: .top, spacing: Theme.Space.s12) {
                flagToggle("Hatırla", "Son değer kalsın", $field.remember)
                flagToggle("Zorunlu", "Boşsa basılmaz", $field.isRequired)
            }
        }
        .padding(Theme.Space.s12)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.card).fill(Theme.surface))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card).stroke(Theme.divider, lineWidth: 1))
    }

    private var kindPicker: some View {
        let kinds: [(TemplateField.Kind, String, String)] = [
            (.text, "Metin", "textformat"),
            (.number, "Sayı", "number"),
            (.date, "Tarih", "calendar"),
            (.choice, "Seçim", "checklist")
        ]
        return HStack(spacing: Theme.Space.s6) {
            ForEach(kinds, id: \.0) { kind, title, symbol in
                let on = field.kind == kind
                Button {
                    field.kind = kind
                } label: {
                    VStack(spacing: 2) {
                        Image(systemName: symbol)
                        Text(title).font(Theme.Typo.caption)
                    }
                    .foregroundStyle(on ? Theme.selectedRowText : Theme.textPrimary)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(RoundedRectangle(cornerRadius: 8).fill(on ? Theme.selectedRowFill : Theme.fieldFill))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(title)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    private func flagToggle(_ title: String, _ caption: String, _ value: Binding<Bool>) -> some View {
        Toggle(isOn: value) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(Theme.Typo.label)
                Text(caption).font(Theme.Typo.caption).foregroundStyle(Theme.textSecondary)
            }
        }
        .toggleStyle(.switch)
        .controlSize(.small)
    }
}

/// Seçim seçenekleri. Virgül veya Enter bir kutucuk açar. Dizi hâlâ `[String]`.
struct OptionChipField: View {
    @Binding var options: [String]
    @Binding var defaultValue: String
    @State private var draft = ""
    @State private var editing: Int?
    @State private var editText = ""
    @State private var dragging: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s6) {
            Text("Seçenekler")
                .font(Theme.Typo.caption)
                .foregroundStyle(Theme.textSecondary)
            chipWrap
            TextField("Yaz, virgül veya Enter", text: $draft)
                .textFieldStyle(.roundedBorder)
                .onSubmit { commit(draft) }
                .onChange(of: draft) { _, value in
                    if value.contains(",") || value.contains("\n") {
                        commit(value)
                    }
                }
            if !options.isEmpty {
                Text("Varsayılan")
                    .font(Theme.Typo.caption)
                    .foregroundStyle(Theme.textSecondary)
                ComboBox(placeholder: "Varsayılan", text: $defaultValue, options: options, allowsCreate: false)
            }
        }
    }

    private var chipWrap: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s6) {
            ForEach(Array(options.enumerated()), id: \.offset) { index, option in
                chip(index, option)
            }
        }
    }

    private func chip(_ index: Int, _ option: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 10))
                .foregroundStyle(Theme.textSecondary)
            if editing == index {
                TextField("Seçenek", text: $editText, onCommit: { finishEdit(index) })
                    .textFieldStyle(.plain)
                    .font(Theme.Typo.caption)
                    .frame(minWidth: 80)
            } else {
                Text(option)
                    .font(Theme.Typo.caption)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .onTapGesture(count: 2) {
                        editing = index
                        editText = option
                    }
            }
            Button {
                options.remove(at: index)
                if defaultValue == option { defaultValue = options.first ?? "" }
                if editing == index { editing = nil }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Theme.textSecondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(option) sil")
        }
        .padding(.horizontal, Theme.Space.s8)
        .frame(minHeight: 28)
        .background(Capsule().fill(Theme.fieldFill))
        .overlay(Capsule().stroke(Theme.border, lineWidth: 1))
        .onDrag {
            dragging = index
            return NSItemProvider(object: "\(index)" as NSString)
        }
        .onDrop(of: [.text], isTargeted: nil) { _ in
            guard let from = dragging, from != index else { return false }
            let item = options.remove(at: from)
            let dest = from < index ? index - 1 : index
            options.insert(item, at: dest)
            dragging = nil
            return true
        }
    }

    private func commit(_ raw: String) {
        let parts = raw.split(whereSeparator: { $0 == "," || $0 == "\n" }).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        for part in parts where !part.isEmpty {
            if options.contains(where: { $0.caseInsensitiveCompare(part) == .orderedSame }) { continue }
            options.append(part)
            if defaultValue.isEmpty { defaultValue = part }
        }
        draft = ""
    }

    private func finishEdit(_ index: Int) {
        let trimmed = editText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard options.indices.contains(index) else { editing = nil; return }
        if trimmed.isEmpty {
            let old = options[index]
            options.remove(at: index)
            if defaultValue == old { defaultValue = options.first ?? "" }
        } else if options.enumerated().contains(where: { $0.offset != index && $0.element.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            // aynı isim varsa eski metin kalsın
        } else {
            let old = options[index]
            options[index] = trimmed
            if defaultValue == old { defaultValue = trimmed }
        }
        editing = nil
    }
}

// MARK: - Yardımcılar

struct MMField: View {
    let title: String
    @Binding var value: Double
    var dpi: Int? = nil

    init(_ title: String, value: Binding<Double>, dpi: Int? = nil) {
        self.title = title
        self._value = value
        self.dpi = dpi
    }

    var body: some View {
        HStack(spacing: Theme.Space.s6) {
            Text(title)
                .lineLimit(1)
            Spacer(minLength: Theme.Space.s4)
            TextField("", value: $value, format: .number.precision(.fractionLength(0...2)))
                .frame(width: 64)
                .multilineTextAlignment(.trailing)
            Text("mm").foregroundStyle(Theme.textSecondary)
            if let dpi {
                Text("\(Units.dots(value, dpi: dpi)) dot")
                    .font(Theme.Typo.monoSmall)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .frame(minWidth: 52, alignment: .trailing)
            }
        }
    }
}
