import AppKit
import Foundation
import LabelCore
import PrinterKit

/// CI / ekran görüntüsü kancası. Yalnızca `KAILABEL_SNAPSHOT_DIR` set edildiğinde çalışır;
/// normal açılışta tamamen no-op. Pencereyi sürecin kendi içinden çizer (Ekran Kaydı izni gerekmez).
/// Ekran görüntüsü açılış izi. stderr tamponu çökünce kaybolabiliyor; dosya kalır.
enum SnapshotTrace {
    static func mark(_ line: String) {
        guard let raw = ProcessInfo.processInfo.environment["KAILABEL_SNAPSHOT_DIR"]?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else { return }
        let url = URL(fileURLWithPath: raw, isDirectory: true).appendingPathComponent("launch.log")
        let data = Data((line + "\n").utf8)
        if FileManager.default.fileExists(atPath: url.path),
           let handle = try? FileHandle(forWritingTo: url) {
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
            try? handle.close()
        } else {
            try? data.write(to: url)
        }
    }
}

enum WindowSnapshot {
    private static var started = false
    static let wideSize = NSSize(width: 1280, height: 800)
    static let narrowSize = NSSize(width: 1024, height: 660)
    static let scale: CGFloat = 2

    @MainActor
    static func runIfRequested(model: EditorModel) {
        guard !started else { return }
        let env = ProcessInfo.processInfo.environment
        guard let raw = env["KAILABEL_SNAPSHOT_DIR"]?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else { return }
        started = true
        let dir = URL(fileURLWithPath: raw, isDirectory: true)
        Task { @MainActor in
            do {
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                try await capture(to: dir, model: model)
                try Data().write(to: dir.appendingPathComponent("READY"))
                fputs("snapshot: READY\n", stderr)
                // İş akışının isteğe bağlı `screencapture` adımı için kısa bekleyiş.
                for _ in 0..<40 {
                    if FileManager.default.fileExists(atPath: dir.appendingPathComponent("DONE").path) { break }
                    try await Task.sleep(nanoseconds: 500_000_000)
                }
            } catch {
                fputs("snapshot error: \(error)\n", stderr)
                try? Data("\(error)".utf8).write(to: dir.appendingPathComponent("ERROR.txt"))
            }
            NSApp.terminate(nil)
        }
    }

    @MainActor
    private static func capture(to dir: URL, model: EditorModel) async throws {
        NSApp.appearance = NSAppearance(named: .aqua)
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)

        try await waitForWindow()
        guard let window = NSApp.windows.first(where: { $0.isVisible && $0.contentView != nil }) ?? NSApp.windows.first else {
            throw SnapshotError.noWindow
        }
        window.setContentSize(wideSize)
        window.center()
        window.makeKeyAndOrderFront(nil)
        window.makeMain()
        // Birleşik araç çubuğu ışıkları ve sağ grubu yerleştirdikten sonra çizilsin.
        try await settle(400_000_000)

        let original = model.document
        model.beginSnapshot()
        model.setAppearanceForSnapshot(.light)
        model.prepareSnapshotPreview()
        if let first = model.document.elements.first?.id { model.selection = first }
        try await settle(1_200_000_000)
        try write(window, to: dir.appendingPathComponent("bas.png"))
        fputs("snapshot: wrote bas.png\n", stderr)

        model.prepareQuickSnapshot()
        try await settle(900_000_000)
        try write(window, to: dir.appendingPathComponent("hizli-bas.png"))
        fputs("snapshot: wrote hizli-bas.png\n", stderr)
        model.showShiftGuide = false
        model.printShiftXmm = 0
        model.printShiftYmm = 0
        model.mode = .print

        model.mode = .design
        model.selection = nil
        try await settle(250_000_000)
        model.selection = original.elements.first?.id
        try await settle(550_000_000)
        try write(window, to: dir.appendingPathComponent("tasarla.png"))
        fputs("snapshot: wrote tasarla.png\n", stderr)

        model.prepareDesignSnapshot()
        model.inspectorTab = "Öğe"
        try await settle(700_000_000)
        try write(window, to: dir.appendingPathComponent("oge.png"))
        model.inspectorTab = "Alanlar"
        try await settle(400_000_000)
        try write(window, to: dir.appendingPathComponent("alanlar.png"))
        model.inspectorTab = "Etiket"
        try await settle(400_000_000)
        try write(window, to: dir.appendingPathComponent("etiket.png"))
        if let barcode = model.document.elements.first(where: {
            if case .barcode = $0.content { return true }
            return false
        }) {
            model.selectOnly(barcode.id)
            model.inspectorTab = "Öğe"
        }
        try await settle(400_000_000)
        try write(window, to: dir.appendingPathComponent("barkod.png"))

        model.prepareBatchSnapshot()
        try await settle(500_000_000)
        try write(window, to: dir.appendingPathComponent("toplu-bas.png"))

        model.mode = .print
        model.snapshotPickerOpen = true
        try await settle(500_000_000)
        try write(window, to: dir.appendingPathComponent("urun-secici.png"))
        model.snapshotPickerOpen = false

        window.setContentSize(narrowSize)
        window.center()
        model.mode = .print
        model.selection = nil
        try await settle(700_000_000)
        try write(window, to: dir.appendingPathComponent("bas-1024.png"))

        model.replaceDocumentForSnapshot(LabelDocument.newTemplate(name: "Yeni Şablon"))
        model.mode = .design
        model.selection = nil
        try await settle(700_000_000)
        try write(window, to: dir.appendingPathComponent("tasarla-1024.png"))

        model.mode = .print
        model.stageSnapshotPrinterPopover()
        try await settle(600_000_000)
        try write(window, to: dir.appendingPathComponent("popover-1024.png"))
        model.snapshotShowsPrinterPopover = false

        window.setContentSize(wideSize)
        window.center()
        try await captureStudio(to: dir, window: window, model: model, dark: false)

        model.snapshotShowsPrinterPopover = false
        model.replaceDocumentForSnapshot(original)
        model.setAppearanceForSnapshot(.dark)
        window.setContentSize(wideSize)
        window.center()
        model.mode = .print
        try await settle(800_000_000)
        try write(window, to: dir.appendingPathComponent("bas-dark.png"))
        model.mode = .design
        model.selection = nil
        try await settle(250_000_000)
        model.selection = original.elements.first?.id
        try await settle(500_000_000)
        try write(window, to: dir.appendingPathComponent("tasarla-dark.png"))
        model.prepareDesignSnapshot()
        model.setAppearanceForSnapshot(.dark)
        try await settle(350_000_000)
        model.inspectorTab = "Alanlar"
        try await settle(400_000_000)
        try write(window, to: dir.appendingPathComponent("alanlar-dark.png"))
        model.inspectorTab = "Etiket"
        try await settle(300_000_000)
        try write(window, to: dir.appendingPathComponent("etiket-dark.png"))
        model.mode = .print
        model.snapshotPickerOpen = true
        try await settle(400_000_000)
        try write(window, to: dir.appendingPathComponent("urun-secici-dark.png"))
        model.snapshotPickerOpen = false

        window.setContentSize(narrowSize)
        window.center()
        model.mode = .print
        try await settle(500_000_000)
        try write(window, to: dir.appendingPathComponent("bas-dark-1024.png"))
        model.mode = .design
        try await settle(500_000_000)
        try write(window, to: dir.appendingPathComponent("tasarla-dark-1024.png"))

        window.setContentSize(wideSize)
        window.center()
        try await captureStudio(to: dir, window: window, model: model, dark: true)

        model.setAppearanceForSnapshot(.light)
        model.snapshotShowsPrinterPopover = false
        model.snapshotPage = nil
        window.setContentSize(wideSize)
        window.center()
        model.prepareCargoEmptySnapshot()
        try await settle(700_000_000)
        try write(window, to: dir.appendingPathComponent("kargo-bos.png"))
        fputs("snapshot: wrote kargo-bos.png\n", stderr)
        model.prepareCargoSnapshot()
        try await settle(900_000_000)
        try write(window, to: dir.appendingPathComponent("kargo-etiket.png"))
        fputs("snapshot: wrote kargo-etiket.png\n", stderr)
        try write(window, to: dir.appendingPathComponent("kargo.png"))
        fputs("snapshot: wrote kargo.png\n", stderr)
        model.inspectorTab = "Etiket"
        model.selection = nil
        try await settle(500_000_000)
        try write(window, to: dir.appendingPathComponent("baski-turu.png"))
        fputs("snapshot: wrote baski-turu.png\n", stderr)
        model.showSnapshot(.console)
        try await settle(600_000_000)
        try write(window, to: dir.appendingPathComponent("konsol.png"))
        fputs("snapshot: wrote konsol.png\n", stderr)
        model.showSnapshot(.consoleStop)
        try await settle(600_000_000)
        try write(window, to: dir.appendingPathComponent("konsol-koparma.png"))
        fputs("snapshot: wrote konsol-koparma.png\n", stderr)
        window.setContentSize(NSSize(width: 1280, height: 1040))
        window.center()
        model.prepareSettingsSnapshot()
        try await settle(600_000_000)
        try write(window, to: dir.appendingPathComponent("ayarlar-koparma.png"))
        fputs("snapshot: wrote ayarlar-koparma.png\n", stderr)
        model.snapshotPage = nil
        model.mode = .print
        try await settle(300_000_000)
    }

    @MainActor
    private static func captureStudio(to dir: URL, window: NSWindow, model: EditorModel, dark: Bool) async throws {
        let suffix = dark ? "-dark" : ""
        model.snapshotPage = nil
        model.prepareShapeSnapshot()
        model.setAppearanceForSnapshot(dark ? .dark : .light)
        try await settle(450_000_000)
        try write(window, to: dir.appendingPathComponent("sekil\(suffix).png"))

        model.showSnapshot(.catalog)
        try await settle(400_000_000)
        try write(window, to: dir.appendingPathComponent("katalog\(suffix).png"))

        model.prepareHistorySnapshot()
        try await settle(350_000_000)
        try write(window, to: dir.appendingPathComponent("gecmis\(suffix).png"))

        if !dark {
            model.showSnapshot(.calLength, calibration: .length)
            try await settle(350_000_000)
            try write(window, to: dir.appendingPathComponent("kalibrasyon-boy.png"))
            model.showSnapshot(.calGap, calibration: .gap)
            try await settle(300_000_000)
            try write(window, to: dir.appendingPathComponent("kalibrasyon-bosluk.png"))
            model.showSnapshot(.calOffset, calibration: .offset)
            try await settle(300_000_000)
            try write(window, to: dir.appendingPathComponent("kalibrasyon-ofset.png"))
            model.showSnapshot(.calDensity, calibration: .density)
            try await settle(300_000_000)
            try write(window, to: dir.appendingPathComponent("kalibrasyon-koyuluk.png"))
            model.showSnapshot(.calAdvanced, calibration: .advanced)
            try await settle(450_000_000)
            try write(window, to: dir.appendingPathComponent("kalibrasyon-gelismis.png"))
        }

        model.snapshotPage = nil
        model.prepareFolderSnapshot()
        model.setAppearanceForSnapshot(dark ? .dark : .light)
        try await settle(400_000_000)
        try write(window, to: dir.appendingPathComponent("sablon-klasor\(suffix).png"))

        model.showSnapshot(.shortcuts)
        try await settle(350_000_000)
        try write(window, to: dir.appendingPathComponent("kisayol\(suffix).png"))
        model.showSnapshot(.about)
        try await settle(400_000_000)
        try write(window, to: dir.appendingPathComponent("hakkinda\(suffix).png"))
        model.showSnapshot(.whatsNew)
        try await settle(400_000_000)
        try write(window, to: dir.appendingPathComponent("yenilikler\(suffix).png"))
        model.onboardingPage = 0
        model.showSnapshot(.onboarding)
        try await settle(350_000_000)
        try write(window, to: dir.appendingPathComponent("onboarding\(suffix).png"))
        if !dark {
            model.showSnapshot(.dmg)
            try await settle(350_000_000)
            try write(window, to: dir.appendingPathComponent("dmg.png"))
        }
        model.snapshotPage = nil
        model.mode = .print
    }

    @MainActor
    private static func settle(_ nanoseconds: UInt64) async throws {
        pump()
        try await Task.sleep(nanoseconds: nanoseconds)
        pump()
    }

    @MainActor
    private static func waitForWindow() async throws {
        for _ in 0..<50 {
            if NSApp.windows.contains(where: { $0.contentView != nil }) { return }
            try await Task.sleep(nanoseconds: 100_000_000)
            pump()
        }
        throw SnapshotError.noWindow
    }

    private static func pump() {
        for _ in 0..<8 {
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.02))
        }
    }

    @MainActor
    private static func write(_ window: NSWindow, to url: URL) throws {
        window.layoutIfNeeded()
        // contentView.superview çerçeveyi (trafik ışıkları dahil) kapsar.
        let view = window.contentView?.superview ?? window.contentView!
        view.layoutSubtreeIfNeeded()
        let bounds = view.bounds
        guard bounds.width > 10, bounds.height > 10 else { throw SnapshotError.emptyFrame }

        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int((bounds.width * scale).rounded()),
            pixelsHigh: Int((bounds.height * scale).rounded()),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else { throw SnapshotError.bitmapFailed }
        rep.size = bounds.size
        view.cacheDisplay(in: bounds, to: rep)
        guard let data = rep.representation(using: .png, properties: [:]) else { throw SnapshotError.bitmapFailed }
        if data.count < 8_000 { throw SnapshotError.tooSmall(data.count) }
        try data.write(to: url, options: .atomic)
    }

    enum SnapshotError: LocalizedError {
        case noWindow, emptyFrame, bitmapFailed, tooSmall(Int)
        var errorDescription: String? {
            switch self {
            case .noWindow: return "Pencere oluşmadı."
            case .emptyFrame: return "Pencere çerçevesi boş."
            case .bitmapFailed: return "PNG üretilemedi."
            case .tooSmall(let n): return "PNG çok küçük (\(n) bayt) — muhtemelen boş görüntü."
            }
        }
    }
}
