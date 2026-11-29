import SwiftUI
import LabelCore

/// Açılır liste. Menü yerine popover: satırın tamamı tıklanır, ↑↓ ve Enter çalışır.
struct ComboBox: View {
    let placeholder: String
    @Binding var text: String
    let options: [String]
    var allowsCreate: Bool = true
    var pinnedOpen: Bool = false
    var onCreate: (String) -> Void = { _ in }

    @State private var open = false
    @State private var query = ""
    @State private var highlight = 0
    @State private var hover: String?

    private var shown: [String] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return options }
        return options.filter { $0.localizedStandardContains(q) }
    }

    private var expanded: Bool { open || pinnedOpen }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s6) {
            Button {
                query = ""
                highlight = max(0, shown.firstIndex(of: text) ?? 0)
                open.toggle()
            } label: {
                HStack(spacing: Theme.Space.s8) {
                    Text(text.isEmpty ? placeholder : text)
                        .font(Theme.Typo.body)
                        .foregroundStyle(text.isEmpty ? Theme.textSecondary : Theme.textPrimary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.textSecondary)
                }
                .padding(.horizontal, Theme.Space.s12)
                .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: Theme.Radius.input).fill(Theme.surface))
                .overlay(RoundedRectangle(cornerRadius: Theme.Radius.input).stroke(expanded ? Theme.accent : Theme.border, lineWidth: 1))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(placeholder)
            if expanded {
                panel
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: Theme.Radius.card).fill(Theme.surface))
                    .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card).stroke(Theme.border, lineWidth: 1))
            }
        }
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s8) {
            TextField("Ara", text: $query)
                .textFieldStyle(.plain)
                .font(Theme.Typo.input)
                .padding(Theme.Space.s8)
                .background(RoundedRectangle(cornerRadius: Theme.Radius.input).fill(Theme.fieldFill))
                .onKeyPress(.downArrow) { move(1); return .handled }
                .onKeyPress(.upArrow) { move(-1); return .handled }
                .onKeyPress(.return) { commit(); return .handled }
            if shown.isEmpty {
                Button("Yeni ekle") { createCurrent() }
                    .buttonStyle(SecondaryButtonStyle())
                    .disabled(!allowsCreate || query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            } else {
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(Array(shown.enumerated()), id: \.offset) { index, option in
                            row(option, index: index)
                        }
                    }
                }
                .frame(maxHeight: 220)
            }
        }
        .padding(Theme.Space.s10)
        .background(Theme.surface)
    }

    private func row(_ option: String, index: Int) -> some View {
        let on = option == text
        let hot = hover == option || highlight == index
        return Button {
            choose(option)
        } label: {
            HStack(spacing: Theme.Space.s8) {
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(on ? Theme.accent : Theme.surface.opacity(0))
                    .frame(width: 14)
                Text(option)
                    .font(Theme.Typo.body)
                    .foregroundStyle(on ? Theme.selectedRowText : Theme.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Theme.Space.s8)
            .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8).fill(hot ? Theme.selectedRowFill : Theme.surface))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in hover = inside ? option : (hover == option ? nil : hover) }
    }

    private func move(_ delta: Int) {
        guard !shown.isEmpty else { return }
        highlight = min(max(0, highlight + delta), shown.count - 1)
    }

    private func commit() {
        if shown.indices.contains(highlight) {
            choose(shown[highlight])
        } else {
            createCurrent()
        }
    }

    private func choose(_ option: String) {
        text = option
        open = false
    }

    private func createCurrent() {
        let name = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard allowsCreate, !name.isEmpty else { return }
        onCreate(name)
        text = name
        open = false
    }
}
