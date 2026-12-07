import AppKit
import SwiftUI

/// Remembers the main window's size and position across launches (SPEC §3), also when macOS does not
/// restore windows: "Quit and Close All Windows", or "Close windows when quitting an app" turned on.
/// AppKit saves the frame under the autosave name on every move or resize.
struct WindowFrameKeeper: NSViewRepresentable {
    static let autosaveName = "Wordwalk.main"
    static let defaultSize = CGSize(width: 1120, height: 760)

    func makeNSView(context: Context) -> NSView { KeeperView() }

    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class KeeperView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window, window.frameAutosaveName != WindowFrameKeeper.autosaveName else { return }
            if DebugLaunchOptions.usesFreshWindow {
                // UI tests: the default size, and nothing saved (the name goes first, so the resize is not saved).
                window.setFrameAutosaveName("")
                window.setContentSize(DebugLaunchOptions.windowSize ?? WindowFrameKeeper.defaultSize)
                window.center()
                return
            }
            window.setFrameUsingName(WindowFrameKeeper.autosaveName)
            window.setFrameAutosaveName(WindowFrameKeeper.autosaveName)
        }
    }
}
