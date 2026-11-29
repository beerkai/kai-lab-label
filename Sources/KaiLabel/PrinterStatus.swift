import SwiftUI
import AppKit
import LabelCore
import PrinterKit

enum PrinterIndicator {
    case ready(String)
    case virtual
    case printing
    case missing
}

extension EditorModel {
    var printerIndicator: PrinterIndicator {
        if isPrinting { return .printing }
        if VirtualPrinter.isVirtual(selectedQueue) { return .virtual }
        if let q = selectedQueue, queues.contains(where: { $0.name == q }) {
            return .ready(q.replacingOccurrences(of: "_", with: " "))
        }
        return .missing
    }
}

enum SystemSettings {
    static let printers = URL(string: "x-apple.systempreferences:com.apple.Print-Scanner-Settings.extension")!
    static func openPrinters() { NSWorkspace.shared.open(printers) }
}

/// Üst bar sağındaki yazıcı durumu: nokta + metin; tıklanınca popover.
struct PrinterStatusButton: View {
    @EnvironmentObject private var model: EditorModel
    @State private var showPopover = false

    var body: some View {
        HStack(spacing: Theme.Space.s8) {
            Button { showPopover.toggle() } label: {
                HStack(spacing: Theme.Space.s8) {
                    indicator
                        .layoutPriority(2)
                    Text(text)
                        .font(Theme.Typo.label)
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .layoutPriority(0)
                }
                .padding(.horizontal, Theme.Space.s10)
                .frame(minHeight: 32)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Yazıcı durumu: \(text)")
            .popover(isPresented: $showPopover, arrowEdge: .bottom) {
                PrinterPopover(isPresented: $showPopover)
                    .environmentObject(model)
            }

            if case .missing = model.printerIndicator {
                Button("Kur") { SystemSettings.openPrinters() }
                    .buttonStyle(.plain)
                    .font(Theme.Typo.label)
                    .foregroundStyle(Theme.accent)
                    .accessibilityLabel("Yazıcıyı Sistem Ayarları'nda kur")
            }
        }
    }

    @ViewBuilder
    private var indicator: some View {
        switch model.printerIndicator {
        case .printing:
            ProgressView().controlSize(.small)
        case .ready:
            Circle().fill(Theme.success).frame(width: 8, height: 8)
        case .virtual:
            Circle().fill(Theme.warning).frame(width: 8, height: 8)
        case .missing:
            Circle().fill(Theme.danger).frame(width: 8, height: 8)
        }
    }

    private var text: String {
        switch model.printerIndicator {
        case .printing:
            if let p = model.printProgress { return "Yazdırılıyor \(p.done)/\(p.total)…" }
            return "Yazdırılıyor…"
        case .ready(let name): return "\(name) hazır"
        case .virtual: return "Sanal yazıcı · dosyaya kaydeder"
        case .missing: return "Yazıcı bulunamadı"
        }
    }
}

/// Yazıcı listesi: CUPS kuyrukları + sanal yazıcı, onay imi seçilide.
/// Sistem `Picker` popover içinde (özellikle `.labelsHidden`) boş çizilebiliyor; satırlar düğme.
struct PrinterPopover: View {
    @EnvironmentObject private var model: EditorModel
    @Binding var isPresented: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s12) {
            Text("Yazıcı")
                .font(Theme.Typo.sectionTitle)
                .foregroundStyle(Theme.textPrimary)

            VStack(spacing: 2) {
                ForEach(model.queues) { queue in
                    queueRow(
                        id: queue.name,
                        title: queue.name + (queue.isDefault ? " · sistem" : "")
                    )
                }
                queueRow(id: VirtualPrinter.queueID, title: VirtualPrinter.displayName)
            }

            if let queue = model.selectedQueue, !VirtualPrinter.isVirtual(queue) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Kuyruk \(queue)")
                        .font(Theme.Typo.monoSmall)
                        .foregroundStyle(Theme.textPrimary)
                        .textSelection(.enabled)
                        .lineLimit(2)
                    if let id = model.lastJobID {
                        Text("\(id) · \(model.lastJobState?.title ?? CUPSJobState.unknown.title)")
                            .font(Theme.Typo.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .lineLimit(2)
                    }
                }
            }

            if let error = model.queueListError {
                Text(error)
                    .font(Theme.Typo.caption)
                    .foregroundStyle(Theme.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if model.selectedQueueWarnsPPLB {
                Text("Bu kuyruk Argox değil. Ham \(model.printerLanguage.title) gönderilirse çıktı bozuk veya anlamsız olabilir.")
                    .font(Theme.Typo.caption)
                    .foregroundStyle(Theme.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: Theme.Space.s8) {
                Text("Yazıcı dili")
                    .font(Theme.Typo.caption)
                    .foregroundStyle(Theme.textSecondary)
                PillPicker(items: PrinterLanguage.allCases, selection: $model.printerLanguage, title: \.title)
                if model.printerLanguage == .pplb {
                    Text("PPLB bu yazıcıda yok sayıldı. Bitmap için PPLA.")
                        .font(Theme.Typo.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            PrintShiftFields()

            if model.queues.isEmpty {
                Button("Yazıcı bulunamadı — Kur") { SystemSettings.openPrinters() }
                    .buttonStyle(.plain)
                    .font(Theme.Typo.label)
                    .foregroundStyle(Theme.accent)
            }

            Divider()

            HStack(spacing: Theme.Space.s8) {
                Button { model.refreshQueues() } label: { Label("Yenile", systemImage: "arrow.clockwise") }
                    .accessibilityLabel("Yazıcı listesini yenile")
                Button {
                    model.calibrationStep = .advanced
                    model.consolePreset = 0
                    isPresented = false
                    model.present(.calibration)
                } label: { Label("Konsol", systemImage: "terminal") }
                    .accessibilityLabel("Gelişmiş ham komut")
                Button {
                    model.calibrationStep = .length
                    isPresented = false
                    model.present(.calibration)
                } label: { Label("Kalibrasyon", systemImage: "ruler") }
                    .accessibilityLabel("Kalibrasyon sihirbazı")
            }
            .buttonStyle(SecondaryButtonStyle())
        }
        .padding(Theme.Space.s16)
        .frame(width: 380)
        .background(Theme.surface)
    }

    private func queueRow(id: String, title: String) -> some View {
        let selected = model.selectedQueue == id
        return Button {
            model.chooseQueue(id)
        } label: {
            HStack(spacing: Theme.Space.s8) {
                Image(systemName: "checkmark")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(selected ? Theme.accent : Theme.surface.opacity(0))
                    .frame(width: 16)
                Text(title)
                    .font(Theme.Typo.body)
                    .foregroundStyle(selected ? Theme.selectedRowText : Theme.textPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Theme.Space.s8)
            .padding(.vertical, Theme.Space.s6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Theme.Radius.input)
                    .fill(selected ? Theme.selectedRowFill : Theme.surface.opacity(0))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
