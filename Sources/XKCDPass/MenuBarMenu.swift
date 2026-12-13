import XKCDPassCore
import AppKit
import SwiftUI

/// The menu bar item: one click to a fresh passphrase on the clipboard.
struct MenuBarMenu: View {
    @Bindable var model: AppModel
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Button("Generate and Copy") { model.generateAndCopy(announce: true) }
            .keyboardShortcut("g", modifiers: [.command, .option, .control])
        if model.current != nil {
            Button("Copy Current Passphrase") { model.copyCurrent() }
        }

        if model.profiles.count > 1 {
            ProfileMenu(model: model)
        }

        if !model.history.isEmpty {
            Divider()
            Section("Recent") {
                ForEach(model.history.prefix(5)) { entry in
                    Button(entry.passphrase.text) { model.copy(entry.passphrase) }
                }
            }
        }

        Divider()
        Button("Open \(AppFlavour.name)") {
            openWindow(id: MainWindow.id)
            NSApp.activate()
        }
        Button("Settings…") {
            openSettings()
            NSApp.activate()
        }
        .keyboardShortcut(",")
        Divider()
        Button("Quit \(AppFlavour.name)") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}
