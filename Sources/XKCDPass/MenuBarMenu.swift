import XKCDPassCore
import AppKit
import SwiftUI

/// The menu bar item: one click to a fresh passphrase on the clipboard.
struct MenuBarMenu: View {
    @Bindable var model: AppModel
    @Bindable var streamer: StreamerMode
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
                ForEach(Array(model.history.prefix(5).enumerated()), id: \.element.id) { index, entry in
                    Button(streamer.isActive ? Self.masked(entry, index: index) : entry.passphrase.text) {
                        model.copy(entry.passphrase)
                    }
                }
            }
        }

        Divider()
        Picker(streamer.isActive ? "Streamer Mode (On)" : "Streamer Mode", selection: $streamer.setting) {
            Text("Automatic").tag(StreamerModeSetting.automatic)
            Text("Always On").tag(StreamerModeSetting.always)
            Text("Off").tag(StreamerModeSetting.never)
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

    /// "Saved as GitHub" or "Copied 2 minutes ago", never the passphrase.
    private static func masked(_ entry: HistoryEntry, index: Int) -> String {
        if let name = entry.savedAs.last { return "Hidden: saved as \(name)" }
        let when = entry.lastUsed.formatted(.relative(presentation: .named))
        return "Hidden: copied \(when)"
    }
}
