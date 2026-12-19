import SwiftUI

/// Aynı anda en fazla bir sheet. Üst üste `.sheet` macOS'ta ikinci bir kabuk açar.
enum AppSheet: String, Identifiable {
    case console, catalog, calibration, shortcuts, about, whatsNew, onboarding
    var id: String { rawValue }
}

/// Pencere kabuğu. Üst satırda logo ve tema; alt satırda mod, dosya adı ve yazıcı.
struct ContentView: View {
    @EnvironmentObject private var model: EditorModel

    var body: some View {
        VStack(spacing: 0) {
            ContextBar()
            UpdateBanner()
            Rectangle().fill(Theme.divider).frame(height: 1)
            Group {
                switch model.mode {
                case .print: BasModeView()
                case .quick: QuickPrintView()
                case .cargo: CargoModeView()
                case .design: DesignModeView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.background)
        .background(WindowChrome())
        .preferredColorScheme(model.appearance.colorScheme)
        .toolbar {
            ToolbarItem(placement: .navigation) {
                // Görünüm değişince araç çubuğu yeniden kurulsun; wordmark koyu zeminde kalsın.
                ToolbarLeading()
                    .id(model.appearance)
            }
        }
        .toolbarBackground(Theme.background, for: .windowToolbar)
        .toolbarBackground(.visible, for: .windowToolbar)
        .modifier(HiddenWindowTitle())
        .overlay(alignment: .topTrailing) {
            if model.snapshotShowsPrinterPopover {
                PrinterPopover(isPresented: .constant(true))
                    .environmentObject(model)
                    .fixedSize(horizontal: true, vertical: true)
                    .background(Theme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card))
                    .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card).stroke(Theme.border, lineWidth: 1))
                    .shadow(color: Theme.previewShadow, radius: 16, y: 8)
                    .padding(.top, Theme.Metrics.columnHeaderHeight + Theme.Space.s8)
                    .padding(.trailing, Theme.Space.s16)
                    .allowsHitTesting(false)
            }
        }
        .sheet(item: Binding(
            get: { model.activeSheet },
            set: { if $0 == nil { model.dismissActiveSheet() } }
        )) { sheet in
            sheetContent(sheet)
                .modifier(FittedSheet())
                .environmentObject(model)
                .preferredColorScheme(model.appearance.colorScheme)
        }
        .overlay {
            if let page = model.snapshotPage {
                SnapshotStage(page: page)
                    .environmentObject(model)
            }
        }
        .onOpenURL { model.openExternal($0) }
        .dropDestination(for: URL.self) { urls, _ in
            model.importDroppedFiles(urls, ontoCanvas: false)
        }
        .onAppear {
            WindowSnapshot.runIfRequested(model: model)
            model.queueOnboardingIfNeeded()
            DispatchQueue.main.async { model.presentQueuedOnboarding() }
        }
    }

    @ViewBuilder
    private func sheetContent(_ sheet: AppSheet) -> some View {
        switch sheet {
        case .console: RawConsoleView(preset: model.consolePreset)
        case .catalog: CatalogView()
        case .calibration: CalibrationWizard()
        case .shortcuts: ShortcutsView()
        case .about: AboutView()
        case .whatsNew: WhatsNewView()
        case .onboarding: OnboardingView()
        }
    }
}

/// Sheet, içeriğin ideal ölçüsünü ilk karede alır. GeometryReader'ın sıfır yüksekliğine düşmez.
private struct FittedSheet: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(macOS 15, *) {
            content.presentationSizing(.fitted)
        } else {
            content
        }
    }
}

/// SwiftUI'nin araç çubuğuna koyduğu ikinci pencere başlığını kaldırır.
private struct HiddenWindowTitle: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 15, *) {
            content.toolbar(removing: .title)
        } else {
            content
        }
    }
}
