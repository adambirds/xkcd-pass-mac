import XKCDPassCore
import SwiftUI

struct SettingsView: View {
    @Bindable var model: AppModel
    let updates: Updates

    var body: some View {
        TabView {
            GeneralSettings(model: model)
                .tabItem { Label("General", systemImage: "gearshape") }
            CommandLineSettings()
                .tabItem { Label("Command Line", systemImage: "terminal") }
            PrivacySettings(model: model)
                .tabItem { Label("Privacy", systemImage: "hand.raised") }
            UpdatesSettings(updates: updates)
                .tabItem { Label("Updates", systemImage: "arrow.down.circle") }
        }
        .frame(width: 540, height: 400)
    }
}

private struct GeneralSettings: View {
    @Bindable var model: AppModel

    var body: some View {
        Form {
            Section {
                Toggle("Show in the menu bar", isOn: $model.showInMenuBar)
                Toggle("Show in the Dock", isOn: $model.showInDock)
                Text("One of the two stays on, so you can always get back to the app.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section {
                Toggle("Generate and copy with \(Hotkey.Combo.generateAndCopy.display)", isOn: $model.hotkeyEnabled)
                if model.hotkeyFailed {
                    Label("Another app already uses \(Hotkey.Combo.generateAndCopy.display).", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                } else {
                    Text("Works from any app: a fresh passphrase with your current options goes straight to the clipboard.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
    }
}

private struct PrivacySettings: View {
    @Bindable var model: AppModel

    var body: some View {
        Form {
            Section {
                Picker("Clear the clipboard", selection: $model.clearClipboardAfter) {
                    Text("After 30 seconds").tag(30)
                    Text("After 1 minute").tag(60)
                    Text("After 2 minutes").tag(120)
                    Text("After 5 minutes").tag(300)
                    Text("Never").tag(0)
                }
                Text("Only if the passphrase is still on the clipboard; anything you copy afterwards is left alone. Copied passphrases are also marked so clipboard managers don't save them.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section {
                Toggle("Keep a history of copied and saved passphrases", isOn: $model.keepHistory)
                Text("The history is stored encrypted in your login keychain, never in a plain file. Turning it off deletes it. It keeps the latest \(AppModel.historyLimit).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

private struct UpdatesSettings: View {
    let updates: Updates
    @State private var automatic = false

    var body: some View {
        Form {
            Section {
                LabeledContent(AppFlavour.name, value: Updates.versionText)
                if updates.isAvailable {
                    Toggle("Install updates automatically", isOn: $automatic)
                        .onChange(of: automatic) { _, on in updates.automaticallyUpdates = on }
                    Text("\(AppFlavour.name) checks GitHub for a new release every few hours.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button("Check for Updates…") { updates.checkForUpdates() }
                        .disabled(!updates.canCheck)
                } else {
                    Text("Local builds don't update themselves. Install XKCDPass from the latest GitHub release to get updates.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { automatic = updates.automaticallyUpdates }
    }
}

private struct CommandLineSettings: View {
    @State private var tool = CommandLineTool()

    var body: some View {
        Form {
            Section {
                LabeledContent("xkcdpass") {
                    if tool.isInstalled {
                        Label("Installed", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    } else {
                        Text("Not installed").foregroundStyle(.secondary)
                    }
                }
                if tool.isInstalled {
                    Button("Uninstall") { tool.uninstall() }
                } else {
                    Button("Install Command Line Tool…") { tool.install() }
                        .disabled(tool.toolURL == nil)
                }
                Text("Links \(CommandLineTool.linkPath) to the tool inside the app, so it updates with the app. macOS may ask for an administrator password.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if tool.isBlocked {
                    Label("Something else is already at \(CommandLineTool.linkPath); installing replaces it.", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
                if let problem = tool.problem {
                    Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
                }
            }
            Section("Examples") {
                VStack(alignment: .leading, spacing: 6) {
                    Text("xkcdpass").monospaced()
                    Text("xkcdpass -c 5 -d - --padding-digits-num 4").monospaced()
                    Text("xkcdpass -p \"Strict sites\" --copy").monospaced()
                    Text("xkcdpass --save-website github.com --account me").monospaced()
                    Text("xkcdpass --help").monospaced()
                }
                .textSelection(.enabled)
                .font(.callout)
            }
        }
        .formStyle(.grouped)
        .onAppear { tool.refresh() }
    }
}
