import SwiftUI
import LabelCore

/// Yazıcıyla doğrudan konuşmak için: ilk "hello world" ve hata ayıklama.
/// Buradaki komutlar yazıcının KENDİ fontlarını ve barkodlarını kullanır (bitmap yok).
struct RawConsoleView: View {
    @EnvironmentObject private var model: EditorModel
    @Environment(\.dismiss) private var dismiss
    @State private var text: String
    @State private var crlf = true
    /// Verbatim hazır komutun orijinal baytları. Metin düzenlenince kalkar.
    @State private var pinnedBody: String?
    /// TextEditor açılışta satır sonunu değiştirebiliyor; o pencere pin'i düşürmesin.
    @State private var ignoreEdit = true

    let embedded: Bool

    init(preset: Int = 0, embedded: Bool = false) {
        self.embedded = embedded
        let i = min(max(preset, 0), Self.presets.count - 1)
        let chosen = Self.presets[i]
        _text = State(initialValue: chosen.body)
        _pinnedBody = State(initialValue: chosen.verbatim ? chosen.body : nil)
    }

    struct Preset: Identifiable {
        var id: String { title }
        let title: String
        let body: String
        var verbatim: Bool = false
    }

    static func presetIndex(titled title: String) -> Int {
        presets.firstIndex { $0.title == title } ?? 0
    }

    // Ham konsol. PPLBEncoder'a dokunulmaz. `verbatim` satır sonunu olduğu gibi gönderir.
    static let presets: [Preset] = [
        Preset(title: "PPLB Merhaba", body: RawConsoleCommands.pplbMerhaba, verbatim: true),
        Preset(title: "PPLA Merhaba", body: RawConsoleCommands.pplaMerhaba, verbatim: true),
        Preset(title: "Direkt termal (KI70)", body: RawConsoleCommands.pplaDirectThermal, verbatim: true),
        Preset(title: "Ribonlu (KI71)", body: RawConsoleCommands.pplaRibbon, verbatim: true),
        Preset(title: "PPLA bitmap testi", body: RawConsoleCommands.pplaBitmapTest, verbatim: true),
        Preset(title: "Hizalama testi", body: RawConsoleCommands.alignmentTest, verbatim: true),
        Preset(title: "Kafa genişliği testi", body: RawConsoleCommands.headWidthTest, verbatim: true),
        Preset(title: "Config (PPLB U)", body: RawConsoleCommands.configPPLBU, verbatim: true),
        Preset(title: "Config (PPLA <STX>Z)", body: RawConsoleCommands.configPPLAZ, verbatim: true),
        Preset(title: "Merhaba (metin + barkod)", body: """
        N
        q800
        Q400,24
        A40,40,0,4,1,1,N,"KaiLabel"
        A40,90,0,3,1,1,N,"OS-214 plus PPLB test"
        B40,150,0,1,2,6,100,B,"KAI0001"
        P1
        """),
        Preset(title: "Sadece besleme (1 etiket)", body: """
        N
        P1
        """),
        Preset(title: "Ayarları yazdır (U)", body: """
        U
        """),
        Preset(title: "Etiket boyu ölç / gap kalibrasyonu", body: """
        xa
        """)
    ]

    /// Eski V1–V4. Baskı yolu artık bitişik HEX; bunlar yalnızca teşhis.
    static let diagnostics: [Preset] = [
        Preset(title: PPLAEncoder.Diagnostic.v1.consoleTitle, body: RawConsoleCommands.pplaDiagV1, verbatim: true),
        Preset(title: PPLAEncoder.Diagnostic.v2.consoleTitle, body: RawConsoleCommands.pplaDiagV2, verbatim: true),
        Preset(title: PPLAEncoder.Diagnostic.v3.consoleTitle, body: RawConsoleCommands.pplaDiagV3, verbatim: true),
        Preset(title: PPLAEncoder.Diagnostic.v4.consoleTitle, body: RawConsoleCommands.pplaDiagV4, verbatim: true)
    ]

    @State private var showDiagnostics = false

    private func body(for preset: Preset) -> String {
        if preset.title == "Hizalama testi" { return model.alignmentTestJob() }
        return preset.body
    }

    private func apply(_ preset: Preset) {
        ignoreEdit = true
        let body = body(for: preset)
        text = body
        pinnedBody = preset.verbatim ? body : nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { ignoreEdit = false }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Ham Komut Konsolu")
                    .font(Theme.Typo.sectionTitle)
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Menu("Hazır komutlar") {
                    ForEach(Self.presets) { p in
                        Button(p.title) { apply(p) }
                    }
                    Divider()
                    ForEach(Self.diagnostics) { p in
                        Button(p.title) { apply(p) }
                    }
                }
                .fixedSize()
            }

            FlowLayout(spacing: 8) {
                ForEach(Self.presets) { p in
                    Button(p.title) { apply(p) }
                        .buttonStyle(.bordered)
                        .lineLimit(1)
                }
            }
            .fixedSize(horizontal: false, vertical: true)

            DisclosureGroup("Gelişmiş / Teşhis", isExpanded: $showDiagnostics) {
                FlowLayout(spacing: 8) {
                    ForEach(Self.diagnostics) { p in
                        Button(p.title) { apply(p) }
                            .buttonStyle(.bordered)
                            .lineLimit(1)
                    }
                }
                .padding(.top, Theme.Space.s4)
                .fixedSize(horizontal: false, vertical: true)
            }
            .font(Theme.Typo.caption)
            .foregroundStyle(Theme.textSecondary)

            TextEditor(text: $text)
                .font(.system(.body, design: .monospaced))
                .frame(minHeight: embedded ? 160 : 260)
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(Theme.surface)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.border, lineWidth: 1))

            HStack {
                Toggle("CRLF satır sonu", isOn: $crlf)
                    .disabled(pinnedBody != nil)
                if pinnedBody != nil {
                    Text("Baytlar olduğu gibi gider")
                        .font(Theme.Typo.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                }
                Spacer()
                Text(model.status).font(Theme.Typo.caption).foregroundStyle(Theme.textSecondary).lineLimit(2)
                if !embedded {
                    Button("Kapat") { dismiss() }
                }
                Button("Gönder") {
                    if let pinned = pinnedBody {
                        model.sendRawText(pinned, crlf: false, verbatim: true)
                    } else {
                        model.sendRawText(text, crlf: crlf, verbatim: false)
                    }
                }
                    .keyboardShortcut(.return, modifiers: .command)
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.accentFill)
                    .disabled(model.selectedQueue == nil)
            }
        }
        .padding(embedded ? Theme.Space.s8 : Theme.Space.s16)
        .frame(maxWidth: .infinity, maxHeight: embedded ? nil : .infinity, alignment: .topLeading)
        .frame(width: embedded ? nil : 640, height: embedded ? nil : 480)
        .onAppear {
            if text == RawConsoleCommands.alignmentTest {
                let live = model.alignmentTestJob()
                text = live
                pinnedBody = live
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { ignoreEdit = false }
        }
        .onChange(of: text) { _, _ in
            if !ignoreEdit { pinnedBody = nil }
        }
    }
}
