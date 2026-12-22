import AppKit
import SwiftUI
import WordwalkKit

@main
struct WordwalkApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        let model = appDelegate.model
        Window("Wordwalk", id: "main") {
            RootView()
                .environment(model)
                .environment(\.locale, model.locale)
                .tint(model.accentColor)
                .preferredColorScheme(model.colorScheme)
                .onChange(of: model.settings.appearance, initial: true) { model.applyAppearance() }
                .frame(minWidth: 900, minHeight: 620)
                .background(WindowFrameKeeper())
                .task { await model.start() }
        }
        .defaultSize(WindowFrameKeeper.defaultSize)
        .windowResizability(.contentMinSize)
        .commands { AppCommands(model: model) }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Dark first (SPEC §16) until the saved theme setting is applied (D-042).
        NSApp.appearance = NSAppearance(named: .darkAqua)
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        model.applicationDidBecomeActive()
    }

    func applicationDidResignActive(_ notification: Notification) {
        model.phone.resignedActive()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    /// Lets every recorded event reach the disk, and the phone if sync is on, before the app quits.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        Task {
            await model.waitForPendingWrites()
            await model.phone.finish()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}
