import AppKit
import SwiftUI

/// Açık / Koyu / Otomatik. `UserDefaults` anahtarı `appearance`.
enum AppAppearance: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: String { rawValue }
    static let storageKey = "appearance"

    var title: String {
        switch self {
        case .system: return "Otomatik"
        case .light: return "Açık"
        case .dark: return "Koyu"
        }
    }

    var symbol: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max"
        case .dark: return "moon"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    /// Tüm süreç: SwiftUI pencereleri, popover'lar ve AppKit kontrolleri.
    func apply() {
        switch self {
        case .system: NSApp.appearance = nil
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }

    static func stored() -> AppAppearance {
        guard let raw = UserDefaults.standard.string(forKey: storageKey) else { return .system }
        return AppAppearance(rawValue: raw) ?? .system
    }
}
