import SwiftUI

/// Menu commands. They are never disabled: SwiftUI does not reliably refresh the menu bar when
/// model state changes, so every action guards itself instead (selection before the data is
/// loaded is harmless; export and import do nothing until the database is open or while busy).
struct AppCommands: Commands {
    let model: AppModel

    var body: some Commands {
        CommandGroup(replacing: .newItem) {}

        CommandGroup(replacing: .appSettings) {
            Button(model.text("menu.settings")) { model.selection = .settings }
                .keyboardShortcut(",", modifiers: .command)
        }

        CommandGroup(replacing: .importExport) {
            Button(model.text("menu.export")) { Task { await model.exportData() } }
                .keyboardShortcut("e", modifiers: [.command, .shift])
            Button(model.text("menu.import")) { Task { await model.importData() } }
                .keyboardShortcut("i", modifiers: [.command, .shift])
        }

        CommandMenu(model.text("menu.go")) {
            ForEach(SidebarItem.mainSections) { item in
                if let shortcut = item.shortcut {
                    Button(model.text(item.titleKey)) { model.selection = item }
                        .keyboardShortcut(shortcut, modifiers: .command)
                }
            }
            Divider()
            Button(model.text("section.profile")) { model.selection = .profile }
        }

        CommandGroup(replacing: .help) {
            Button(model.text("menu.shortcuts")) { model.showsShortcuts = true }
                .keyboardShortcut("/", modifiers: .command)
        }
    }
}
