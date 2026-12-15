import XKCDPassCore
import AppKit
import SwiftUI

/// The keychain items this app saved: copy, reveal, open the site or delete.
struct KeychainView: View {
    @Bindable var model: AppModel
    @State private var search = ""
    @State private var selection: KeychainItem.ID?
    @State private var pendingDelete: KeychainItem?

    private var items: [KeychainItem] {
        let query = search.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return model.keychainItems }
        return model.keychainItems.filter {
            $0.name.localizedCaseInsensitiveContains(query)
                || $0.account.localizedCaseInsensitiveContains(query)
                || ($0.server ?? "").localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            if let problem = model.keychainProblem {
                Label(problem, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(.orange.opacity(0.1))
            }
            if model.keychainItems.isEmpty {
                ContentUnavailableView(
                    "Nothing saved yet", systemImage: "key",
                    description: Text("Use Save to Keychain… (⌘S) on a passphrase to keep it under a name or for a website."))
            } else {
                table
            }
        }
        .navigationTitle("Saved in Keychain")
        .searchable(text: $search, prompt: "Search names, sites and accounts")
        .toolbar {
            ToolbarItem {
                Button("Open Keychain Access", systemImage: "arrow.up.forward.app") {
                    NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Library/CoreServices/Applications/Keychain Access.app"))
                }
                .help("Open Keychain Access")
            }
            ToolbarItem {
                Button("Refresh", systemImage: "arrow.clockwise") { model.refreshKeychain() }
            }
        }
        .onAppear { model.refreshKeychain() }
        .confirmationDialog(
            "Delete “\(pendingDelete?.name ?? "")” from the keychain?",
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })
        ) {
            Button("Delete", role: .destructive) {
                if let item = pendingDelete { model.deleteKeychainItem(item) }
            }
        } message: {
            Text("The password is removed from your login keychain. This can't be undone.")
        }
    }

    private var table: some View {
        Table(items, selection: $selection) {
            TableColumn("Name") { item in
                Label(item.name, systemImage: item.kind == .website ? "globe" : "key")
            }
            .width(min: 140, ideal: 200)
            TableColumn("Website") { item in
                if let url = item.websiteURL {
                    Link(item.server ?? url.absoluteString, destination: url)
                } else {
                    Text("—").foregroundStyle(.tertiary)
                }
            }
            .width(min: 110, ideal: 160)
            TableColumn("Account") { item in
                AccountCell(account: item.account)
            }
            .width(min: 90, ideal: 140)
            TableColumn("Password") { item in
                // Its own view with its own state: Table keeps its row views
                // and doesn't redraw them when this page's state changes.
                PasswordCell(model: model, item: item)
            }
            .width(min: 180, ideal: 280)
            TableColumn("Modified") { item in
                if let date = item.modified ?? item.created {
                    Text(date, format: .dateTime.day().month().year())
                        .foregroundStyle(.secondary)
                }
            }
            .width(min: 80, ideal: 100)
        }
        .contextMenu(forSelectionType: KeychainItem.ID.self) { ids in
            if let item = item(ids) {
                Button("Copy Password") { copy(item) }
                if !item.account.isEmpty {
                    Button("Copy Account") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(item.account, forType: .string)
                    }
                }
                if let url = item.websiteURL {
                    Button("Open Website") { NSWorkspace.shared.open(url) }
                }
                Divider()
                Button("Delete…", role: .destructive) { pendingDelete = item }
            }
        } primaryAction: { ids in
            if let item = item(ids) { copy(item) }
        }
        .onDeleteCommand {
            if let id = selection { pendingDelete = model.keychainItems.first { $0.id == id } }
        }
    }

    private func copy(_ item: KeychainItem) {
        if model.copyPassword(of: item) { Toast.show("Password copied", symbol: "checkmark.circle") }
    }

    private func item(_ ids: Set<KeychainItem.ID>) -> KeychainItem? {
        guard let id = ids.first else { return nil }
        return model.keychainItems.first { $0.id == id }
    }
}

private struct AccountCell: View {
    let account: String
    @Environment(\.secretsHidden) private var hidden

    var body: some View {
        if account.isEmpty {
            Text("—").foregroundStyle(.tertiary)
        } else if hidden {
            Text("••••••").foregroundStyle(.secondary).help("Hidden while streaming")
        } else {
            Text(account)
        }
    }
}

/// The password column: masked text, Show/Hide and Copy, with feedback.
private struct PasswordCell: View {
    let model: AppModel
    let item: KeychainItem
    @Environment(\.secretsHidden) private var hidden
    @State private var revealed: String?
    @State private var copied = false

    var body: some View {
        HStack {
            if let revealed, !hidden {
                Text(revealed)
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            } else {
                Text("••••••••••••").foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Button {
                toggle()
            } label: {
                Image(systemName: revealed == nil || hidden ? "eye" : "eye.slash")
            }
            .buttonStyle(.borderless)
            .disabled(hidden)
            .help(hidden ? "Hidden while streaming" : revealed == nil ? "Show" : "Hide")
            .accessibilityLabel(revealed == nil ? "Show" : "Hide")
            Button {
                copy()
            } label: {
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    .foregroundStyle(copied ? AnyShapeStyle(.green) : AnyShapeStyle(.tint))
            }
            .buttonStyle(.borderless)
            .help(copied ? "Copied" : "Copy")
            .accessibilityLabel("Copy")
        }
        // Anything revealed is hidden again when streamer mode starts.
        .onChange(of: hidden) { if hidden { revealed = nil } }
    }

    private func toggle() {
        if revealed != nil {
            revealed = nil
            return
        }
        revealed = model.password(of: item)
    }

    private func copy() {
        guard model.copyPassword(of: item) else { return }
        copied = true
        Toast.show("Password copied", symbol: "checkmark.circle")
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            copied = false
        }
    }
}
