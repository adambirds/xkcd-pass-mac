import XKCDPassCore
import AppKit
import SwiftUI

@main
struct XKCDPassApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel()
    @State private var updates = Updates()
    @State private var streamer = StreamerMode()

    var body: some Scene {
        Window(AppFlavour.name, id: MainWindow.id) {
            MainWindow(model: model, streamer: streamer)
                .frame(minWidth: 900, minHeight: 580)
        }
        .defaultSize(width: 1180, height: 740)
        .commands {
            UpdateCommands(updates: updates)
            CommandGroup(replacing: .newItem) {}
            CommandMenu("Passphrase") {
                Button("Generate") { model.regenerate() }
                    .keyboardShortcut("r")
                Button("Copy Passphrase") { model.copyCurrent() }
                    .keyboardShortcut("c", modifiers: [.command, .shift])
                    .disabled(model.current == nil)
                Button("Generate and Copy") { model.generateAndCopy(announce: false) }
                    .keyboardShortcut("g", modifiers: [.command, .shift])
                Button("Save to Keychain…") { model.pendingSave = model.current }
                    .keyboardShortcut("s")
                    .disabled(model.current == nil)
                Divider()
                ForEach(Array(Screen.allCases.enumerated()), id: \.element) { index, screen in
                    Button(screen.title) { model.screen = screen }
                        .keyboardShortcut(KeyEquivalent(Character(String(index + 1))))
                }
                Divider()
                Picker("Streamer Mode", selection: $streamer.setting) {
                    Text("Automatic").tag(StreamerModeSetting.automatic)
                    Text("Always On").tag(StreamerModeSetting.always)
                    Text("Off").tag(StreamerModeSetting.never)
                }
                ProfileMenu(model: model)
                Button("Reset Options to Defaults") { model.resetOptions() }
            }
        }

        MenuBarExtra(AppFlavour.name, systemImage: "key.horizontal.fill", isInserted: $model.showInMenuBar) {
            MenuBarMenu(model: model, streamer: streamer)
                .environment(\.secretsHidden, streamer.isActive)
        }

        Settings {
            SettingsView(model: model, updates: updates, streamer: streamer)
                .environment(\.secretsHidden, streamer.isActive)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated { NSApp.activate() }
    }

    /// Clicking the Dock icon with no window open brings the window back.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        true
    }

    /// The app keeps running in the menu bar after its window closes.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
