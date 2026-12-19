import SwiftUI
import AppKit
import LabelCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        SnapshotTrace.mark("didFinishLaunching")
        AppAppearance.stored().apply()
        // SwiftPM ile derlenen uygulamanın Dock'ta ve ön planda görünmesi için
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func application(_ application: NSApplication, open urls: [URL]) {
        NotificationCenter.default.post(name: .kailabelOpenFiles, object: urls)
    }
}

extension Notification.Name {
    static let kailabelOpenFiles = Notification.Name("kailabelOpenFiles")
}

enum UpdateProbe {
    static func offer(local: String) async -> String? {
        guard let url = URL(string: "https://api.github.com/repos/\(AppRelease.repository)/releases/latest") else { return nil }
        var request = URLRequest(url: url)
        request.setValue("kai-lab-label", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 8
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return nil }
            guard let tag = AppRelease.parseLatestTag(from: data) else { return nil }
            return AppRelease.isNewer(tag, than: local) ? tag : nil
        } catch {
            return nil
        }
    }
}

@main
struct KaiLabelApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = EditorModel()

    init() {
        Theme.registerFonts()
    }

    var body: some Scene {
        WindowGroup("KaiLabel") {
            ContentView()
                .environmentObject(model)
                .environmentObject(model.library)
                .frame(minWidth: Theme.Metrics.minWindowWidth, minHeight: Theme.Metrics.minWindowHeight)
        }
        .windowToolbarStyle(.unified)
        Settings {
            SettingsView()
                .environmentObject(model)
        }
        .commands {
            CommandMenu("Mod") {
                Button("Bas") { model.mode = .print }
                    .keyboardShortcut("1")
                Button("Toplu") { model.mode = .quick }
                    .keyboardShortcut("3")
                Button("Kargo") { model.mode = .cargo }
                    .keyboardShortcut("4")
                Button("Tasarla") { model.mode = .design }
                    .keyboardShortcut("2")
                Divider()
                Button("Şablon ara") { model.mode = .print; model.focusSearchTick += 1 }
                    .keyboardShortcut("f")
            }
            CommandGroup(replacing: .undoRedo) {
                Button("Geri Al") { model.undo() }
                    .keyboardShortcut("z", modifiers: .command)
                    .disabled(!model.canUndo)
                Button("Yinele") { model.redo() }
                    .keyboardShortcut("z", modifiers: [.command, .shift])
                    .disabled(!model.canRedo)
            }
            CommandGroup(replacing: .newItem) {
                Button("Yeni Etiket") { model.newDocument() }
                    .keyboardShortcut("n")
                Button("Test Deseni") { model.loadTestPattern() }
                Divider()
                Button("Aç…") { model.open() }
                    .keyboardShortcut("o")
            }
            CommandGroup(replacing: .saveItem) {
                Button("Kaydet") { model.save() }
                    .keyboardShortcut("s")
                Button("Farklı Kaydet…") { model.saveAs() }
                    .keyboardShortcut("s", modifiers: [.command, .shift])
                Divider()
                Button("Şablonu dışa aktar…") { model.exportCurrentTemplate() }
                Button("Şablon içe aktar…") { model.importTemplate() }
                Button("Ürün kataloğu…") { model.present(.catalog) }
                Button("Yedek al…") { model.exportBackup() }
                Button("Yedeği geri yükle…") { model.importBackup() }
            }
            CommandGroup(after: .pasteboard) {
                Button("Kopyala") { model.copySelection() }
                    .keyboardShortcut("c", modifiers: .command)
                Button("Kes") { model.cutSelection() }
                    .keyboardShortcut("x", modifiers: .command)
                Button("Yapıştır") { model.pasteSelection() }
                    .keyboardShortcut("v", modifiers: .command)
                Button("Çoğalt") { model.duplicateSelected() }
                    .keyboardShortcut("d", modifiers: .command)
                Divider()
                Button("Grupla") { model.groupSelection() }
                    .keyboardShortcut("g", modifiers: .command)
                Button("Grubu çöz") { model.ungroupSelection() }
                    .keyboardShortcut("g", modifiers: [.command, .shift])
            }
            CommandGroup(replacing: .appInfo) {
                Button("KaiLabel Hakkında") { model.present(.about) }
            }
            CommandGroup(after: .help) {
                Button("Klavye kısayolları") { model.present(.shortcuts) }
                Button("Yenilikler") { model.present(.whatsNew) }
                Button("Tanıtım") { model.onboardingPage = 0; model.present(.onboarding) }
                Button("Başlangıç rehberini ekle") { model.addStarterGuide() }
            }
            CommandGroup(replacing: .printItem) {
                Button("Yazdır") { model.printCurrent() }
                    .keyboardShortcut("p")
            }
            CommandGroup(replacing: .appSettings) {
                Button("Ayarlar…") {
                    NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
                }
                .keyboardShortcut(",", modifiers: .command)
            }
            CanvasCommands(model: model)
        }
    }
}

/// Hizala ve Görünüm tek `Commands` değerinde. Menü oluşturucu en fazla on kardeş kabul eder.
private struct CanvasCommands: Commands {
    @ObservedObject var model: EditorModel

    var body: some Commands {
        CommandMenu("Hizala") {
            Button("Sola") { model.align(.left) }
                .keyboardShortcut(.leftArrow, modifiers: [.command, .option])
            Button("Yatay ortala") { model.align(.centerX) }
                .keyboardShortcut("h", modifiers: [.command, .option])
            Button("Sağa") { model.align(.right) }
                .keyboardShortcut(.rightArrow, modifiers: [.command, .option])
            Divider()
            Button("Üste") { model.align(.top) }
                .keyboardShortcut(.upArrow, modifiers: [.command, .option])
            Button("Dikey ortala") { model.align(.centerY) }
                .keyboardShortcut("v", modifiers: [.command, .option])
            Button("Alta") { model.align(.bottom) }
                .keyboardShortcut(.downArrow, modifiers: [.command, .option])
            Divider()
            Toggle("Etikete göre", isOn: $model.alignToLabel)
        }
        CommandMenu("Görünüm") {
            Button("Izgaraya yapış") { model.toggleGrid() }
                .keyboardShortcut("r", modifiers: .command)
            Divider()
            Toggle("Otomatik", isOn: Binding(
                get: { model.appearance == .system },
                set: { if $0 { model.appearance = .system } }
            ))
            Toggle("Açık", isOn: Binding(
                get: { model.appearance == .light },
                set: { if $0 { model.appearance = .light } }
            ))
            Toggle("Koyu", isOn: Binding(
                get: { model.appearance == .dark },
                set: { if $0 { model.appearance = .dark } }
            ))
        }
    }
}
