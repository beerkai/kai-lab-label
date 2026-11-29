import AppKit
import SwiftUI

/// Pencereyi tuvalden sürükletmez. Başlığı gizler; ışıklar birleşik araç çubuğunda kalır.
struct WindowChrome: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = ChromeView()
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        (nsView as? ChromeView)?.configureIfNeeded()
    }
}

final class ChromeView: NSView {
    private var configured = false
    private var balancing = false

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        SnapshotTrace.mark("chrome-window")
        configureIfNeeded()
    }

    override func layout() {
        super.layout()
        configureIfNeeded()
    }

    func configureIfNeeded() {
        guard let window else { return }
        window.isMovableByWindowBackground = false
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = false
        window.toolbarStyle = .unified
        hideSystemTitle(window)
        balanceToolbar(window)
        if !configured {
            configured = true
            NotificationCenter.default.addObserver(
                self, selector: #selector(reapply),
                name: NSWindow.didResizeNotification, object: window
            )
        }
    }

    @objc private func reapply() {
        guard let window else { return }
        window.titleVisibility = .hidden
        window.toolbarStyle = .unified
        hideSystemTitle(window)
        balanceToolbar(window)
    }

    /// Başlık metnini gizler; `window.title` Window menüsü için durur.
    private func hideSystemTitle(_ window: NSWindow) {
        window.titleVisibility = .hidden
        guard let frame = window.contentView?.superview else { return }
        let title = window.title
        for sub in frame.subviews where sub !== window.contentView {
            hideTitleText(in: sub, title: title)
        }
    }

    private func hideTitleText(in view: NSView, title: String) {
        if let field = view as? NSTextField, field.stringValue == title {
            field.isHidden = true
        }
        for sub in view.subviews {
            hideTitleText(in: sub, title: title)
        }
    }

    /// Pencere başlığı öğesini araç çubuğundan çıkarır. Logo solda kalır.
    private func balanceToolbar(_ window: NSWindow) {
        guard !balancing, let toolbar = window.toolbar else { return }
        balancing = true
        defer { balancing = false }

        var index = 0
        while index < toolbar.items.count {
            let raw = toolbar.items[index].itemIdentifier.rawValue.lowercased()
            if raw.contains("title") {
                toolbar.removeItem(at: index)
            } else {
                index += 1
            }
        }

        if let first = toolbar.items.first {
            first.visibilityPriority = .high
        }
        if let last = toolbar.items.last, toolbar.items.count > 1 {
            last.visibilityPriority = .high
        }

        let dump = toolbar.items.map { "\($0.itemIdentifier.rawValue)" }.joined(separator: " | ")
        SnapshotTrace.mark("toolbar \(dump)")
    }
}
