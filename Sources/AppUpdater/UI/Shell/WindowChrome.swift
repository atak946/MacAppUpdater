import AppKit
import SwiftUI

/// Window frame like the demo's: no title, a transparent 52 pt unified title bar the page's own top bar
/// draws into, and the traffic lights centred in that band at the sidebar's leading edge.
@MainActor
enum WindowChrome {
    static func configure(_ window: NSWindow) {
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.styleMask.insert(.fullSizeContentView)
        window.titlebarSeparatorStyle = .none
        if window.toolbar == nil {
            // An empty unified toolbar only sets the title bar height (52 pt) and the traffic-light position.
            let toolbar = NSToolbar(identifier: "main")
            toolbar.displayMode = .iconOnly
            toolbar.allowsUserCustomization = false
            window.toolbar = toolbar
        }
        window.toolbarStyle = .unified
    }
}

/// Applies `WindowChrome` to the window hosting this view.
struct WindowChromeConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { ChromeView() }
    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class ChromeView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            MainActor.assumeIsolated { WindowChrome.configure(window) }
        }
    }
}
