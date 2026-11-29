import SwiftUI

/// Hap (pill) şeklinde Bas | Tasarla anahtarı. Sistem segmented kontrolü DEĞİL. Kısayol: ⌘1 / ⌘2.
struct ModeSwitch: View {
    @Binding var mode: AppMode

    var body: some View {
        HStack(spacing: 2) {
            ForEach(AppMode.allCases) { m in
                let selected = mode == m
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) { mode = m }
                } label: {
                    Text(m.title)
                        .font(selected ? Theme.Typo.bodySemibold : Theme.Typo.body)
                        .foregroundStyle(selected ? Theme.textPrimary : Theme.textSecondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, Theme.Space.s16)
                        .padding(.vertical, Theme.Space.s6)
                        .background {
                            if selected {
                                Capsule()
                                    .fill(Theme.surface)
                                    .shadow(color: Theme.controlShadow, radius: 2, y: 1)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(m.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Capsule().fill(Theme.pillTrack))
    }
}
