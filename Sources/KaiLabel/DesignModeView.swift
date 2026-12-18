import SwiftUI
import LabelCore

/// Tasarla modu: öğe listesi + tuval + denetçi. Eski baskı araç çubuğu yok
/// (adet, Yazdır, Konsol Bas modunda ve yazıcı popover'ında).
struct DesignModeView: View {
    @EnvironmentObject private var model: EditorModel

    var body: some View {
        HStack(spacing: 0) {
            ElementListView()
                .frame(width: Theme.Metrics.leftColumnWidth)
                .background(Theme.background)
            Rectangle().fill(Theme.divider).frame(width: 1)
            VStack(spacing: 0) {
                CanvasView()
                Rectangle().fill(Theme.divider).frame(height: 1)
                StatusBar()
            }
            Rectangle().fill(Theme.divider).frame(width: 1)
            InspectorPane()
                .frame(width: Theme.Metrics.rightColumnWidth)
                .background(Theme.surface)
        }
        .background(Theme.background)
        .onDeleteCommand { model.deleteSelected() }
    }
}

struct ElementListView: View {
    @EnvironmentObject private var model: EditorModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Katmanlar")
                .font(Theme.Typo.sectionTitle)
                .foregroundStyle(Theme.textPrimary)
                .columnHeaderRow()
                .padding(.bottom, Theme.Space.s8)

            List(selection: $model.selectedIDs) {
                ForEach(Array(model.document.elements.reversed())) { el in
                    layerRow(el)
                        .background(FlushListTop())
                        .tag(el.id)
                        .listRowInsets(EdgeInsets(top: Theme.Space.s4, leading: Theme.Space.s16, bottom: Theme.Space.s4, trailing: Theme.Space.s8))
                        .listRowBackground(model.selectedIDs.contains(el.id) ? Theme.selectedRowFill : Theme.background)
                }
                .onMove { from, to in model.moveLayersDisplay(from: from, to: to) }
            }
            .listStyle(.plain)
            .contentMargins(.top, 0, for: .scrollContent)
            .padding(.top, -Theme.Space.s20)
            .scrollContentBackground(.hidden)
            .background(Theme.background)

            Rectangle().fill(Theme.divider).frame(height: 1)
            HStack {
                Menu {
                    Button { model.add(.text) } label: { Label("Metin", systemImage: "textformat") }
                    Button { model.add(.barcode) } label: { Label("Barkod", systemImage: "barcode") }
                    Button { model.add(.qr) } label: { Label("QR Kod", systemImage: "qrcode") }
                    Button { model.addImage() } label: { Label("Görsel…", systemImage: "photo") }
                    Button { model.addCargoPDF() } label: { Label("Kargo etiketi…", systemImage: "shippingbox") }
                    Divider()
                    Button { model.add(.line) } label: { Label("Çizgi", systemImage: "line.diagonal") }
                    Button { model.addShape(.rectangle) } label: { Label("Dikdörtgen", systemImage: "rectangle") }
                    Button { model.addShape(.rounded) } label: { Label("Yuvarlatılmış kutu", systemImage: "rectangle.roundedtop") }
                    Button { model.addShape(.frame) } label: { Label("Çerçeve", systemImage: "square") }
                } label: {
                    Label("Ekle", systemImage: "plus")
                        .font(Theme.Typo.body)
                        .foregroundStyle(Theme.textPrimary)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()

                Spacer()

                Button { model.deleteSelected() } label: {
                    Image(systemName: "minus")
                        .foregroundStyle(model.selection == nil ? Theme.textSecondary : Theme.textPrimary)
                }
                .buttonStyle(.borderless)
                .disabled(model.selectedIDs.isEmpty && model.selection == nil)
                .accessibilityLabel("Seçili öğeyi sil")
            }
            .padding(.horizontal, Theme.Space.s16)
            .padding(.vertical, Theme.Space.s8)
            .background(Theme.background)
        }
        .background(Theme.background)
    }

    private func layerRow(_ el: LabelElement) -> some View {
        let selected = model.selectedIDs.contains(el.id)
        return HStack(spacing: Theme.Space.s6) {
            Image(systemName: el.content.kind.symbol)
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 16)
            if let i = model.document.elements.firstIndex(where: { $0.id == el.id }) {
                TextField("Ad", text: $model.document.elements[i].name)
                    .textFieldStyle(.plain)
                    .font(Theme.Typo.body)
                    .foregroundStyle(selected ? Theme.selectedRowText : Theme.textPrimary)
            }
            Button { model.toggleHidden(el.id) } label: {
                Image(systemName: el.isHidden ? "eye.slash" : "eye")
                    .foregroundStyle(Theme.textSecondary)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(el.isHidden ? "Göster" : "Gizle")
            if el.groupID != nil {
                Image(systemName: "square.on.square")
                    .font(Theme.Typo.caption)
                    .foregroundStyle(Theme.accent)
                    .accessibilityLabel("Grupta")
            }
            Button { model.toggleLocked(el.id) } label: {
                Image(systemName: el.isLocked ? "lock.fill" : "lock.open")
                    .foregroundStyle(el.isLocked ? Theme.accent : Theme.textSecondary)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(el.isLocked ? "Kilidi aç" : "Kilitle")
        }
        .opacity(el.isHidden ? 0.45 : 1)
        .contextMenu {
            Button("Çoğalt") { model.selectOnly(el.id); model.duplicateSelected() }
            Button("Grupla") { model.groupSelection() }
            Button("Grubu çöz") { model.ungroupSelection() }
            Button("Sil", role: .destructive) { model.selectOnly(el.id); model.deleteSelected() }
        }
    }
}

struct AlignToolbar: View {
    @EnvironmentObject private var model: EditorModel

    var body: some View {
        HStack(spacing: Theme.Space.s4) {
            Text("Hizala")
                .font(Theme.Typo.caption)
                .foregroundStyle(Theme.textSecondary)
            align("align.horizontal.left", .left, "Sola", "⌘⌥←")
            align("align.horizontal.center", .centerX, "Orta", "⌘⌥H")
            align("align.horizontal.right", .right, "Sağa", "⌘⌥→")
            Rectangle().fill(Theme.divider).frame(width: 1, height: 28).padding(.horizontal, Theme.Space.s4)
            align("align.vertical.top", .top, "Üst", "⌘⌥↑")
            align("align.vertical.center", .centerY, "Orta", "⌘⌥V")
            align("align.vertical.bottom", .bottom, "Alt", "⌘⌥↓")
            if model.selectedIDs.count > 1 {
                Toggle("Etikete göre", isOn: $model.alignToLabel)
                    .toggleStyle(.checkbox)
                    .font(Theme.Typo.caption)
                    .foregroundStyle(Theme.textPrimary)
                    .help("Kapalıyken seçimin kutusuna hizalar. Tek öğe her zaman etikete hizalanır.")
                    .fixedSize()
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Theme.Space.s16)
        .padding(.vertical, Theme.Space.s8)
        .background(Theme.surface)
    }

    private func align(_ symbol: String, _ axis: AlignAxis, _ label: String, _ shortcut: String) -> some View {
        let enabled = !model.selectedIDs.isEmpty || model.selection != nil
        return Button { model.align(axis) } label: {
            VStack(spacing: 1) {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .semibold))
                Text(label)
                    .font(Theme.Typo.caption)
                    .lineLimit(1)
            }
            .foregroundStyle(enabled ? Theme.textPrimary : Theme.textSecondary)
            .frame(width: 48, height: 40)
            .background(RoundedRectangle(cornerRadius: 8).fill(enabled ? Theme.fieldFill : Theme.background))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.border, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
        .help("\(label) (\(shortcut))")
    }
}

struct StatusBar: View {
    @EnvironmentObject private var model: EditorModel

    var body: some View {
        HStack(spacing: Theme.Space.s12) {
            let doc = model.document
            Text("\(fmt(doc.widthMM))×\(fmt(doc.heightMM)) mm · \(doc.widthDots)×\(doc.heightDots) dot · gap \(fmt(doc.gapMM)) mm · \(doc.dpi) dpi")
                .font(Theme.Typo.monoSmall)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .layoutPriority(1)
            Toggle(isOn: $model.showMonoPreview) {
                Text("Baskı önizleme")
                    .font(Theme.Typo.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }
            .toggleStyle(.checkbox)
            .fixedSize()
            .help("Açık: yazıcıya gidecek 1-bit görüntü.")
            if let err = model.renderError {
                Label(err, systemImage: "exclamationmark.triangle.fill")
                    .font(Theme.Typo.caption)
                    .foregroundStyle(Theme.warning)
                    .lineLimit(1)
                    .help(err)
            }
            Spacer(minLength: Theme.Space.s8)
            if model.isPrinting { ProgressView().controlSize(.small) }
            Text(model.status)
                .font(Theme.Typo.caption)
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .layoutPriority(0)
                .help(model.status)
        }
        .padding(.horizontal, Theme.Space.s16)
        .padding(.vertical, Theme.Space.s8)
        .background(Theme.background)
    }
}

func fmt(_ v: Double) -> String {
    v.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(v)) : String(format: "%.1f", v)
}

/// Liste stilinin başlık altına eklediği üst iç boşluğu sıfırlar.
private struct FlushListTop: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { Probe() }
    func updateNSView(_ nsView: NSView, context: Context) { (nsView as? Probe)?.apply() }

    final class Probe: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            apply()
        }

        override func layout() {
            super.layout()
            apply()
        }

        func apply() {
            guard let scroll = enclosingScrollView else { return }
            scroll.automaticallyAdjustsContentInsets = false
            if scroll.contentInsets.top != 0 {
                var insets = scroll.contentInsets
                insets.top = 0
                scroll.contentInsets = insets
            }
            if scroll.contentView.contentInsets.top != 0 {
                var clip = scroll.contentView.contentInsets
                clip.top = 0
                scroll.contentView.contentInsets = clip
            }
        }
    }
}
