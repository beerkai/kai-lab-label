import SwiftUI
import AppKit
import CoreGraphics
import LabelCore
import LabelRender

struct TemplateItem: Identifiable, Equatable {
    var id: String { url.path }
    let url: URL
    let document: LabelDocument
    let modified: Date

    static func == (a: TemplateItem, b: TemplateItem) -> Bool {
        a.url == b.url && a.modified == b.modified && a.document == b.document
    }
}

/// `~/Documents/kai lab. label/Şablonlar/*.kailabel` klasörünü izler (kullanıcı görsün/yedeklesin).
@MainActor
final class TemplateLibrary: ObservableObject {
    @Published private(set) var items: [TemplateItem] = []
    @Published private(set) var shelf = TemplateShelf()
    let directory: URL

    private var source: DispatchSourceFileSystemObject?
    private var thumbCache: [String: CGImage] = [:]
    private let renderer = LabelRenderer()
    private static let seededKey = "templateLibrarySeeded"

    nonisolated static var defaultDirectory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("kai lab. label", isDirectory: true)
            .appendingPathComponent("Şablonlar", isDirectory: true)
    }

    init(directory: URL = TemplateLibrary.defaultDirectory) {
        self.directory = directory
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        loadShelf()
        seedIfNeeded()
        seedChestnutIfNeeded()
        reload()
        startWatching()
    }

    deinit { source?.cancel() }

    // MARK: Yükleme

    func reload() {
        let fm = FileManager.default
        let urls = (try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        var list: [TemplateItem] = []
        for url in urls where url.pathExtension.lowercased() == LabelFile.fileExtension {
            guard let data = try? Data(contentsOf: url), let doc = try? LabelFile.decode(data) else { continue }
            let mod = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            list.append(TemplateItem(url: url, document: doc, modified: mod))
        }
        list.sort { $0.document.name.localizedStandardCompare($1.document.name) == .orderedAscending }
        if list != items { items = list }
    }

    private func startWatching() {
        let fd = open(directory.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename, .delete], queue: .main)
        src.setEventHandler { [weak self] in
            Task { @MainActor in self?.reload() }
        }
        src.setCancelHandler { close(fd) }
        src.resume()
        source = src
    }

    /// İlk açılışta örnek şablonlar kopyalanır (bir kez; kullanıcı silerse geri gelmez).
    private func seedIfNeeded() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: Self.seededKey) else { return }
        defaults.set(true, forKey: Self.seededKey)
        let existing = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        guard existing.isEmpty else { return }
        for doc in [LabelDocument.sample(), LabelDocument.square50(), LabelDocument.testPattern(), LabelDocument.chestnutLinden(), LabelDocument.starterGuide()] {
            _ = create(doc, reloadAfter: false)
        }
    }

    /// Kütüphane daha önce dolduysa da Kestane Ihlamur bir kez eklenir. Kullanıcı silerse geri gelmez.
    private func seedChestnutIfNeeded() {
        let key = "templateLibrarySeededChestnut"
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: key) else { return }
        defaults.set(true, forKey: key)
        let doc = LabelDocument.chestnutLinden()
        let url = directory.appendingPathComponent(OutputNaming.sanitize(doc.name) + "." + LabelFile.fileExtension)
        guard !FileManager.default.fileExists(atPath: url.path) else { return }
        _ = create(doc, reloadAfter: false)
    }

    // MARK: Küçük resim (gerçek render, değişkenler varsayılan değerle)

    func thumbnail(for item: TemplateItem) -> CGImage? {
        let key = "\(item.url.path)|\(item.modified.timeIntervalSince1970)"
        if let hit = thumbCache[key] { return hit }
        let ctx = TemplateContext(values: item.document.templateValues(), counter: 1, date: Date())
        guard let out = try? renderer.render(item.document, context: ctx) else { return nil }
        thumbCache[key] = out.monoImage
        return out.monoImage
    }

    // MARK: İşlemler

    private func uniqueURL(base: String, excluding: URL? = nil) -> (url: URL, name: String) {
        let clean = OutputNaming.sanitize(base)
        var n = 1
        while true {
            let name = n == 1 ? clean : "\(clean) \(n)"
            let url = directory.appendingPathComponent(name + "." + LabelFile.fileExtension)
            if url == excluding || !FileManager.default.fileExists(atPath: url.path) { return (url, name) }
            n += 1
        }
    }

    func write(_ doc: LabelDocument, to url: URL) throws {
        try LabelFile.encode(doc).write(to: url, options: .atomic)
    }

    /// Yeni şablon dosyası yazar (ad çakışırsa "Ad 2"); belgenin adı dosya adıyla eşitlenir.
    @discardableResult
    func create(_ doc: LabelDocument, reloadAfter: Bool = true) -> (url: URL, doc: LabelDocument)? {
        let target = uniqueURL(base: doc.name)
        var d = doc
        d.name = target.name
        do {
            try write(d, to: target.url)
            if reloadAfter { reload() }
            return (target.url, d)
        } catch {
            return nil
        }
    }

    func duplicate(_ item: TemplateItem) -> (url: URL, doc: LabelDocument)? {
        var d = item.document
        d.name += " kopya"
        return create(d)
    }

    /// Dosyayı yeni adla yazar, eskisini siler. Başarılıysa yeni konum + belge.
    func rename(_ item: TemplateItem, to newName: String) -> (url: URL, doc: LabelDocument)? {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let target = uniqueURL(base: trimmed, excluding: item.url)
        var d = item.document
        d.name = target.name
        do {
            try write(d, to: target.url)
            if target.url != item.url { try? FileManager.default.removeItem(at: item.url) }
            reload()
            return (target.url, d)
        } catch {
            return nil
        }
    }

    func trash(_ item: TemplateItem) {
        try? FileManager.default.trashItem(at: item.url, resultingItemURL: nil)
        reload()
    }

    /// Dışarıdan sürüklenen `.kailabel` dosyasını kütüphaneye kopyalar (orijinale dokunulmaz).
    func importFile(_ url: URL) -> (url: URL, doc: LabelDocument)? {
        guard url.pathExtension.lowercased() == LabelFile.fileExtension,
              let data = try? Data(contentsOf: url), let doc = try? LabelFile.decode(data) else { return nil }
        return create(doc)
    }

    private var shelfURL: URL { directory.appendingPathComponent("raf.json") }

    private func loadShelf() {
        guard let data = try? Data(contentsOf: shelfURL),
              let decoded = try? JSONDecoder().decode(TemplateShelf.self, from: data) else { return }
        shelf = decoded
    }

    private func saveShelf() {
        guard let data = try? JSONEncoder().encode(shelf) else { return }
        try? data.write(to: shelfURL, options: .atomic)
    }

    @discardableResult
    func shelfAddFolder(_ name: String) -> String? {
        let made = shelf.addFolder(name)
        saveShelf()
        return made
    }

    func setFolder(_ name: String, for item: TemplateItem) {
        shelf.setFolder(name, for: item.url.lastPathComponent)
        saveShelf()
    }

    func setFavorite(_ on: Bool, for item: TemplateItem) {
        shelf.setFavorite(on, for: item.url.lastPathComponent)
        saveShelf()
    }

    func reveal(_ item: TemplateItem) {
        NSWorkspace.shared.activateFileViewerSelecting([item.url])
    }
}
