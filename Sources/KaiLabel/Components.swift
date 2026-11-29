import SwiftUI

/// Chipleri satır dolunca alta kaydırır. Yatay kaydırmada sağ kenar kesilmesin.
struct FlowLayout: Layout {
    var spacing: CGFloat = Theme.Space.s6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .greatestFiniteMagnitude
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        for sub in subviews {
            let size = sub.sizeThatFits(.unspecified)
            if x > 0, x + size.width > maxWidth {
                y += rowHeight + spacing
                x = 0
                rowHeight = 0
            }
            rowHeight = max(rowHeight, size.height)
            x += size.width + spacing
        }
        return CGSize(width: proposal.width ?? max(0, x - spacing), height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let maxX = bounds.maxX
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for sub in subviews {
            let size = sub.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > maxX + 0.5 {
                y += rowHeight + spacing
                x = bounds.minX
                rowHeight = 0
            }
            sub.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: size.width, height: size.height))
            rowHeight = max(rowHeight, size.height)
            x += size.width + spacing
        }
    }
}

extension View {
    /// Sütun başlığı satırı: aynı yükseklik, aynı sol boşluk, yazı dikey ortada.
    func columnHeaderRow() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: Theme.Metrics.columnHeaderHeight)
            .padding(.horizontal, Theme.Space.s16)
            .padding(.top, Theme.Space.s12)
    }
}

/// İkincil (çerçeveli) buton: Test baskısı vb. Etiket tek satırda kalır.
struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.Typo.bodySemibold)
            .foregroundStyle(Theme.textPrimary)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, Theme.Space.s12)
            .frame(minHeight: 34)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.input).fill(Theme.surface))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.input).stroke(Theme.border, lineWidth: 1))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// Vurgu (nazar mavisi) buton: "Bitti, Bas'a dön".
struct AccentButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.Typo.bodySemibold)
            .foregroundStyle(Theme.onAccent)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, Theme.Space.s16)
            .frame(minHeight: 34)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.input).fill(Theme.accentFill))
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
    }
}

/// Sistem segmented kontrolü yerine hap. Etiketler her zaman çizilir (Picker + labelsHidden macOS'ta boş kalabiliyor).
struct PillPicker<Item: Hashable>: View {
    let items: [Item]
    @Binding var selection: Item
    var title: (Item) -> String

    var body: some View {
        HStack(spacing: 2) {
            ForEach(items, id: \.self) { item in
                let on = selection == item
                Button {
                    selection = item
                } label: {
                    Text(title(item))
                        .font(on ? Theme.Typo.bodySemibold : Theme.Typo.label)
                        .foregroundStyle(on ? Theme.textPrimary : Theme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .padding(.horizontal, Theme.Space.s8)
                        .padding(.vertical, Theme.Space.s6)
                        .frame(maxWidth: .infinity)
                        .background {
                            if on {
                                Capsule()
                                    .fill(Theme.surface)
                                    .shadow(color: Theme.controlShadow, radius: 2, y: 1)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(title(item))
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3)
        .frame(minHeight: 34)
        .background(Capsule().fill(Theme.pillTrack))
        .fixedSize(horizontal: false, vertical: true)
    }
}
