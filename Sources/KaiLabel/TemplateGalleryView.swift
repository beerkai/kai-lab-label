import SwiftUI
import LabelCore

/// Bas modu sol sütun: şablon kartları, arama, sağ tık menüsü, sürükle-bırak içe aktarma.
struct TemplateGalleryView: View {
    @EnvironmentObject private var model: EditorModel
    @EnvironmentObject private var library: TemplateLibrary

    @State private var search = ""
    @FocusState private var searchFocused: Bool
    @State private var renameTarget: TemplateItem?
    @State private var renameText = ""
    @State private var showRename = false
    @State private var deleteTarget: TemplateItem?
    @State private var showDelete = false
    @State private var dropTargeted = false
    @State private var folder: String?
    @State private var favoritesOnly = false

    private var showShelf: Bool {
        !library.shelf.folders.isEmpty || library.shelf.entries.values.contains { $0.favorite }
    }

    private var filtered: [TemplateItem] {
        let rows = library.items.map { TemplateShelf.Row(fileName: $0.url.lastPathComponent, title: $0.document.name) }
        let allowed = Set(library.shelf.filter(rows, folder: folder, favoritesOnly: favoritesOnly, query: search).map(\.fileName))
        return library.items.filter { allowed.contains($0.url.lastPathComponent) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Şablonlar")
                    .font(Theme.Typo.sectionTitle)
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Menu {
                    Button("Yeni şablon") { model.newTemplate() }
                    Button("Kargo") { model.mode = .cargo }
                    Button("Kargo etiketi · 100×150") { model.newCargoTemplate(.shipping100x150) }
                    Button("Kargo etiketi · 100×100") { model.newCargoTemplate(.shipping100x100) }
                    Button("Kargo PDF veya görsel seç…") { model.addCargoPDF() }
                } label: {
                    Image(systemName: "plus")
                        .font(Theme.Typo.bodySemibold)
                        .foregroundStyle(Theme.textPrimary)
                        .frame(width: 30, height: 30)
                        .background(RoundedRectangle(cornerRadius: Theme.Radius.input).fill(Theme.surface))
                        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.input).stroke(Theme.border, lineWidth: 1))
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel("Yeni şablon")
                .help("Yeni şablon veya kargo etiketi")
            }
            .columnHeaderRow()
            Text("Kargo PDF'ini buraya bırak")
                .font(Theme.Typo.caption)
                .foregroundStyle(Theme.textSecondary)
                .padding(.horizontal, Theme.Space.s16)
                .padding(.bottom, Theme.Space.s8)
            .padding(.bottom, Theme.Space.s8)

            searchField
                .padding(.horizontal, Theme.Space.s16)

            if showShelf {
                shelfChips
                    .padding(.horizontal, Theme.Space.s16)
                    .padding(.top, Theme.Space.s8)
            }

            ScrollView {
                LazyVStack(spacing: Theme.Space.s10) {
                    ForEach(filtered) { item in
                        TemplateCard(
                            item: item,
                            selected: item.url == model.fileURL,
                            image: library.thumbnail(for: item),
                            favorite: library.shelf.entry(for: item.url.lastPathComponent).favorite
                        )
                            .onTapGesture { model.loadTemplate(item) }
                            .contextMenu { menu(for: item) }
                    }
                    if filtered.isEmpty && !library.items.isEmpty {
                        Text("“\(search)” için şablon yok")
                            .font(Theme.Typo.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .padding(.top, Theme.Space.s16)
                    }
                }
                .padding(.horizontal, Theme.Space.s16)
                .padding(.top, Theme.Space.s12)
                .padding(.bottom, Theme.Space.s16)
            }
        }
        .overlay {
            if dropTargeted {
                RoundedRectangle(cornerRadius: Theme.Radius.card)
                    .stroke(Theme.accent, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                    .padding(Theme.Space.s4)
                    .allowsHitTesting(false)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            model.importDroppedFiles(urls, ontoCanvas: false)
        } isTargeted: { dropTargeted = $0 }
        .focusable()
        .focusEffectDisabled()
        .onKeyPress(.upArrow) { moveSelection(-1); return .handled }
        .onKeyPress(.downArrow) { moveSelection(1); return .handled }
        .onChange(of: model.focusSearchTick) { _, _ in searchFocused = true }
        .alert("Yeniden adlandır", isPresented: $showRename) {
            TextField("Ad", text: $renameText)
            Button("Vazgeç", role: .cancel) { renameTarget = nil }
            Button("Adlandır") {
                if let t = renameTarget { model.renameTemplate(t, to: renameText) }
                renameTarget = nil
            }
        }
        .confirmationDialog(
            "“\(deleteTarget?.document.name ?? "")” silinsin mi?",
            isPresented: $showDelete,
            titleVisibility: .visible
        ) {
            Button("Çöpe taşı", role: .destructive) {
                if let t = deleteTarget { model.deleteTemplate(t) }
                deleteTarget = nil
            }
            Button("Vazgeç", role: .cancel) { deleteTarget = nil }
        } message: {
            Text("Dosya Çöp Sepeti'ne taşınır.")
        }
    }

    private var searchField: some View {
        HStack(spacing: Theme.Space.s8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Theme.textSecondary)
            TextField("Şablon ara", text: $search)
                .textFieldStyle(.plain)
                .font(Theme.Typo.body)
                .focused($searchFocused)
                .accessibilityLabel("Şablon ara")
        }
        .padding(.horizontal, Theme.Space.s10)
        .frame(minHeight: 34)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.input).fill(Theme.surface))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.input).stroke(Theme.border, lineWidth: 1))
    }

    private var shelfChips: some View {
        FlowLayout(spacing: Theme.Space.s6) {
            chip("Tümü", on: folder == nil && !favoritesOnly) {
                folder = nil
                favoritesOnly = false
            }
            chip("Favoriler", on: favoritesOnly) {
                favoritesOnly = true
                folder = nil
            }
            ForEach(library.shelf.folders, id: \.self) { name in
                chip(name, on: folder == name && !favoritesOnly) {
                    folder = name
                    favoritesOnly = false
                }
            }
            Button {
                let n = library.shelf.folders.count + 1
                _ = library.shelfAddFolder(n == 1 ? "Yeni" : "Yeni \(n)")
            } label: {
                Image(systemName: "folder.badge.plus")
                    .font(Theme.Typo.caption)
                    .foregroundStyle(Theme.textPrimary)
                    .frame(minWidth: 28, minHeight: 26)
                    .background(Capsule().fill(Theme.fieldFill))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Klasör ekle")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func chip(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(Theme.Typo.caption)
                .foregroundStyle(on ? Theme.selectedRowText : Theme.textPrimary)
                .lineLimit(1)
                .padding(.horizontal, Theme.Space.s8)
                .frame(minHeight: 26)
                .background(Capsule().fill(on ? Theme.selectedRowFill : Theme.fieldFill))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func menu(for item: TemplateItem) -> some View {
        Button("Düzenle") { model.loadTemplate(item); model.mode = .design }
        Button("Çoğalt") { model.duplicateTemplate(item) }
        Button("Yeniden adlandır") {
            renameTarget = item
            renameText = item.document.name
            showRename = true
        }
        Button("Finder'da göster") { library.reveal(item) }
        let favorite = library.shelf.entry(for: item.url.lastPathComponent).favorite
        Button(favorite ? "Favoriden çıkar" : "Favorile") {
            library.setFavorite(!favorite, for: item)
        }
        Menu("Klasör") {
            Button("Kök") { library.setFolder("", for: item) }
            ForEach(library.shelf.folders, id: \.self) { name in
                Button(name) { library.setFolder(name, for: item) }
            }
        }
        Divider()
        Button("Sil", role: .destructive) {
            deleteTarget = item
            showDelete = true
        }
    }

    private func moveSelection(_ delta: Int) {
        let list = filtered
        guard !list.isEmpty else { return }
        let current = list.firstIndex { $0.url == model.fileURL }
        let next = min(max((current ?? (delta > 0 ? -1 : list.count)) + delta, 0), list.count - 1)
        model.loadTemplate(list[next])
    }
}

struct TemplateCard: View {
    let item: TemplateItem
    let selected: Bool
    let image: CGImage?
    var favorite: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s8) {
            thumbnail
            HStack(spacing: Theme.Space.s4) {
                Text(item.document.name)
                    .font(Theme.Typo.bodySemibold)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                if favorite {
                    Image(systemName: "star.fill")
                        .font(Theme.Typo.caption)
                        .foregroundStyle(Theme.accent)
                }
            }
            Text(item.document.cardSubtitle)
                .font(Theme.Typo.caption)
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
        }
        .padding(Theme.Space.s10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.card).fill(Theme.surface))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.card)
                .stroke(selected ? Theme.accent : Theme.divider, lineWidth: selected ? 2 : 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.card))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(item.document.name), \(item.document.cardSubtitle)")
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }

    @ViewBuilder
    private var thumbnail: some View {
        let ratio = max(0.1, item.document.widthMM / max(1, item.document.heightMM))
        Group {
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .interpolation(.high)
            } else {
                Theme.background
            }
        }
        .aspectRatio(ratio, contentMode: .fit)
        .frame(maxWidth: .infinity)
        .overlay(Rectangle().stroke(Theme.textPrimary.opacity(0.85), lineWidth: 0.5))
    }
}
