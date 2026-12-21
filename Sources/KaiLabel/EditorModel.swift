import SwiftUI
import AppKit
import UniformTypeIdentifiers
import LabelCore
import LabelRender
import PrinterKit

/// Uygulamanın modları: Bas (açılış), Toplu, Kargo ve Tasarla (editör).
enum AppMode: String, CaseIterable, Identifiable {
    case print, quick, cargo, design
    var id: String { rawValue }
    var title: String {
        switch self {
        case .print: return "Bas"
        case .quick: return "Toplu"
        case .cargo: return "Kargo"
        case .design: return "Tasarla"
        }
    }
}

@MainActor
final class EditorModel: ObservableObject {
    // Kabuk
    @Published var mode: AppMode = .print {
        didSet {
            guard oldValue != mode else { return }
            if mode == .quick { restoreQuickSelection() }
            render()
        }
    }
    @Published var appearance: AppAppearance = .stored() {
        didSet {
            if !suppressAppearancePersist {
                UserDefaults.standard.set(appearance.rawValue, forKey: AppAppearance.storageKey)
            }
            appearance.apply()
        }
    }
    private var suppressAppearancePersist = false
    /// Ekran görüntüsü: yazıcı listesini dondur (yenileme üzerine yazmasın).
    private var snapshotLockQueues = false

    func beginSnapshot() { snapshotLockQueues = true }
    @Published var snapshotShowsPrinterPopover = false
    @Published var showConsole = false
    @Published var consolePreset = 0
    @Published var showCatalog = false
    @Published var showCalibration = false
    @Published var calibrationStep: CalibrationStep = .length
    @Published var showShortcuts = false
    @Published var showAbout = false
    @Published var showWhatsNew = false
    @Published var showOnboarding = false
    @Published var onboardingPage = 0
    @Published var updateOffer: String?
    @Published var checksForUpdates = true {
        didSet {
            guard !suppressUpdate else { return }
            UserDefaults.standard.set(checksForUpdates, forKey: Self.updateKey)
        }
    }
    @Published var snapshotPage: SnapshotPage?
    @Published var snapshotHistory: [PrintRecord] = []
    static let onboardingKey = "onboardingDismissed"
    private static let updateKey = "checkForUpdates"
    private var suppressUpdate = true
    /// ⌘F: galeride arama alanına odaklan
    @Published var focusSearchTick = 0

    /// Baskı geçmişi + şablon başına seri sayacı (`state.json`)
    @Published private(set) var printState = PrintState.load(from: PrintState.defaultURL)

    /// Şablon kütüphanesi (`~/Documents/kai lab. label/Şablonlar`)
    let library = TemplateLibrary()
    /// Ürün ve varyasyon listesi (`~/Documents/kai lab. label/Ürünler.json`)
    @Published var catalog = ProductCatalog.load()
    /// Hızlı Bas tarih çipi. Şablondaki `{{tarih+N}}` yerine geçer.
    @Published var quickOffsetDays: Int = 730 {
        didSet { if oldValue != quickOffsetDays { render(); persistQuick() } }
    }
    @Published var quickProductID: UUID?
    @Published var quickVariation: String = ""
    private var suppressQuickPersist = true
    /// Bu kuyruğun baskı kaydırması (mm). Şablonu değiştirmez.
    @Published var printShiftXmm: Double = 0 { didSet { persistShift() } }
    @Published var printShiftYmm: Double = 0 { didSet { persistShift() } }
    @Published var headWidthMM: Double = PrintPlacement.defaultHeadWidthMM { didSet { persistShift() } }
    @Published var horizontalAlign: LabelHorizontalAlign = .center { didSet { persistShift() } }
    @Published var customStartMM: Double = 0 { didSet { persistShift() } }
    /// Koparma konumu. Kapalıyken PPLA işine `<STX>f` eklenmez.
    @Published var tearEnabled: Bool = false { didSet { persistShift() } }
    @Published var tearMM: Double = PPLAStopPosition.defaultMM {
        didSet {
            let clamped = PPLAStopPosition.clampMM(tearMM)
            if tearMM != clamped { tearMM = clamped; return }
            persistShift()
        }
    }
    @Published var showShiftGuide = false {
        didSet {
            guard !suppressShift else { return }
            UserDefaults.standard.set(showShiftGuide, forKey: Self.shiftGuideKey)
        }
    }
    private var suppressShift = true
    private static let shiftGuideKey = "showShiftGuide"

    // Belge
    @Published var document: LabelDocument = .sample() {
        didSet {
            render()
            if !loading {
                syncFormValues(old: oldValue)
                documentChanged()
                pruneSelection()
                if !suppressUndo, oldValue != document {
                    pushUndo(oldValue, action: undoAction)
                }
            }
        }
    }
    private var suppressUndo = false
    private var undoAction = "Düzenle"
    private var moveSnapshot: LabelDocument?
    private let fallbackUndo = UndoManager()
    /// Otomatik kayıt: değişiklikten 1 sn sonra (dosyaya bağlı belgeler için)
    @Published private(set) var isDirty = false
    private var saveTask: Task<Void, Never>?
    private var saveGeneration = 0
    private var loading = false
    @Published var selection: LabelElement.ID? {
        didSet {
            guard !syncingSelection else { return }
            syncingSelection = true
            if let selection {
                if !selectedIDs.contains(selection) { selectedIDs = [selection] }
            } else {
                selectedIDs = []
            }
            syncingSelection = false
        }
    }
    /// Çoklu seçim. Tek seçimde `selection` ile aynı öğe.
    @Published var selectedIDs: Set<LabelElement.ID> = [] {
        didSet {
            guard !syncingSelection else { return }
            if let selection, selectedIDs.contains(selection) { return }
            syncingSelection = true
            selection = selectedIDs.first
            syncingSelection = false
        }
    }
    /// Çoklu seçimde hizayı etikete göre yap. Kapalıyken seçimin kutusuna hizalanır.
    @Published var alignToLabel = false
    private var syncingSelection = false
    @Published var fileURL: URL?

    /// Kargo sekmesi. Şablon klasörüne yazılmaz; Bas / Tasarla belgesini değiştirmez.
    @Published var cargoDocument: LabelDocument = CargoConverter.emptyDocument()
    @Published var cargoLoaded = false
    @Published var cargoCount = 1 {
        didSet {
            let clamped = min(max(cargoCount, 1), 999)
            if clamped != cargoCount { cargoCount = clamped }
        }
    }
    private var cargoContent: PDFPlacement.Size?

    var cargoImage: ImageContent? {
        cargoDocument.elements.compactMap { element -> ImageContent? in
            if case .image(let image) = element.content { return image }
            return nil
        }.first
    }

    var cargoPageCount: Int {
        guard let data = cargoImage?.data, ImageKind.isPDF(data) else { return 1 }
        return max(1, PDFPages.pageCount(data))
    }

    var cargoPreset: LabelSizePreset {
        LabelSizePreset.matching(widthMM: cargoDocument.widthMM, heightMM: cargoDocument.heightMM) ?? CargoConverter.defaultPreset
    }

    /// Kargo sekmesinde kargo belgesi; diğerlerinde şablon. Koparma testi ve sütun yazısı bunu okur.
    var activeDocument: LabelDocument {
        ActivePrintDocument.resolve(cargoMode: mode == .cargo, document: document, cargoDocument: cargoDocument)
    }

    // Önizleme
    @Published private(set) var preview: RenderOutput?
    @Published private(set) var renderError: String?
    @Published var showMonoPreview = true

    // Baskı
    @Published var queues: [PrinterQueue] = []
    /// Kuyruk kimliği. Otomatik seçim UserDefaults'a yazılmaz; yalnızca `chooseQueue` kalıcıdır.
    @Published var selectedQueue: String? {
        didSet { if oldValue != selectedQueue { loadShiftForSelectedQueue() } }
    }
    private static let queueKey = "selectedQueue"
    private static let queueExplicitKey = "selectedQueueExplicit"
    /// Seri numarası başlangıcı ({{seri}})
    @Published var counterStart = 1 { didSet { render() } }
    /// Kaç farklı etiket basılacak (seri numarası her etikette artar)
    @Published var labelCount = 1 {
        didSet {
            let clamped = min(max(labelCount, 1), 999)
            if clamped != labelCount { labelCount = clamped }
            if previewIndex >= clamped { previewIndex = clamped - 1 }
        }
    }
    /// Bas ekranı formu: alan kimliği → girilen değer
    @Published var formValues: [String: String] = [:] { didSet { render() } }
    /// Önizlemede gösterilen etiketin sırası (0 tabanlı)
    @Published var previewIndex = 0 { didSet { render() } }
    @Published var isPrinting = false
    /// Yazdırma ilerlemesi (hazırlanan / toplam)
    @Published var printProgress: (done: Int, total: Int)?
    /// Başarı göstergesi: son gönderilen etiket sayısı (kısa süre görünür)
    @Published var lastSentCount: Int?
    @Published var status = ""
    /// Son CUPS işi. Popover kuyruk adı, iş kimliği ve durumu gösterir.
    @Published var lastJobID: String?
    @Published var lastJobState: CUPSJobState?
    /// `lpstat` listelemesi başarısızsa. `nil` ise liste alındı.
    @Published var queueListError: String?
    /// Yazıcı dili. Varsayılan PPLA. Kullanıcı seçerse kalıcıdır; seçmediyse kuyruk adı önerir.
    @Published var printerLanguage: PrinterLanguage = .ppla {
        didSet {
            guard !suppressLanguagePersist else { return }
            UserDefaults.standard.set(printerLanguage.rawValue, forKey: Self.languageKey)
            if !applyingLanguageSuggestion {
                languageExplicit = true
                UserDefaults.standard.set(true, forKey: Self.languageExplicitKey)
            }
        }
    }
    private var suppressLanguagePersist = true
    private var applyingLanguageSuggestion = false
    private var languageExplicit = false
    private static let languageKey = "printerLanguage"
    private static let languageExplicitKey = "printerLanguageExplicit"
    /// PPLA grafik biçimi. Varsayılan bitişik HEX. Kullanıcı Ayarlar'dan değiştirir.
    @Published var pplaImageFormat: PPLAImageFormat = .hexPacked {
        didSet {
            guard !suppressLanguagePersist else { return }
            UserDefaults.standard.set(pplaImageFormat.rawValue, forKey: Self.pplaFormatKey)
        }
    }
    private static let pplaFormatKey = "pplaImageFormat"
    /// Izgara yapışması. Ayarlar ve ⌘'
    @Published var gridSnap = false {
        didSet {
            guard !suppressGrid else { return }
            UserDefaults.standard.set(gridSnap, forKey: Self.gridKey)
        }
    }
    private var suppressGrid = true
    private static let gridKey = "gridSnap"
    @Published var guideX: [Double] = []
    @Published var guideY: [Double] = []
    /// Ekran görüntüsü: ürün listesi açık kalsın.
    @Published var snapshotPickerOpen = false
    /// Tasarla denetçi sekmesi: Öğe, Alanlar, Etiket.
    @Published var inspectorTab: String = "Öğe"
    @Published var batchRows: [BatchRow] = [BatchRow()] { didSet { persistBatch() } }
    @Published var batchRowID: UUID?
    private var suppressBatch = true
    private var printTask: Task<Void, Never>?
    /// Bu oturumda yazıcı kuyruğuna son giden PPLA baskı türü. PPLB'ye yazılmaz.
    private var transferSession = PPLATransferSession()
    /// Toplu basım bitene kadar `runPrint` bayrağı indirmesin.
    private var batchHold = false

    private let renderer = LabelRenderer()

    init() {
        // CI / ekran görüntüsü: KAILABEL_START_MODE=design ile doğrudan Tasarla açılır. Normal açılışta yok sayılır.
        if ProcessInfo.processInfo.environment["KAILABEL_START_MODE"] == "design" {
            mode = .design
        }
        SnapshotTrace.mark("model-init")
        selectedQueue = UserDefaults.standard.string(forKey: Self.queueKey)
        if UserDefaults.standard.bool(forKey: Self.languageExplicitKey),
           let raw = UserDefaults.standard.string(forKey: Self.languageKey),
           let stored = PrinterLanguage(rawValue: raw) {
            printerLanguage = stored
            languageExplicit = true
        }
        if let raw = UserDefaults.standard.string(forKey: Self.pplaFormatKey),
           let stored = PPLAImageFormat(rawValue: raw) {
            pplaImageFormat = stored
        }
        suppressLanguagePersist = false
        restoreLastTemplate()
        seedCatalogIfNeeded()
        if let quick = printState.quick {
            quickOffsetDays = quick.offsetDays
        }
        suppressQuickPersist = false
        showShiftGuide = UserDefaults.standard.bool(forKey: Self.shiftGuideKey)
        loadShiftForSelectedQueue()
        gridSnap = UserDefaults.standard.bool(forKey: Self.gridKey)
        suppressGrid = false
        if UserDefaults.standard.object(forKey: Self.updateKey) == nil {
            checksForUpdates = true
        } else {
            checksForUpdates = UserDefaults.standard.bool(forKey: Self.updateKey)
        }
        suppressUpdate = false
        // Açılış turu burada açılmaz. Pencere yerleşmeden sheet ölçüsü çöker.
        if let saved = printState.batch, !saved.rows.isEmpty {
            batchRows = saved.rows
            batchRowID = saved.rows.first?.id
        }
        suppressBatch = false
        installKeys()
        render()
        refreshQueues()
        if ProcessInfo.processInfo.environment["KAILABEL_SNAPSHOT_DIR"] == nil {
            refreshUpdateOffer()
        }
        NotificationCenter.default.addObserver(forName: .kailabelOpenFiles, object: nil, queue: .main) { [weak self] note in
            MainActor.assumeIsolated {
                let urls = note.object as? [URL] ?? []
                urls.forEach { self?.openExternal($0) }
            }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.saveNow() }
        }
    }

    /// Yalnızca ekran görüntüsü için: 12 adet + kısa geçmiş. `state.json`'a yazılmaz.
    func prepareSnapshotPreview() {
        if VirtualPrinter.isVirtual(selectedQueue) || selectedQueue == nil {
            selectedQueue = VirtualPrinter.queueID
        }
        labelCount = max(labelCount, 12)
        previewIndex = 0
        var st = printState
        if st.history.isEmpty, let path = fileURL?.path {
            st.record(PrintRecord(
                templateName: document.name,
                templatePath: path,
                date: Date().addingTimeInterval(-3600),
                count: 12,
                values: formValues,
                counterStart: document.usesCounter ? 1 : nil,
                productName: formValues["urun"].flatMap { $0.isEmpty ? nil : $0 } ?? "KESTANE IHLAMUR",
                variation: formValues["var"].flatMap { $0.isEmpty ? nil : $0 } ?? "850GR."
            ))
            printState = st
            if document.usesCounter { counterStart = 13 }
        }
    }

    // MARK: - Önizleme

    func render() {
        do {
            let doc = activeDocument
            preview = try renderer.render(doc, context: templateContext(counter: counterStart + previewIndex))
            renderError = preview?.warnings.isEmpty == false ? preview?.warnings.joined(separator: "\n") : nil
        } catch {
            renderError = error.localizedDescription
        }
    }

    private func templateContext(counter: Int) -> TemplateContext {
        TemplateContext(
            values: document.templateValues(overrides: formValues),
            counter: counter,
            date: Date(),
            dateOffsetDays: mode == .quick ? quickOffsetDays : nil,
            sequence: previewIndex + 1,
            quantity: max(1, labelCount)
        )
    }

    /// Hızlı Bas'ta hesaplanan tarih (bugün + seçilen gün).
    var quickDateText: String {
        let ctx = TemplateContext(dateOffsetDays: quickOffsetDays)
        return TemplateEngine.resolve("{{tarih}}", ctx)
    }

    // MARK: - Öğeler

    var selectedIndex: Int? {
        guard let id = selection else { return nil }
        return document.elements.firstIndex { $0.id == id }
    }

    func add(_ kind: ElementContent.Kind) {
        let el = LabelElement.make(kind, in: document)
        undoAction = "Ekle"
        document.elements.append(el)
        undoAction = "Düzenle"
        selection = el.id
    }

    func addImage() {
        let panel = NSOpenPanel()
        var types: [UTType] = [.png, .jpeg, .tiff, .bmp, .pdf]
        if let svg = UTType(filenameExtension: "svg") { types.append(svg) }
        panel.allowedContentTypes = types
        guard panel.runModal() == .OK, let url = panel.url, let data = try? Data(contentsOf: url) else { return }
        let baseName = url.deletingPathExtension().lastPathComponent
        if let id = selection, let i = document.elements.firstIndex(where: { $0.id == id }),
           case .image(var img) = document.elements[i].content {
            img.data = data
            img.pageIndex = 0
            if ImageKind.isPDF(data) {
                img.tone = .threshold
                img.quarterTurn = prefersQuarterTurn(for: data)
            }
            undoAction = "Görsel"
            document.elements[i].content = .image(img)
            document.elements[i].name = baseName
            undoAction = "Düzenle"
            return
        }
        if ImageKind.isPDF(data) {
            placePDF(data, name: baseName)
            return
        }
        let el = LabelElement(
            name: baseName,
            frame: MMRect(x: 5, y: 5, width: 30, height: 30),
            content: .image(ImageContent.imported(data))
        )
        undoAction = "Ekle"
        document.elements.append(el)
        undoAction = "Düzenle"
        selection = el.id
    }

    func selectOnly(_ id: LabelElement.ID?) {
        syncingSelection = true
        selection = id
        selectedIDs = id.map { Set([$0]) } ?? []
        syncingSelection = false
    }

    func toggleSelect(_ id: LabelElement.ID) {
        syncingSelection = true
        if selectedIDs.contains(id) {
            selectedIDs.remove(id)
            if selection == id { selection = selectedIDs.first }
        } else {
            selectedIDs.insert(id)
            selection = id
        }
        syncingSelection = false
    }

    private func activeIDs() -> Set<LabelElement.ID> {
        if !selectedIDs.isEmpty { return selectedIDs }
        return selection.map { Set([$0]) } ?? []
    }

    func deleteSelected() {
        let ids = activeIDs()
        guard !ids.isEmpty else { return }
        selectOnly(nil) // önce seçimi bırak: silinmiş indekse bağlı Binding çökmesin
        undoAction = "Sil"
        document.elements.removeAll { ids.contains($0.id) }
        undoAction = "Düzenle"
    }

    func duplicateSelected() {
        let ids = activeIDs()
        guard !ids.isEmpty else { return }
        var copies: [LabelElement] = []
        for el in document.elements where ids.contains(el.id) {
            var copy = el
            copy.id = UUID()
            copy.name += " kopya"
            copy.frame.x += 2
            copy.frame.y += 2
            copies.append(copy)
        }
        ElementGroup.rekey(&copies)
        undoAction = "Çoğalt"
        document.elements.append(contentsOf: copies)
        undoAction = "Düzenle"
        syncingSelection = true
        selectedIDs = Set(copies.map(\.id))
        selection = copies.last?.id
        syncingSelection = false
    }

    /// Tek öğe etikete hizalanır. Çoklu seçim, `alignToLabel` kapalıyken seçimin kutusuna.
    func align(_ axis: AlignAxis) {
        let ids = ElementGroup.expanded(activeIDs(), in: document.elements, includeLocked: false)
        guard !ids.isEmpty else { return }
        let target: AlignTarget = (ids.count < 2 || alignToLabel) ? .label : .selection
        undoAction = "Hizala"
        var elements = document.elements
        ElementAlign.apply(
            elements: &elements,
            ids: ids,
            axis: axis,
            target: target,
            labelWidth: document.widthMM,
            labelHeight: document.heightMM
        )
        document.elements = elements
        undoAction = "Düzenle"
    }

    private func pruneSelection() {
        let live = Set(document.elements.map(\.id))
        guard !selectedIDs.isSubset(of: live) || (selection.map { !live.contains($0) } ?? false) else { return }
        syncingSelection = true
        selectedIDs = selectedIDs.intersection(live)
        if let selection, !live.contains(selection) {
            self.selection = selectedIDs.first
        }
        syncingSelection = false
    }

    func moveElements(from offsets: IndexSet, to offset: Int) {
        undoAction = "Sırala"
        document.elements.move(fromOffsets: offsets, toOffset: offset)
        undoAction = "Düzenle"
    }

    // MARK: - Geri al

    private var undoManager: UndoManager {
        NSApp.keyWindow?.undoManager ?? NSApp.mainWindow?.undoManager ?? fallbackUndo
    }

    var canUndo: Bool { undoManager.canUndo }
    var canRedo: Bool { undoManager.canRedo }

    func undo() { undoManager.undo() }
    func redo() { undoManager.redo() }

    /// Sürükleme boyunca tek geri alma adımı.
    func beginMove() {
        guard moveSnapshot == nil else { return }
        moveSnapshot = document
        suppressUndo = true
    }

    func endMove() {
        let previous = moveSnapshot
        moveSnapshot = nil
        suppressUndo = false
        guideX = []
        guideY = []
        if let previous, previous != document {
            pushUndo(previous, action: "Taşı")
        }
    }

    /// Seçili kilitli olmayan öğeleri kaydırır. Tek geri alma adımı.
    func nudge(dx: Double, dy: Double) {
        let ids = ElementGroup.expanded(activeIDs(), in: document.elements, includeLocked: false)
        guard !ids.isEmpty else { return }
        var doc = document
        var changed = false
        for i in doc.elements.indices where ids.contains(doc.elements[i].id) && !doc.elements[i].isLocked {
            doc.elements[i].frame.x += dx
            doc.elements[i].frame.y += dy
            changed = true
        }
        guard changed else { return }
        undoAction = "Taşı"
        document = doc
        undoAction = "Düzenle"
    }

    /// Sürükleme. `snap` kapalıysa (Option) serbest. Izgara açıksa 1 mm.
    func applyDrag(origins: [UUID: MMRect], dx: Double, dy: Double, snap: Bool) {
        guard let primary = selection ?? origins.keys.first, var base = origins[primary] else { return }
        base.x += dx
        base.y += dy
        let others = document.elements.filter { origins[$0.id] == nil && !$0.isHidden }.map(\.frame)
        let moved: MMRect
        if snap {
            let out = SnapMath.snap(
                proposed: base,
                others: others,
                labelWidth: document.widthMM,
                labelHeight: document.heightMM,
                gridMM: gridSnap ? 1 : nil
            )
            moved = out.frame
            guideX = out.vertical
            guideY = out.horizontal
        } else {
            moved = base
            guideX = []
            guideY = []
        }
        let adx = moved.x - (origins[primary]?.x ?? moved.x)
        let ady = moved.y - (origins[primary]?.y ?? moved.y)
        var doc = document
        for i in doc.elements.indices {
            guard let origin = origins[doc.elements[i].id], !doc.elements[i].isLocked else { continue }
            doc.elements[i].frame.x = origin.x + adx
            doc.elements[i].frame.y = origin.y + ady
        }
        document = doc
    }

    func moveLayersDisplay(from offsets: IndexSet, to offset: Int) {
        undoAction = "Sırala"
        var front = Array(document.elements.reversed())
        front.move(fromOffsets: offsets, toOffset: offset)
        document.elements = Array(front.reversed())
        undoAction = "Düzenle"
    }

    func toggleHidden(_ id: UUID) {
        guard let i = document.elements.firstIndex(where: { $0.id == id }) else { return }
        undoAction = "Gizle"
        document.elements[i].isHidden.toggle()
        undoAction = "Düzenle"
    }

    func toggleLocked(_ id: UUID) {
        guard let current = document.elements.first(where: { $0.id == id }) else { return }
        let ids = ElementGroup.expanded([id], in: document.elements, includeLocked: true)
        let locked = !current.isLocked
        undoAction = "Kilitle"
        for i in document.elements.indices where ids.contains(document.elements[i].id) {
            document.elements[i].isLocked = locked
        }
        undoAction = "Düzenle"
    }

    private func pushUndo(_ previous: LabelDocument, action: String) {
        let manager = undoManager
        manager.registerUndo(withTarget: self) { me in
            let current = me.document
            me.suppressUndo = true
            me.document = previous
            me.suppressUndo = false
            me.pushUndo(current, action: action)
        }
        manager.setActionName(action)
    }

    // MARK: - Dosya

    private var labelType: UTType {
        UTType(filenameExtension: LabelFile.fileExtension) ?? .json
    }

    func newDocument() { newTemplate() }

    /// Kütüphanede yeni şablon dosyası açar ve Tasarla moduna geçer.
    func newTemplate() {
        let doc = LabelDocument.newTemplate(name: "Yeni Şablon")
        guard let r = library.create(doc) else { status = "Şablon oluşturulamadı"; return }
        load(doc: r.doc, url: r.url)
        mode = .design
    }

    /// Boş kargo şablonu. Kayıtlı şablon isteyen eski yol; bırakılan PDF Kargo sekmesine gider.
    @discardableResult
    func newCargoTemplate(_ preset: LabelSizePreset) -> Bool {
        let doc = LabelDocument.cargoTemplate(preset)
        guard let r = library.create(doc) else { status = "Şablon oluşturulamadı"; return false }
        load(doc: r.doc, url: r.url)
        mode = .design
        status = "PDF'i tuvale bırak"
        return true
    }

    /// Kargo PDF'i seç. Kargo sekmesine yükler; şablon listesine eklemez.
    func addCargoPDF() {
        let panel = NSOpenPanel()
        var types: [UTType] = [.pdf, .png, .jpeg]
        if let tiff = UTType(filenameExtension: "tif") { types.append(tiff) }
        panel.allowedContentTypes = types
        guard panel.runModal() == .OK, let url = panel.url, let data = try? Data(contentsOf: url), ImageKind.isCargoSource(data) else { return }
        loadCargo(data, name: url.deletingPathExtension().lastPathComponent)
    }

    /// Finder'dan bırakılan dosyalar. Kargo PDF / görsel Kargo sekmesine gider.
    /// Tasarla tuvalinde kargo ölçüsü değilse PDF eski gibi öğe olarak yerleşir.
    @discardableResult
    func importDroppedFiles(_ urls: [URL], ontoCanvas: Bool) -> Bool {
        var handled = false
        for url in urls {
            let ext = url.pathExtension.lowercased()
            let data = try? Data(contentsOf: url)
            let name = url.deletingPathExtension().lastPathComponent
            if let data, ImageKind.isPDF(data) || ext == "pdf" {
                guard ImageKind.isPDF(data) else { continue }
                let cargoCanvas = LabelSizePreset.shipping(widthMM: document.widthMM, heightMM: document.heightMM)
                if ontoCanvas && mode == .design && !cargoCanvas {
                    placePDF(data, name: name.isEmpty ? "Kargo etiketi" : name)
                } else {
                    loadCargo(data, name: name.isEmpty ? "Kargo etiketi" : name)
                }
                handled = true
            } else if let data, ImageKind.isRasterImage(data) || ["png", "jpg", "jpeg", "tif", "tiff"].contains(ext) {
                guard ImageKind.isRasterImage(data) else { continue }
                if ontoCanvas && mode == .design && !LabelSizePreset.shipping(widthMM: document.widthMM, heightMM: document.heightMM) {
                    placeRaster(data, name: name.isEmpty ? "Görsel" : name)
                } else {
                    loadCargo(data, name: name.isEmpty ? "Kargo etiketi" : name)
                }
                handled = true
            } else if !ontoCanvas, let imported = library.importFile(url) {
                loadTemplate(TemplateItem(url: imported.url, document: imported.doc, modified: Date()))
                handled = true
            }
        }
        if !handled, urls.contains(where: { ["pdf", "png", "jpg", "jpeg"].contains($0.pathExtension.lowercased()) }) {
            status = "Dosya okunamadı"
        }
        return handled
    }

    /// Kargo kaynağını Kargo sekmesine hazırlar: 100×140, direkt termal, kırp, 90° sola, 2 mm, eşik.
    func convertCargo(_ data: Data, name: String) {
        loadCargo(data, name: name)
    }

    func loadCargo(_ data: Data, name: String) {
        let preset = cargoPreset
        let media = cargoDocument.printSettings.media
        let label = PDFPlacement.Size(width: preset.widthMM, height: preset.heightMM)
        let content = cargoContentSize(data) ?? label
        let pages = ImageKind.isPDF(data) ? PDFPages.pageCount(data) : 1
        cargoContent = content
        cargoDocument = CargoConverter.prepare(
            data: data,
            name: name,
            content: content,
            pageCount: pages,
            preset: preset,
            media: media
        )
        cargoLoaded = true
        cargoCount = 1
        mode = .cargo
        showMonoPreview = true
        render()
        let size = "\(Int(preset.widthMM))×\(Int(preset.heightMM))"
        if pages > 1 {
            status = "\(pages) sayfa \(size)'a hazır. Bir sayfa seç veya hepsini bas."
            return
        }
        status = "\(size) kargo etiketi hazır"
    }

    func clearCargo() {
        cargoDocument = CargoConverter.emptyDocument()
        cargoLoaded = false
        cargoContent = nil
        cargoCount = 1
        status = "Kargo PDF'ini bırak"
        if mode == .cargo { render() }
    }

    func applyCargoPreset(_ preset: LabelSizePreset) {
        cargoDocument = CargoConverter.resize(cargoDocument, to: preset, content: cargoContent)
        if mode == .cargo { render() }
    }

    func setCargoMedia(_ media: PrintMedia) {
        cargoDocument.printSettings.media = media
    }

    func updateCargoImage(_ body: (inout ImageContent) -> Void) {
        guard let index = cargoDocument.elements.firstIndex(where: {
            if case .image = $0.content { return true }
            return false
        }), case .image(var image) = cargoDocument.elements[index].content else { return }
        body(&image)
        cargoDocument.elements[index].content = .image(image)
        if mode == .cargo { render() }
    }

    func turnCargo(by delta: Int) {
        updateCargoImage { $0.turnPDF(by: delta) }
    }

    private func cargoContentSize(_ data: Data) -> PDFPlacement.Size? {
        if ImageKind.isPDF(data), let bounds = PDFRaster.contentBounds(data: data, pageIndex: 0) {
            return bounds.sizeMM
        }
        if ImageKind.isRasterImage(data), let bounds = ImageRaster.contentBounds(data: data) {
            return bounds.sizeMM
        }
        if let info = PDFPages.info(data, page: 0) {
            return PDFPlacement.Size(width: info.displayWidthMM, height: info.displayHeightMM)
        }
        return nil
    }

    private func placeRaster(_ data: Data, name: String) {
        let el = LabelElement(
            name: name,
            frame: MMRect(x: 5, y: 5, width: 30, height: 30),
            content: .image(ImageContent.imported(data))
        )
        undoAction = "Ekle"
        document.elements.append(el)
        undoAction = "Düzenle"
        selectOnly(el.id)
        mode = .design
    }

    /// PDF'i etikete yerleştirir. Kargo ölçüsünde veya sayfa büyükse çerçeve tam sayfadır.
    func placePDF(_ data: Data, name: String) {
        let label = PDFPlacement.Size(width: document.widthMM, height: document.heightMM)
        let info = PDFPages.info(data, page: 0)
        let page = PDFPlacement.Size(
            width: info?.displayWidthMM ?? label.width,
            height: info?.displayHeightMM ?? label.height
        )
        let cargo = LabelSizePreset.shipping(widthMM: label.width, heightMM: label.height)
        var image = ImageContent.imported(data)
        image.quarterTurn = PDFPlacement.prefersQuarterTurn(page: page, label: label)
        let element = LabelElement(
            name: name,
            frame: PDFPlacement.frame(pageMM: page, labelMM: label, cargoLabel: cargo),
            content: .image(image)
        )
        undoAction = "Ekle"
        document.elements.append(element)
        undoAction = "Düzenle"
        selectOnly(element.id)
        mode = .design
        let pages = PDFPages.pageCount(data)
        if pages > 1 {
            status = "\(pages) sayfa. Bir sayfa seç veya her sayfayı ayrı etiket bas."
        }
    }

    private func prefersQuarterTurn(for data: Data) -> Bool {
        guard let info = PDFPages.info(data, page: 0) else { return false }
        return PDFPlacement.prefersQuarterTurn(
            page: PDFPlacement.Size(width: info.displayWidthMM, height: info.displayHeightMM),
            label: PDFPlacement.Size(width: document.widthMM, height: document.heightMM)
        )
    }

    /// Ekran görüntüsü: belgeyi kaydetmeden değiştir (dosyanın üzerine yazma).
    func replaceDocumentForSnapshot(_ doc: LabelDocument) {
        saveTask?.cancel()
        saveGeneration += 1
        loading = true
        selection = nil
        isDirty = false
        fileURL = nil
        document = doc
        loading = false
    }

    func setAppearanceForSnapshot(_ value: AppAppearance) {
        suppressAppearancePersist = true
        appearance = value
        suppressAppearancePersist = false
    }

    /// Popover ekran görüntüsü: Argox + Canon + sanal yazıcı, Canon seçili (uyarı görünsün).
    func stageSnapshotPrinterPopover() {
        snapshotLockQueues = true
        queues = [
            PrinterQueue(name: "Argox_OS-214_plus", isDefault: false),
            PrinterQueue(name: "Canon_MF460_Series", isDefault: true)
        ]
        selectedQueue = "Canon_MF460_Series"
        suppressShift = true
        tearEnabled = true
        tearMM = 10
        suppressShift = false
        snapshotShowsPrinterPopover = true
    }

    /// Ayarlar ekran görüntüsü: koparma satırı açık görünsün.
    func prepareSettingsSnapshot() {
        suppressShift = true
        tearEnabled = true
        tearMM = 10
        suppressShift = false
        snapshotPage = .settings
    }

    func loadTestPattern() {
        load(doc: .testPattern(widthMM: document.widthMM, heightMM: document.heightMM), url: nil)
    }

    /// Boş durumdaki "Test deseni bas": test desenini yükleyip tek etiket basar.
    func printTestPattern() {
        load(doc: .testPattern(), url: nil)
        printCurrent(count: 1)
    }

    func loadTemplate(_ item: TemplateItem) {
        guard item.url != fileURL else { return }
        load(doc: item.document, url: item.url)
    }

    private func load(doc: LabelDocument, url: URL?) {
        saveNow() // önceki belgenin bekleyen değişikliklerini yaz
        saveTask?.cancel()
        persistCounter() // önceki şablonun sayacı
        loading = true
        selection = nil
        previewIndex = 0
        document = doc
        fileURL = url
        applyTemplateState(doc: doc, url: url)
        loading = false
        isDirty = false
        if let url { UserDefaults.standard.set(url.path, forKey: "lastTemplatePath") }
        if mode == .quick { persistQuick() }
    }

    private func restoreLastTemplate() {
        let items = library.items
        let last = UserDefaults.standard.string(forKey: "lastTemplatePath")
        if let item = items.first(where: { $0.url.path == last }) ?? items.first {
            loading = true
            document = item.document
            fileURL = item.url
            applyTemplateState(doc: item.document, url: item.url)
            loading = false
        }
    }

    /// Tasarla'da alanlar değişince Bas formu tutarlı kalsın: yeni / varsayılanı değişen alanın değeri güncellenir,
    /// silinen alanın değeri atılır.
    private func syncFormValues(old: LabelDocument) {
        guard document.fields != old.fields else { return }
        var fv = formValues
        let ids = Set(document.fields.map(\.id))
        for f in old.fields where !ids.contains(f.id) { fv.removeValue(forKey: f.id) }
        let initial = document.initialFormValues(remembered: printState.remembered[fileURL?.path ?? ""] ?? [:])
        for f in document.fields {
            let before = old.fields.first { $0.id == f.id }
            if before == nil || before?.defaultValue != f.defaultValue || before?.kind != f.kind || before?.options != f.options {
                fv[f.id] = initial[f.id] ?? ""
            }
        }
        if fv != formValues { formValues = fv }
    }

    /// Şablona ait kalıcı durum: seri sayacı + hatırlanan alan değerleri.
    private func applyTemplateState(doc: LabelDocument, url: URL?) {
        let path = url?.path ?? ""
        counterStart = printState.counter(for: path) ?? 1
        formValues = doc.initialFormValues(remembered: printState.remembered[path] ?? [:])
    }

    private func persistCounter() {
        guard let path = fileURL?.path, document.usesCounter else { return }
        if printState.counter(for: path) != counterStart {
            printState.setCounter(counterStart, for: path)
            saveState()
        }
    }

    private func saveState() {
        try? printState.save(to: PrintState.defaultURL)
    }

    private func seedCatalogIfNeeded() {
        let key = "productCatalogSeeded"
        let defaults = UserDefaults.standard
        if !defaults.bool(forKey: key) {
            defaults.set(true, forKey: key)
            if catalog.items.isEmpty, !FileManager.default.fileExists(atPath: ProductCatalog.defaultURL.path) {
                catalog.add(name: "KESTANE IHLAMUR", variations: ["450GR.", "850GR."])
                try? catalog.save()
            }
        }
        catalog = ProductCatalog.load()
    }

    var currentShift: QueueShift {
        QueueShift(
            xMM: printShiftXmm,
            yMM: printShiftYmm,
            headWidthMM: headWidthMM,
            horizontal: horizontalAlign,
            customStartMM: customStartMM,
            tearEnabled: tearEnabled,
            tearMM: tearMM
        )
    }

    /// Kafa üzerindeki sol kenar, mm. Önizleme yazısı. Kargo sekmesinde kargo ölçüsü.
    var placementColumnMM: Double {
        let doc = activeDocument
        let dots = PrintPlacement.columnDots(labelWidthMM: doc.widthMM, shift: currentShift, dpi: doc.dpi)
        return Units.mm(dots, dpi: doc.dpi)
    }

    private func loadShiftForSelectedQueue() {
        suppressShift = true
        let shift = selectedQueue.flatMap { printState.shift(for: $0) }
        printShiftXmm = shift?.xMM ?? 0
        printShiftYmm = shift?.yMM ?? 0
        headWidthMM = shift?.headWidthMM ?? PrintPlacement.defaultHeadWidthMM
        horizontalAlign = shift?.horizontal ?? .center
        customStartMM = shift?.customStartMM ?? 0
        tearEnabled = shift?.tearEnabled ?? false
        tearMM = shift?.tearMM ?? PPLAStopPosition.defaultMM
        suppressShift = false
    }

    private func persistShift() {
        guard !suppressShift, let queue = selectedQueue else { return }
        printState.setShift(currentShift, for: queue)
        saveState()
    }

    /// Konsol hizalama etiketi: bitmap tam, sütun bu kuyruğun konumuna yazılır.
    func alignmentTestJob() -> String {
        AlignmentPattern.pplaJob(shift: currentShift)
    }

    func prepareQuickSnapshot() {
        suppressQuickPersist = true
        suppressShift = true
        mode = .quick
        quickOffsetDays = 730
        let product = ProductCatalog.Item(name: "KESTANE IHLAMUR", variations: ["450GR.", "850GR."])
        catalog = ProductCatalog(items: [product])
        quickProductID = product.id
        quickVariation = "850GR."
        replaceDocumentForSnapshot(LabelDocument.chestnutLinden())
        formValues = ["urun": "KESTANE IHLAMUR", "var": "850GR."]
        labelCount = 1
        showShiftGuide = true
        printShiftXmm = -1.5
        printShiftYmm = 0
        suppressShift = false
        suppressQuickPersist = false
        render()
    }

    private func persistQuick() {
        guard !suppressQuickPersist else { return }
        printState.rememberQuick(QuickMemory(
            templatePath: fileURL?.path ?? printState.quick?.templatePath ?? "",
            productID: quickProductID,
            variation: quickVariation,
            offsetDays: quickOffsetDays
        ))
        saveState()
    }

    private func restoreQuickSelection() {
        guard let memory = printState.quick else { return }
        suppressQuickPersist = true
        quickOffsetDays = memory.offsetDays
        quickProductID = memory.productID
        quickVariation = memory.variation
        if !memory.templatePath.isEmpty,
           let item = library.items.first(where: { $0.url.path == memory.templatePath }),
           fileURL?.path != memory.templatePath {
            loadTemplate(item)
        }
        if let id = memory.productID, let product = catalog.item(id) {
            formValues["urun"] = product.name
            if !memory.variation.isEmpty { formValues["var"] = memory.variation }
        }
        suppressQuickPersist = false
    }

    func selectQuickProduct(_ item: ProductCatalog.Item) {
        quickProductID = item.id
        let variant = item.variationNames.first ?? ""
        quickVariation = variant
        formValues["urun"] = item.name
        formValues["var"] = variant
        persistQuick()
    }

    func selectQuickVariation(_ name: String) {
        quickVariation = name
        formValues["var"] = name
        persistQuick()
    }

    func addQuickProduct(name: String) {
        guard let item = catalog.add(name: name) else { return }
        try? catalog.save()
        selectQuickProduct(item)
    }

    func addQuickVariation(_ raw: String) {
        guard let id = quickProductID else { return }
        catalog.addVariation(raw, to: id)
        try? catalog.save()
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { selectQuickVariation(trimmed) }
    }

    func deleteQuickProduct(_ id: UUID) {
        catalog.remove(id: id)
        try? catalog.save()
        if quickProductID == id {
            quickProductID = nil
            quickVariation = ""
            persistQuick()
        }
    }

    func deleteQuickVariation(_ name: String) {
        guard let id = quickProductID else { return }
        catalog.removeVariation(name, from: id)
        try? catalog.save()
        if quickVariation.caseInsensitiveCompare(name) == .orderedSame {
            let next = catalog.item(id)?.variationNames.first ?? ""
            selectQuickVariation(next)
        }
    }

    func setQuickOffset(_ days: Int) {
        quickOffsetDays = days
        if var row = selectedBatchRow {
            row.offsetDays = days
            replaceBatchRow(row)
        }
    }

    var batchJobTotal: Int { batchRows.reduce(0) { $0 + $1.labelCount } }

    var selectedBatchRow: BatchRow? {
        let id = batchRowID ?? batchRows.first?.id
        return batchRows.first { $0.id == id }
    }

    func addBatchRow() {
        let row = BatchRow(
            productName: formValues["urun"] ?? "",
            variation: formValues["var"] ?? "",
            count: max(1, labelCount),
            offsetDays: quickOffsetDays
        )
        batchRows.append(row)
        batchRowID = row.id
    }

    func replaceBatchRow(_ row: BatchRow) {
        guard let i = batchRows.firstIndex(where: { $0.id == row.id }) else { return }
        batchRows[i] = row
    }

    func deleteBatchRow(_ id: UUID) {
        batchRows.removeAll { $0.id == id }
        if batchRows.isEmpty { batchRows = [BatchRow()] }
        if batchRowID == id { batchRowID = batchRows.first?.id }
    }

    /// Tek boş satır: temizlenecek liste yok.
    var batchListIsBlank: Bool {
        batchRows.count <= 1 && batchRows.allSatisfy {
            $0.productName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && $0.variation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    /// Toplu listeyi tek boş satıra indirir. Seri sayacına ve şablonlara dokunmaz.
    func clearBatchList() {
        batchRows = [BatchRow()]
        batchRowID = batchRows.first?.id
    }

    /// Yalnızca geçmiş kayıtları. Sayaçlar `printState.counters` içinde kalır.
    func clearPrintHistory() {
        printState.clearHistory()
        saveState()
    }

    func duplicateTemplate(_ item: TemplateItem) {
        if item.url == fileURL { saveNow() }
        guard let fresh = library.items.first(where: { $0.url == item.url }) ?? Optional(item),
              library.duplicate(fresh) != nil else { return }
        status = "Çoğaltıldı: \(item.document.name)"
    }

    func renameTemplate(_ item: TemplateItem, to name: String) {
        let wasCurrent = item.url == fileURL
        if wasCurrent { saveNow() }
        let source = library.items.first(where: { $0.url == item.url }) ?? item
        if wasCurrent { persistCounter() }
        guard let r = library.rename(source, to: name) else { return }
        printState.renamePath(from: item.url.path, to: r.url.path)
        saveState()
        if wasCurrent { load(doc: r.doc, url: r.url) }
    }

    func deleteTemplate(_ item: TemplateItem) {
        let wasCurrent = item.url == fileURL
        if wasCurrent {
            saveTask?.cancel()
            saveGeneration += 1
            isDirty = false
        }
        library.trash(item)
        if wasCurrent {
            if let next = library.items.first { load(doc: next.document, url: next.url) }
            else { load(doc: .sample(), url: nil) }
        }
    }

    func open() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [labelType, .json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let doc = try LabelFile.decode(Data(contentsOf: url))
            load(doc: doc, url: url)
            status = "Açıldı: \(url.lastPathComponent)"
        } catch {
            status = "Açılamadı: \(error.localizedDescription)"
        }
    }

    func save() {
        if mode == .cargo {
            status = "Kargo işi şablon olarak kaydedilmez"
            return
        }
        guard let url = fileURL else { return saveAs() }
        write(to: url)
    }

    func saveAs() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [labelType]
        panel.nameFieldStringValue = document.name + "." + LabelFile.fileExtension
        guard panel.runModal() == .OK, let url = panel.url else { return }
        write(to: url)
    }

    /// Bekleyen değişiklik varsa hemen yaz. Gecikmiş kayıt görevini geçersiz kılar.
    func saveNow() {
        saveTask?.cancel()
        saveGeneration += 1
        guard isDirty, let url = fileURL else { return }
        write(to: url)
    }

    private func documentChanged() {
        guard fileURL != nil, !loading else { return }
        isDirty = true
        saveGeneration += 1
        let generation = saveGeneration
        let url = fileURL
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            guard !Task.isCancelled, let self else { return }
            guard self.saveGeneration == generation, self.isDirty, let target = url, self.fileURL == target else { return }
            self.write(to: target)
        }
    }

    private func write(to url: URL) {
        do {
            try LabelFile.encode(document).write(to: url, options: .atomic)
            fileURL = url
            isDirty = false
            library.reload()
            status = "Kaydedildi: \(url.lastPathComponent)"
        } catch {
            status = "Kaydedilemedi: \(error.localizedDescription)"
        }
    }

    // MARK: - Yazdırma

    /// Kullanıcının seçimi. Argox olmayan kuyruk da seçilebilir; uyarı popover'da gösterilir.
    func chooseQueue(_ id: String) {
        selectedQueue = id
        UserDefaults.standard.set(id, forKey: Self.queueKey)
        UserDefaults.standard.set(true, forKey: Self.queueExplicitKey)
        applyLanguageSuggestion()
    }

    var selectedQueueWarnsPPLB: Bool {
        guard let queue = selectedQueue else { return false }
        return QueueSelection.warnsRawPPLB(queue: queue, virtualID: VirtualPrinter.queueID)
    }

    func refreshQueues() {
        Task {
            let outcome: Result<[PrinterQueue], Error> = await Task.detached {
                Result { try CUPSPrinter.queues() }
            }.value
            if snapshotLockQueues { return }
            let explicit = UserDefaults.standard.bool(forKey: Self.queueExplicitKey)
            let saved = UserDefaults.standard.string(forKey: Self.queueKey)
            switch outcome {
            case .failure(let error):
                queueListError = error.localizedDescription
                status = "Yazıcı listesi alınamadı: \(error.localizedDescription)"
                // Liste yokken otomatik seçim Argox olmayan kuyrukta kalmasın.
                if !explicit {
                    selectedQueue = VirtualPrinter.queueID
                    UserDefaults.standard.set(VirtualPrinter.queueID, forKey: Self.queueKey)
                }
                applyLanguageSuggestion()
            case .success(let list):
                queueListError = nil
                queues = list
                let resolved = QueueSelection.resolve(
                    cupsNames: list.map(\.name),
                    virtualID: VirtualPrinter.queueID,
                    current: saved,
                    explicit: explicit
                )
                selectedQueue = resolved
                if !explicit {
                    UserDefaults.standard.set(resolved, forKey: Self.queueKey)
                }
                applyLanguageSuggestion()
            }
        }
    }

    /// Açık seçim yoksa kuyruk adındaki PPLA/PPLB önerisini uygular.
    private func applyLanguageSuggestion() {
        guard !languageExplicit else { return }
        let suggested = PrinterLanguage.suggested(queueName: selectedQueue)
        guard suggested != printerLanguage else { return }
        applyingLanguageSuggestion = true
        printerLanguage = suggested
        applyingLanguageSuggestion = false
    }

    /// PPLB komut biçimi aynı kalır. PPLA'da KI, grafik indirmesinden önce ve yalnızca tür değişince eklenir.
    /// Koparma açıkken kurulum bloğu ilk `FFFF<CR>` sonrasına, ilk `<STX>L<CR>` öncesine bir kez konur.
    /// Kapalıyken PPLA işine ek komut gitmez. KI varsa işin en başında kalır.
    private func encodeJob(_ labels: [(bitmap: MonoBitmap, copies: Int)], doc: LabelDocument, queue: String?) -> (data: Data, mediaToCommit: (String, PrintMedia)?) {
        switch printerLanguage {
        case .pplb:
            return (PPLBEncoder(settings: doc.printSettings).job(labels, setup: pplbSetup(doc)), nil)
        case .ppla:
            var job = PPLAEncoder(imageFormat: pplaImageFormat).job(labels, setup: pplaSetup(doc))
            job = PPLAStopPosition.prefix(job, enabled: tearEnabled, extraMM: tearMM, labelHeightMM: doc.heightMM)
            let media = doc.printSettings.media
            guard let queue else {
                return (PPLATransferSession.prefix(job, with: media.pplaCommand), nil)
            }
            let command = transferSession.commandIfNeeded(printerID: queue, media: media)
            let commit: (String, PrintMedia)? = command == nil ? nil : (queue, media)
            return (PPLATransferSession.prefix(job, with: command), commit)
        }
    }

    /// Bitmap boyutu etiketin kendisidir. Konum `1Y` sütun/satırına eklenir.
    private func pplaSetup(_ doc: LabelDocument) -> PPLAEncoder.Setup {
        var setup = PPLAEncoder.Setup(document: doc)
        let shift = currentShift
        setup.offsetXDots = PrintPlacement.columnDots(labelWidthMM: doc.widthMM, shift: shift, dpi: doc.dpi)
            + Units.dots(doc.printSettings.offsetXmm, dpi: doc.dpi)
        setup.offsetYDots = PrintPlacement.pplaRowDots(
            templateYDots: Units.dots(doc.printSettings.offsetYmm, dpi: doc.dpi),
            fineYMM: shift.yMM,
            dpi: doc.dpi
        )
        return setup
    }

    /// PPLB `R` aynı noktayı taşır. Komut biçimi değişmez; bitmap kırpılmaz.
    private func pplbSetup(_ doc: LabelDocument) -> PPLBEncoder.Setup {
        var setup = PPLBEncoder.Setup(document: doc)
        let shift = currentShift
        setup.offsetXDots = PrintPlacement.columnDots(labelWidthMM: doc.widthMM, shift: shift, dpi: doc.dpi)
            + Units.dots(doc.printSettings.offsetXmm, dpi: doc.dpi)
        setup.offsetYDots = PrintPlacement.pplbRowDots(
            templateYDots: Units.dots(doc.printSettings.offsetYmm, dpi: doc.dpi),
            fineYMM: shift.yMM,
            dpi: doc.dpi
        )
        return setup
    }

    /// Zorunlu olup boş alanlar (Yazdır devre dışı, form kırmızı çerçeve).
    var missingRequired: [TemplateField] {
        mode == .cargo ? [] : document.missingRequiredFields(values: formValues)
    }

    var canPrint: Bool {
        if mode == .cargo {
            return selectedQueue != nil && !isPrinting && cargoLoaded
        }
        return selectedQueue != nil && !isPrinting && missingRequired.isEmpty
    }

    /// Belgeyi `labelCount` adet (seri numarası artarak) basar.
    func printCurrent(count override: Int? = nil) {
        guard !isPrinting else { return }
        guard let queue = selectedQueue else {
            status = PrinterError.noPrinterSelected.localizedDescription
            return
        }
        if mode == .cargo {
            guard cargoLoaded else {
                status = "Önce kargo PDF'i bırak"
                return
            }
            let doc = cargoDocument
            let count = max(1, override ?? cargoCount)
            isPrinting = true
            printProgress = (0, count)
            lastSentCount = nil
            status = "Hazırlanıyor…"
            printTask = Task { [weak self] in
                await self?.runPrint(doc: doc, queue: queue, count: count, start: 1, values: [:], path: nil, form: [:], dateOffset: nil)
            }
            return
        }
        if let first = missingRequired.first {
            status = "Zorunlu alan boş: \(first.label)"
            return
        }
        let doc = document
        let count = max(1, override ?? labelCount)
        let start = counterStart
        let values = doc.templateValues(overrides: formValues)
        let path = fileURL?.path
        let form = formValues
        let dateOffset = mode == .quick ? quickOffsetDays : nil

        isPrinting = true
        printProgress = (0, count)
        lastSentCount = nil
        status = "Hazırlanıyor…"
        printTask = Task { [weak self] in
            await self?.runPrint(doc: doc, queue: queue, count: count, start: start, values: values, path: path, form: form, dateOffset: dateOffset)
        }
    }

    func cancelPrint() {
        printTask?.cancel()
        status = "İptal ediliyor…"
    }

    /// Toplu Bas. `onlySelected` tek satırdır (eski hızlı basım).
    func printBatch(onlySelected: Bool) {
        guard !isPrinting else { return }
        guard let queue = selectedQueue else {
            status = PrinterError.noPrinterSelected.localizedDescription
            return
        }
        let chosen: [BatchRow]
        if onlySelected {
            let id = batchRowID ?? batchRows.first?.id
            chosen = batchRows.filter { $0.id == id }
        } else {
            chosen = batchRows
        }
        guard !chosen.isEmpty else { status = "Basılacak satır yok"; return }
        let doc = document
        let path = fileURL?.path
        batchHold = true
        isPrinting = true
        status = "Hazırlanıyor…"
        printTask = Task { [weak self] in
            guard let self else { return }
            var start = self.counterStart
            for (index, row) in chosen.enumerated() {
                if Task.isCancelled {
                    self.status = "İptal edildi"
                    break
                }
                self.status = "Satır \(index + 1)/\(chosen.count) · \(row.productName)"
                self.apply(row)
                let values = doc.templateValues(overrides: self.formValues)
                await self.runPrint(
                    doc: doc, queue: queue, count: row.labelCount, start: start,
                    values: values, path: path, form: self.formValues, dateOffset: row.offsetDays
                )
                start = self.counterStart
            }
            self.batchHold = false
            self.isPrinting = false
            self.printProgress = nil
            if !Task.isCancelled, self.status.hasPrefix("Satır") || self.status.hasPrefix("Gönder") || self.status.hasPrefix("Sanal") {
                self.status = "\(chosen.reduce(0) { $0 + $1.labelCount }) etiket sıraya alındı"
            }
        }
    }

    func apply(_ row: BatchRow) {
        batchRowID = row.id
        if !row.productName.isEmpty { formValues["urun"] = row.productName }
        formValues["var"] = row.variation
        quickOffsetDays = row.offsetDays
        labelCount = row.labelCount
        render()
    }

    private func persistBatch() {
        guard !suppressBatch else { return }
        printState.rememberBatch(BatchJob(templatePath: fileURL?.path ?? printState.batch?.templatePath ?? "", rows: batchRows))
        saveState()
    }

    private func runPrint(doc: LabelDocument, queue: String, count: Int, start: Int, values: [String: String], path: String?, form: [String: String], dateOffset: Int?) async {
        defer {
            if !batchHold {
                isPrinting = false
                printProgress = nil
            }
        }
        do {
            let pagePlan = pdfPagesToPrint(doc)
            let total = count * pagePlan.count
            var labels: [(bitmap: MonoBitmap, copies: Int)] = []
            let now = Date()
            var step = 0
            for i in 0..<count {
                if Task.isCancelled { status = "İptal edildi"; return }
                for page in pagePlan {
                    if Task.isCancelled { status = "İptal edildi"; return }
                    let ctx = TemplateContext(
                        values: values, counter: start + i, date: now, dateOffsetDays: dateOffset,
                        sequence: i + 1, quantity: count
                    )
                    let out = try renderer.render(doc, context: ctx, pdfPage: page)
                    labels.append((out.mono, doc.printSettings.copies))
                    step += 1
                    printProgress = (step, total)
                    await Task.yield()
                }
            }
            let encoded = encodeJob(labels, doc: doc, queue: queue)
            let data = encoded.data

            let labelTotal = max(count, labels.count)
            if VirtualPrinter.isVirtual(queue) {
                guard saveVirtual(data, firstLabel: labels.first?.bitmap, templateName: doc.name, dpi: doc.dpi, summary: "\(labelTotal) etiket") else { return }
                commitMedia(encoded.mediaToCommit)
                printSucceeded(doc: doc, count: count, printed: labelTotal, start: start, path: path, form: form)
            } else {
                status = "Gönderiliyor…"
                let accepted = await deliver(data, to: queue)
                if accepted {
                    commitMedia(encoded.mediaToCommit)
                    printSucceeded(doc: doc, count: count, printed: labelTotal, start: start, path: path, form: form)
                }
            }
        } catch {
            status = "Çizim hatası: \(error.localizedDescription)"
        }
    }

    private func commitMedia(_ pending: (String, PrintMedia)?) {
        guard let pending else { return }
        transferSession.noteSent(printerID: pending.0, media: pending.1)
    }

    /// Çok sayfalı PDF'de her sayfa bir etikettir. Bayrak kapalıysa seçili sayfa basılır.
    private func pdfPagesToPrint(_ doc: LabelDocument) -> [Int?] {
        let image = doc.elements.compactMap { element -> ImageContent? in
            guard !element.isHidden, case .image(let image) = element.content, ImageKind.isPDF(image.data), image.printAllPages else {
                return nil
            }
            return image
        }.first
        guard let image else { return [nil] }
        let pages = PDFPlacement.pages(count: PDFPages.pageCount(image.data), selected: image.pageIndex, allPages: true)
        if pages.count < 2 { return [nil] }
        return pages.map { Optional($0) }
    }

    private func printSucceeded(doc: LabelDocument, count: Int, printed: Int, start: Int, path: String?, form: [String: String]) {
        if doc.usesCounter { counterStart = start + count }
        if let path {
            printState.record(PrintRecord(
                templateName: doc.name, templatePath: path, count: count, values: form,
                counterStart: doc.usesCounter ? start : nil,
                productName: form["urun"].flatMap { $0.isEmpty ? nil : $0 },
                variation: form["var"].flatMap { $0.isEmpty ? nil : $0 }
            ))
            if doc.usesCounter { printState.setCounter(start + count, for: path) }
            printState.remember(values: form, fields: doc.fields, for: path)
            saveState()
        }
        if mode == .quick { persistQuick() }
        lastSentCount = printed
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            self?.lastSentCount = nil
        }
    }

    /// Geçmiş satırından tekrar bas: şablonu aç, alan değerlerini ve adedi geri yükle (baskıyı başlatmaz).
    /// `serial`: kayıtta seri varsa kullanıcının seçimi; yoksa `nil` (sorulmaz, sayaca dokunulmaz).
    func restore(_ record: PrintRecord, serial choice: Reprint.SerialChoice? = nil) {
        guard let item = library.items.first(where: { $0.url.path == record.templatePath }) else {
            status = "Şablon bulunamadı: \(record.templateName)"
            return
        }
        loadTemplate(item)
        formValues = item.document.initialFormValues().merging(record.values) { _, new in new }
        labelCount = record.count
        if let choice, let start = Reprint.counterStart(record: record, choice: choice) {
            counterStart = start
        }
        mode = .print
    }

    /// Diyalog metni için: açık şablonun güncel sayacı, değilse `state.json`'daki değer.
    func currentCounter(for record: PrintRecord) -> Int {
        if fileURL?.path == record.templatePath { return counterStart }
        return printState.counter(for: record.templatePath) ?? 1
    }

    func stepPreview(_ delta: Int) {
        previewIndex = min(max(previewIndex + delta, 0), max(0, labelCount - 1))
    }

    /// Tasarla modundaki "Test baskısı": tek etiket.
    func printTest() { printCurrent(count: 1) }

    /// İki "TEAR TEST" etiketi. İlkinde durma, ikinciden önce geri besleme görülsün.
    func printTearTest() {
        guard !isPrinting else { return }
        guard let queue = selectedQueue else {
            status = PrinterError.noPrinterSelected.localizedDescription
            return
        }
        guard printerLanguage == .ppla else {
            status = "Koparma testi PPLA ister"
            return
        }
        let doc = activeDocument
        let bitmap = TearTestPattern.bitmap(widthMM: doc.widthMM, heightMM: doc.heightMM, dpi: doc.dpi)
        isPrinting = true
        printProgress = (0, 2)
        status = "Gönderiliyor…"
        Task { [weak self] in
            guard let self else { return }
            defer {
                self.isPrinting = false
                self.printProgress = nil
            }
            let encoded = self.encodeJob([(bitmap, 1), (bitmap, 1)], doc: doc, queue: queue)
            if VirtualPrinter.isVirtual(queue) {
                if self.saveVirtual(encoded.data, firstLabel: bitmap, templateName: "koparma-test", dpi: doc.dpi, summary: "2 koparma testi") {
                    self.commitMedia(encoded.mediaToCommit)
                }
                return
            }
            let accepted = await self.deliver(encoded.data, to: queue)
            if accepted {
                self.commitMedia(encoded.mediaToCommit)
                self.status = "2 koparma testi gönderildi"
            }
        }
    }

    /// Sanal yazıcı: PPLB baytlarını `.prn`, ilk etiketin 1-bit önizlemesini aynı adla `.png` olarak kaydeder, Finder'da gösterir.
    @discardableResult
    private func saveVirtual(_ data: Data, firstLabel: MonoBitmap?, templateName: String, dpi: Int, summary: String) -> Bool {
        do {
            let base = OutputNaming.fileBase(date: Date(), templateName: templateName)
            let prnURL = try VirtualPrinter.save(data, baseName: base)
            var urls = [prnURL]
            if let bmp = firstLabel, let png = bmp.pngData(dpi: dpi) {
                let pngURL = prnURL.deletingPathExtension().appendingPathExtension("png")
                try png.write(to: pngURL, options: .atomic)
                urls.append(pngURL)
            }
            let hexURL = prnURL.deletingPathExtension().appendingPathExtension("hex.txt")
            try HexDump.text(data).write(to: hexURL, atomically: true, encoding: .utf8)
            urls.append(hexURL)
            NSWorkspace.shared.activateFileViewerSelecting(urls)
            status = "\(summary) sanal yazıcıya kaydedildi → \(prnURL.lastPathComponent) (\(printerLanguage.title), \(data.count) bayt)"
            return true
        } catch {
            status = "Sanal yazıcı hatası: \(error.localizedDescription)"
            return false
        }
    }

    /// Hata ayıklama: üretilen PPLB işini dosyaya kaydet (hex editörde incelemek için).
    func exportPRN() {
        let doc = activeDocument
        guard let out = try? renderer.render(doc, context: templateContext(counter: counterStart)) else { return }
        let data = encodeJob([(out.mono, 1)], doc: doc, queue: nil).data
        let panel = NSSavePanel()
        panel.nameFieldStringValue = doc.name + ".prn"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try? data.write(to: url)
        status = "PRN kaydedildi (\(data.count) bayt)"
    }

    /// Ham komut. `verbatim` satır sonuna dokunmaz (PPLA `<STX>` / CR dizileri).
    func sendRawText(_ text: String, crlf: Bool, verbatim: Bool) {
        guard let queue = selectedQueue else {
            status = PrinterError.noPrinterSelected.localizedDescription
            return
        }
        let data: Data
        if verbatim {
            data = Data(text.utf8)
        } else {
            var normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
            if crlf { normalized = normalized.replacingOccurrences(of: "\n", with: "\r\n") }
            if !normalized.hasSuffix(crlf ? "\r\n" : "\n") { normalized += crlf ? "\r\n" : "\n" }
            data = Data(normalized.utf8)
        }
        if VirtualPrinter.isVirtual(queue) {
            saveVirtual(data, firstLabel: nil, templateName: "konsol", dpi: activeDocument.dpi, summary: "Ham komut")
            return
        }
        isPrinting = true
        status = "Gönderiliyor…"
        Task { [weak self] in
            _ = await self?.deliver(data, to: queue)
            self?.isPrinting = false
        }
    }

    /// `lp` çıkış 0 tek başına başarı değildir. İş kimliği ayrıştırılır, `lpstat` kısa süre yoklanır.
    /// Kuyruğa alındı veya tamamlandıysa `true` (seri sayacı ilerler). Durdu / iptal / kimlik yoksa `false`.
    @discardableResult
    private func deliver(_ data: Data, to queue: String) async -> Bool {
        let submitted: Result<CUPSSubmission, Error> = await Task.detached {
            Result { try CUPSPrinter.sendRaw(data, to: queue) }
        }.value
        switch submitted {
        case .failure(let err):
            status = "Baskı hatası: \(err.localizedDescription)"
            return false
        case .success(let submission):
            lastJobID = submission.jobID
            lastJobState = submission.jobID == nil ? .unknown : .queued
            status = CUPSJobStatus.message(state: lastJobState ?? .unknown, jobID: submission.jobID, queue: queue)
            await Task.yield()
            let final: CUPSJobState
            var note: String?
            if let id = submission.jobID {
                let polled = await Task.detached { CUPSPrinter.pollJob(id, queue: queue) }.value
                final = polled.state
                note = polled.note
            } else {
                final = .unknown
                note = submission.output.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            // Kimlik var ama lpstat işi henüz listelemediyse kuyruğa alındı say.
            // lp çıkış kodu tek başına başarı değil; kimlik yoksa başarı yok.
            let resolved: CUPSJobState = (final == .unknown && submission.jobID != nil && (note ?? "").isEmpty) ? .queued : final
            lastJobState = resolved
            var line = CUPSJobStatus.message(state: resolved, jobID: submission.jobID, queue: queue)
            if resolved != .queued && resolved != .completed, let note, !note.isEmpty {
                line += " — \(note)"
            }
            status = line
            return resolved == .queued || resolved == .completed
        }
    }

    // MARK: - Klavye, pano, yedek

    private func installKeys() {
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            MainActor.assumeIsolated {
                self?.consumeKey(event) ?? event
            }
        }
    }

    private func editingText() -> Bool {
        guard let responder = NSApp.keyWindow?.firstResponder else { return false }
        return responder is NSTextView || responder is NSTextField
    }

    private func consumeKey(_ event: NSEvent) -> NSEvent? {
        guard mode == .design, !editingText() else { return event }
        let responder = NSApp.keyWindow?.firstResponder
        if responder is NSTableView || responder is NSOutlineView { return event }
        let step = event.modifierFlags.contains(.shift) ? 5.0 : 0.5
        switch event.keyCode {
        case 123: nudge(dx: -step, dy: 0); return nil
        case 124: nudge(dx: step, dy: 0); return nil
        case 125: nudge(dx: 0, dy: step); return nil
        case 126: nudge(dx: 0, dy: -step); return nil
        default: return event
        }
    }

    private static let pasteType = NSPasteboard.PasteboardType("com.kaidept.kailabel.elements")

    func copySelection() {
        if editingText() {
            NSApp.sendAction(#selector(NSText.copy(_:)), to: nil, from: nil)
            return
        }
        let ids = activeIDs()
        let els = document.elements.filter { ids.contains($0.id) }
        guard !els.isEmpty, let data = try? JSONEncoder().encode(els) else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setData(data, forType: Self.pasteType)
        status = "\(els.count) öğe kopyalandı"
    }

    func cutSelection() {
        if editingText() {
            NSApp.sendAction(#selector(NSText.cut(_:)), to: nil, from: nil)
            return
        }
        copySelection()
        deleteSelected()
    }

    func pasteSelection() {
        if editingText() {
            NSApp.sendAction(#selector(NSText.paste(_:)), to: nil, from: nil)
            return
        }
        guard let data = NSPasteboard.general.data(forType: Self.pasteType),
              let els = try? JSONDecoder().decode([LabelElement].self, from: data), !els.isEmpty else { return }
        var copies = els.map { el -> LabelElement in
            var copy = el
            copy.id = UUID()
            copy.frame.x += 2
            copy.frame.y += 2
            copy.name += " kopya"
            return copy
        }
        ElementGroup.rekey(&copies)
        undoAction = "Yapıştır"
        document.elements.append(contentsOf: copies)
        undoAction = "Düzenle"
        syncingSelection = true
        selectedIDs = Set(copies.map(\.id))
        selection = copies.last?.id
        syncingSelection = false
    }

    func addStarterGuide() {
        if library.items.contains(where: { $0.document.name == LabelDocument.starterGuide().name }) {
            status = "Başlangıç rehberi zaten var. Üzerine yazılmadı."
            if let item = library.items.first(where: { $0.document.name == LabelDocument.starterGuide().name }) {
                load(doc: item.document, url: item.url)
                mode = .design
            }
            return
        }
        guard let made = library.create(LabelDocument.starterGuide()) else {
            status = "Rehber eklenemedi"
            return
        }
        load(doc: made.doc, url: made.url)
        mode = .design
        status = "Başlangıç rehberi eklendi"
    }

    func exportCurrentTemplate() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [labelType]
        panel.nameFieldStringValue = document.name + "." + LabelFile.fileExtension
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try LabelFile.encode(document).write(to: url, options: .atomic)
            status = "Şablon dışa aktarıldı"
        } catch {
            status = "Dışa aktarma hatası: \(error.localizedDescription)"
        }
    }

    func importTemplate() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [labelType, .json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        openExternal(url)
    }

    func adoptImported(_ doc: LabelDocument) {
        let exists = library.items.contains { $0.document.name == doc.name }
        var incoming = doc
        if exists {
            switch conflictAlert(name: doc.name) {
            case .cancel: return
            case .overwrite:
                if let item = library.items.first(where: { $0.document.name == doc.name }) {
                    try? library.write(doc, to: item.url)
                    library.reload()
                    load(doc: doc, url: item.url)
                    status = "Şablon güncellendi"
                    return
                }
            case .copy:
                incoming.name = doc.name + " kopya"
            }
        }
        guard let made = library.create(incoming) else { return }
        load(doc: made.doc, url: made.url)
        status = "Şablon içe aktarıldı"
    }

    func exportBackup() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.zip]
        panel.nameFieldStringValue = "kai-lab-label-yedek.zip"
        guard panel.runModal() == .OK, let dest = panel.url else { return }
        let stage = FileManager.default.temporaryDirectory.appendingPathComponent("kailabel-yedek-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: stage) }
        do {
            var templates: [(String, Data)] = []
            for item in library.items {
                templates.append((item.document.name, try LabelFile.encode(item.document)))
            }
            let catalog = try JSONEncoder().encode(catalog)
            let state = try PrintState.encoder().encode(printState)
            try BackupLayout.write(BackupLayout.Tree(templates: templates, catalog: catalog, state: state), to: stage)
            if FileManager.default.fileExists(atPath: dest.path) { try FileManager.default.removeItem(at: dest) }
            try Self.zip(stage, to: dest)
            status = "Yedek kaydedildi"
        } catch {
            status = "Yedek hatası: \(error.localizedDescription)"
        }
    }

    func importBackup() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.zip]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let dest = FileManager.default.temporaryDirectory.appendingPathComponent("kailabel-geri-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dest) }
        do {
            try Self.unzip(url, to: dest)
            let tree = try BackupLayout.read(from: Self.backupRoot(dest))
            var policy: Conflict?
            for item in tree.templates {
                guard let doc = try? LabelFile.decode(item.data) else { continue }
                var incoming = doc
                if library.items.contains(where: { $0.document.name == doc.name }) {
                    if policy == nil { policy = conflictAlert(name: doc.name + " (tüm çakışmalar)") }
                    switch policy ?? .cancel {
                    case .cancel: return
                    case .overwrite:
                        if let old = library.items.first(where: { $0.document.name == doc.name }) {
                            try? library.write(doc, to: old.url)
                        }
                        continue
                    case .copy:
                        incoming.name = doc.name + " kopya"
                    }
                }
                _ = library.create(incoming)
            }
            library.reload()
            if let catalogData = tree.catalog, let loaded = try? JSONDecoder().decode(ProductCatalog.self, from: catalogData) {
                catalog = loaded
                try? catalog.save()
            }
            if let stateData = tree.state, let loaded = try? PrintState.decoder().decode(PrintState.self, from: stateData) {
                printState = loaded
                saveState()
                loadShiftForSelectedQueue()
                if let job = loaded.batch, !job.rows.isEmpty {
                    suppressBatch = true
                    batchRows = job.rows
                    batchRowID = job.rows.first?.id
                    suppressBatch = false
                }
            }
            status = "Yedek geri yüklendi"
        } catch {
            status = "Geri yükleme hatası: \(error.localizedDescription)"
        }
    }

    private enum Conflict { case overwrite, copy, cancel }

    private func conflictAlert(name: String) -> Conflict {
        let alert = NSAlert()
        alert.messageText = "“\(name)” zaten var"
        alert.informativeText = "Üzerine yazmak mevcut şablonu değiştirir. Kopya yeni bir dosya açar."
        alert.addButton(withTitle: "Üzerine yaz")
        alert.addButton(withTitle: "Kopya oluştur")
        alert.addButton(withTitle: "Vazgeç")
        switch alert.runModal() {
        case .alertFirstButtonReturn: return .overwrite
        case .alertSecondButtonReturn: return .copy
        default: return .cancel
        }
    }

    private static func zip(_ folder: URL, to dest: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        process.arguments = ["-c", "-k", "--sequesterRsrc", folder.path, dest.path]
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw CocoaError(.fileWriteUnknown) }
    }

    private static func backupRoot(_ dest: URL) -> URL {
        let direct = dest.appendingPathComponent(BackupLayout.templatesFolder)
        if FileManager.default.fileExists(atPath: direct.path) { return dest }
        let kids = (try? FileManager.default.contentsOfDirectory(at: dest, includingPropertiesForKeys: nil)) ?? []
        for kid in kids where FileManager.default.fileExists(atPath: kid.appendingPathComponent(BackupLayout.templatesFolder).path) {
            return kid
        }
        return dest
    }

    private static func unzip(_ file: URL, to dest: URL) throws {
        try FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        process.arguments = ["-x", "-k", file.path, dest.path]
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw CocoaError(.fileReadUnknown) }
    }

    func prepareDesignSnapshot() {
        suppressBatch = true
        catalog = ProductCatalog(items: [
            ProductCatalog.Item(name: "KESTANE IHLAMUR", variations: ["450GR.", "850GR."]),
            ProductCatalog.Item(name: "IHLAMUR", variations: ["20'li"]),
            ProductCatalog.Item(name: "KEKİK BALI", variations: ["450GR."]),
            ProductCatalog.Item(name: "ÇİÇEK BALI", variations: ["250GR."]),
            ProductCatalog.Item(name: "YAYLA BALI", variations: ["850GR."]),
            ProductCatalog.Item(name: "ÇAM BALI", variations: ["450GR."]),
            ProductCatalog.Item(name: "SEDİR BALI", variations: ["450GR."])
        ])
        var guide = LabelDocument.starterGuide()
        guide.fields.insert(TemplateField(
            id: "bal",
            label: "Bal çeşidi",
            kind: .choice,
            defaultValue: "K. IHLAMUR BALI",
            options: ["K. IHLAMUR BALI", "KEKİK BALI", "ÇİÇEK BALI", "KESTANE"],
            remember: true
        ), at: 0)
        replaceDocumentForSnapshot(guide)
        formValues = ["urun": "KESTANE IHLAMUR", "var": "850GR."]
        if let id = document.elements.first?.id { selectOnly(id) }
        mode = .design
        suppressBatch = false
    }

    func prepareBatchSnapshot() {
        prepareDesignSnapshot()
        mode = .quick
        suppressBatch = true
        batchRows = [
            BatchRow(productName: "KESTANE IHLAMUR", variation: "850GR.", count: 2, offsetDays: 730),
            BatchRow(productName: "IHLAMUR", variation: "20'li", count: 1, offsetDays: 365)
        ]
        batchRowID = batchRows.first?.id
        suppressBatch = false
        if let row = batchRows.first { apply(row) }
        showShiftGuide = false
    }

    func toggleGrid() {
        gridSnap.toggle()
        status = gridSnap ? "Izgara yapışması açık" : "Izgara yapışması kapalı"
    }

    func groupSelection() {
        var elements = document.elements
        guard ElementGroup.group(&elements, ids: activeIDs()) != nil else {
            status = "Grup için en az iki öğe seç"
            return
        }
        undoAction = "Grupla"
        document.elements = elements
        undoAction = "Düzenle"
        status = "Gruplandı"
    }

    func ungroupSelection() {
        var elements = document.elements
        ElementGroup.ungroup(&elements, ids: activeIDs())
        undoAction = "Grubu çöz"
        document.elements = elements
        undoAction = "Düzenle"
    }

    func prepareDrag(touching id: UUID) -> [UUID: MMRect] {
        if !selectedIDs.contains(id) { selectOnly(id) }
        let ids = ElementGroup.expanded(selectedIDs.union([id]), in: document.elements, includeLocked: true)
        syncingSelection = true
        selectedIDs = ids
        selection = id
        syncingSelection = false
        var origins: [UUID: MMRect] = [:]
        for el in document.elements where ids.contains(el.id) && !el.isLocked {
            origins[el.id] = el.frame
        }
        return origins
    }

    func addShape(_ style: RectStyle) {
        var el = LabelElement.make(.rect, in: document)
        if case .rect(var rc) = el.content {
            rc.style = style
            rc.filled = false
            rc.cornerRadiusMM = style == .rounded ? 2 : 0
            rc.thicknessMM = style == .frame ? 0.4 : 0.5
            el.content = .rect(rc)
            el.name = style.title
        }
        undoAction = "Ekle"
        document.elements.append(el)
        undoAction = "Düzenle"
        selection = el.id
    }

    func reprint(_ record: PrintRecord, serial choice: Reprint.SerialChoice? = nil) {
        restore(record, serial: choice)
        guard fileURL?.path == record.templatePath else { return }
        printCurrent()
    }

    func printCalibrationPattern() {
        guard !isPrinting else { return }
        guard let queue = selectedQueue else {
            status = PrinterError.noPrinterSelected.localizedDescription
            return
        }
        let source = activeDocument
        var pattern = CalibrationPattern.document(
            widthMM: source.widthMM,
            heightMM: source.heightMM,
            gapMM: source.gapMM,
            density: source.printSettings.density,
            offsetXmm: source.printSettings.offsetXmm,
            offsetYmm: source.printSettings.offsetYmm
        )
        pattern.printSettings.media = source.printSettings.media
        isPrinting = true
        printProgress = (0, 1)
        status = "Kalibrasyon deseni…"
        printTask = Task { [weak self] in
            await self?.runPrint(doc: pattern, queue: queue, count: 1, start: 1, values: [:], path: nil, form: [:], dateOffset: nil)
        }
    }

    /// İlk açılış turu, pencere hazır olunca ve başka sheet yokken.
    private var onboardingQueued = false

    var activeSheet: AppSheet? {
        if showConsole { return .console }
        if showCatalog { return .catalog }
        if showCalibration { return .calibration }
        if showShortcuts { return .shortcuts }
        if showAbout { return .about }
        if showWhatsNew { return .whatsNew }
        if showOnboarding { return .onboarding }
        return nil
    }

    func queueOnboardingIfNeeded() {
        guard ProcessInfo.processInfo.environment["KAILABEL_SNAPSHOT_DIR"] == nil else { return }
        guard !UserDefaults.standard.bool(forKey: Self.onboardingKey) else { return }
        onboardingQueued = true
    }

    func presentQueuedOnboarding() {
        guard onboardingQueued else { return }
        guard !UserDefaults.standard.bool(forKey: Self.onboardingKey) else {
            onboardingQueued = false
            return
        }
        guard activeSheet == nil else { return }
        onboardingQueued = false
        onboardingPage = 0
        showOnboarding = true
    }

    /// Aynı anda tek sheet. Diğerleri kapanır; tur açıksa kuyruğa alınır.
    func present(_ sheet: AppSheet) {
        if sheet != .onboarding, showOnboarding || onboardingQueued {
            onboardingQueued = !UserDefaults.standard.bool(forKey: Self.onboardingKey)
        }
        showConsole = sheet == .console
        showCatalog = sheet == .catalog
        showCalibration = sheet == .calibration
        showShortcuts = sheet == .shortcuts
        showAbout = sheet == .about
        showWhatsNew = sheet == .whatsNew
        showOnboarding = sheet == .onboarding
        if sheet == .onboarding {
            onboardingQueued = false
        }
    }

    func dismissActiveSheet() {
        showConsole = false
        showCatalog = false
        showCalibration = false
        showShortcuts = false
        showAbout = false
        showWhatsNew = false
        showOnboarding = false
        guard onboardingQueued else { return }
        DispatchQueue.main.async { [weak self] in
            self?.presentQueuedOnboarding()
        }
    }

    func presentWhatsNew() {
        if snapshotPage != nil {
            snapshotPage = .whatsNew
        } else {
            present(.whatsNew)
        }
    }

    /// Seçili metin, barkod veya QR'ye yer tutucu yazar. Form alanı gerekiyorsa ekler.
    func insertPlaceholder(_ name: String) {
        let snippet = "{{\(name)}}"
        if let id = selection, let i = document.elements.firstIndex(where: { $0.id == id }) {
            switch document.elements[i].content {
            case .text(var text):
                text.text = text.text.isEmpty ? snippet : text.text + " " + snippet
                document.elements[i].content = .text(text)
            case .barcode(var code):
                code.value = code.value.isEmpty ? snippet : code.value + snippet
                document.elements[i].content = .barcode(code)
            case .qr(var code):
                code.value = code.value.isEmpty ? snippet : code.value + snippet
                document.elements[i].content = .qr(code)
            default:
                addPlaceholderElement(snippet)
            }
        } else {
            addPlaceholderElement(snippet)
        }
        if let spec = PlaceholderCatalog.token(name), spec.asksUser,
           !document.fields.contains(where: { $0.id == name }) {
            document.fields.append(TemplateField(
                id: name, label: spec.title, kind: spec.fieldKind, defaultValue: ""
            ))
        }
    }

    private func addPlaceholderElement(_ snippet: String) {
        let el = LabelElement(
            name: snippet,
            frame: MMRect(x: 5, y: 5, width: min(40, document.widthMM - 10), height: 8),
            content: .text(TextContent(text: snippet))
        )
        undoAction = "Ekle"
        document.elements.append(el)
        undoAction = "Düzenle"
        selection = el.id
    }

    func openReleases() {
        NSWorkspace.shared.open(AppRelease.releasesURL)
    }

    func refreshUpdateOffer() {
        guard checksForUpdates else { updateOffer = nil; return }
        let local = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? AppRelease.marketingVersion
        Task { [weak self] in
            let offer = await UpdateProbe.offer(local: local)
            await MainActor.run { self?.updateOffer = offer }
        }
    }

    func openExternal(_ url: URL) {
        guard url.pathExtension.lowercased() == LabelFile.fileExtension || url.pathExtension.lowercased() == "json",
              let data = try? Data(contentsOf: url),
              let doc = try? LabelFile.decode(data) else { return }
        adoptImported(doc)
    }

    @discardableResult
    func addCatalogProduct(name: String) -> ProductCatalog.Item? {
        let item = catalog.add(name: name)
        try? catalog.save()
        return item
    }

    func updateCatalogProduct(_ id: UUID, name: String, barcode: String, grams: Double?) {
        catalog.updateItem(id, name: name, barcode: barcode, grams: grams)
        try? catalog.save()
    }

    func deleteCatalogProduct(_ id: UUID) {
        catalog.remove(id: id)
        try? catalog.save()
    }

    func addCatalogVariation(to id: UUID) {
        catalog.addVariation("Yeni", to: id)
        try? catalog.save()
    }

    func updateCatalogVariation(_ variationID: UUID, in itemID: UUID, name: String, barcode: String, grams: Double?) {
        catalog.updateVariation(variationID, in: itemID, name: name, barcode: barcode, grams: grams)
        try? catalog.save()
    }

    func removeCatalogVariation(_ name: String, from id: UUID) {
        catalog.removeVariation(name, from: id)
        try? catalog.save()
    }

    func exportCatalog(csv: Bool) {
        let panel = NSSavePanel()
        if csv {
            panel.allowedContentTypes = [.commaSeparatedText, .plainText]
            panel.nameFieldStringValue = "urunler.csv"
        } else {
            panel.allowedContentTypes = [.json]
            panel.nameFieldStringValue = "urunler.json"
        }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            if csv {
                try catalog.csvText().write(to: url, atomically: true, encoding: .utf8)
            } else {
                try catalog.jsonData().write(to: url, options: .atomic)
            }
            status = csv ? "Katalog CSV olarak yazıldı" : "Katalog JSON olarak yazıldı"
        } catch {
            status = "Dışa aktarma hatası: \(error.localizedDescription)"
        }
    }

    func importCatalog(csv: Bool) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = csv ? [.commaSeparatedText, .plainText, .text] : [.json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url, let data = try? Data(contentsOf: url) else { return }
        let incoming: ProductCatalog?
        if csv {
            guard let text = String(data: data, encoding: .utf8) else { return }
            incoming = ProductCatalog.importCSV(text)
        } else {
            incoming = ProductCatalog.importJSON(data)
        }
        guard let incoming else { status = "Katalog okunamadı"; return }
        for item in incoming.items {
            _ = catalog.add(name: item.name)
            guard let id = catalog.items.first(where: { $0.name.caseInsensitiveCompare(item.name) == .orderedSame })?.id else { continue }
            catalog.updateItem(id, name: item.name, barcode: item.barcode.isEmpty ? (catalog.item(id)?.barcode ?? "") : item.barcode, grams: item.grams ?? catalog.item(id)?.grams)
            for v in item.variations {
                catalog.addVariation(v.name, to: id, barcode: v.barcode, grams: v.grams)
            }
        }
        try? catalog.save()
        status = "Katalog içe aktarıldı"
    }

    func prepareCargoEmptySnapshot() {
        clearCargo()
        mode = .cargo
        render()
    }

    func prepareCargoSnapshot() {
        loadCargo(PDFBuilder.labelZoomSquareSample(), name: "Kargo etiketi")
        mode = .cargo
        showMonoPreview = true
        render()
    }

    func prepareShapeSnapshot() {
        var doc = LabelDocument(name: "Şekil ve logo", widthMM: 50, heightMM: 50, gapMM: 3)
        var pixels = [UInt8](repeating: 255, count: 16 * 16)
        for y in 0..<16 {
            for x in 0..<16 {
                let dx = x - 8, dy = y - 8
                if dx * dx + dy * dy < 36 { pixels[y * 16 + x] = 0 }
            }
        }
        let data = PNGWriter.encodeGray(pixels: pixels, width: 16, height: 16) ?? Data()
        doc.elements = [
            LabelElement(name: "Başlık", frame: MMRect(x: 3, y: 3, width: 28, height: 8),
                         content: .text(TextContent(text: "KaiLabel", sizePt: 14, bold: true, wraps: true, shrinkToFit: true))),
            LabelElement(name: "Çizgi", frame: MMRect(x: 3, y: 14, width: 44, height: 1), content: .line(LineContent(thicknessMM: 0.4))),
            LabelElement(name: "Dikdörtgen", frame: MMRect(x: 3, y: 18, width: 14, height: 12), content: .rect(RectContent(thicknessMM: 0.4))),
            LabelElement(name: "Yuvarlatılmış", frame: MMRect(x: 20, y: 18, width: 14, height: 12),
                         content: .rect(RectContent(thicknessMM: 0.4, cornerRadiusMM: 2, style: .rounded))),
            LabelElement(name: "Çerçeve", frame: MMRect(x: 36, y: 18, width: 11, height: 12),
                         content: .rect(RectContent(thicknessMM: 0.6, style: .frame))),
            LabelElement(name: "Logo", frame: MMRect(x: 36, y: 34, width: 12, height: 12),
                         content: .image(ImageContent(data: data, tone: .threshold, threshold: 128)))
        ]
        replaceDocumentForSnapshot(doc)
        mode = .design
        showMonoPreview = true
        inspectorTab = "Öğe"
        if let id = doc.elements.first?.id { selectOnly(id) }
    }

    func prepareHistorySnapshot() {
        let now = Date()
        snapshotHistory = [
            PrintRecord(templateName: "Kestane Ihlamur", templatePath: "/k.kailabel", date: now.addingTimeInterval(-3600), count: 12, counterStart: 42, productName: "KESTANE IHLAMUR", variation: "850GR."),
            PrintRecord(templateName: "Ihlamur", templatePath: "/i.kailabel", date: now.addingTimeInterval(-86400), count: 4, productName: "IHLAMUR", variation: "20'li"),
            PrintRecord(templateName: "Test deseni", templatePath: "/t.kailabel", date: now.addingTimeInterval(-172800), count: 1)
        ]
        mode = .print
        snapshotPage = .history
    }

    func prepareFolderSnapshot() {
        mode = .print
        snapshotPage = nil
        _ = library.shelfAddFolder("Ballar")
        _ = library.shelfAddFolder("Deneme")
        if let first = library.items.first {
            library.setFolder("Ballar", for: first)
            library.setFavorite(true, for: first)
        }
        if library.items.count > 1 {
            library.setFolder("Deneme", for: library.items[1])
        }
    }

    func showSnapshot(_ page: SnapshotPage, calibration: CalibrationStep? = nil) {
        if let calibration { calibrationStep = calibration }
        snapshotPage = page
    }
}

// MARK: - Yeni öğe varsayılanları

extension LabelElement {
    static func make(_ kind: ElementContent.Kind, in doc: LabelDocument) -> LabelElement {
        let w = min(40, doc.widthMM - 10)
        switch kind {
        case .text:
            return LabelElement(name: "Metin", frame: MMRect(x: 5, y: 5, width: w, height: 8),
                                content: .text(TextContent(text: "Metin")))
        case .barcode:
            return LabelElement(name: "Barkod", frame: MMRect(x: 5, y: 15, width: w, height: 15),
                                content: .barcode(BarcodeContent(value: "123456789")))
        case .qr:
            return LabelElement(name: "QR", frame: MMRect(x: 5, y: 5, width: 20, height: 20),
                                content: .qr(QRContent(value: "https://")))
        case .image:
            return LabelElement(name: "Görsel", frame: MMRect(x: 5, y: 5, width: 20, height: 20),
                                content: .image(ImageContent(data: Data())))
        case .line:
            return LabelElement(name: "Çizgi", frame: MMRect(x: 5, y: 20, width: w, height: 1),
                                content: .line(LineContent()))
        case .rect:
            return LabelElement(name: "Kutu", frame: MMRect(x: 5, y: 5, width: w, height: 15),
                                content: .rect(RectContent()))
        }
    }
}

extension ElementContent.Kind {
    var title: String {
        switch self {
        case .text: return "Metin"
        case .barcode: return "Barkod"
        case .qr: return "QR Kod"
        case .image: return "Görsel"
        case .line: return "Çizgi"
        case .rect: return "Kutu"
        }
    }

    var symbol: String {
        switch self {
        case .text: return "textformat"
        case .barcode: return "barcode"
        case .qr: return "qrcode"
        case .image: return "photo"
        case .line: return "line.diagonal"
        case .rect: return "rectangle"
        }
    }
}
