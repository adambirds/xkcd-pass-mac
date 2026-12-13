import XKCDPassCore
import AppKit
import SwiftUI

/// The keychain items this app saved: copy, reveal, open the site or delete.
struct KeychainView: View {
    @Bindable var model: AppModel
    @State private var search = ""
    @State private var selection: KeychainItem.ID?
    @State private var revealed: [KeychainItem.ID: String] = [:]
    @State private var pendingDelete: KeychainItem?
    @Environment(\.secretsHidden) private var hidden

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
        // Anything revealed stays hidden after streamer mode ends, too.
        .onChange(of: hidden) { if hidden { revealed = [:] } }
        .confirmationDialog(
            "Delete “\(pendingDelete?.name ?? "")” from the keychain?",
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })
        ) {
            Button("Delete", role: .destructive) {
                if let item = pendingDelete {
                    revealed[item.id] = nil
                    model.deleteKeychainItem(item)
                }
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
                if hidden, !item.account.isEmpty {
                    Text("••••••").foregroundStyle(.secondary).help("Hidden while streaming")
                } else {
                    Text(item.account.isEmpty ? "—" : item.account)
                        .foregroundStyle(item.account.isEmpty ? .tertiary : .primary)
                }
            }
            .width(min: 90, ideal: 140)
            TableColumn("Password") { item in
                HStack {
                    if let password = revealed[item.id], !hidden {
                        Text(password)
                            .font(.system(.body, design: .monospaced))
                            .textSelection(.enabled)
                    } else {
                        Text("••••••••••••").foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 4)
                    Button {
                        toggleReveal(item)
                    } label: {
                        Image(systemName: revealed[item.id] == nil ? "eye" : "eye.slash")
                    }
                    .buttonStyle(.borderless)
                    .disabled(hidden)
                    .help(hidden ? "Hidden while streaming" : revealed[item.id] == nil ? "Show" : "Hide")
                    Button {
                        model.copyPassword(of: item)
                    } label: {
                        Image(systemName: "doc.on.doc")
                    }
                    .buttonStyle(.borderless)
                    .help("Copy")
                }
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
                Button("Copy Password") { model.copyPassword(of: item) }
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
            if let item = item(ids) { model.copyPassword(of: item) }
        }
        .onDeleteCommand {
            if let id = selection { pendingDelete = model.keychainItems.first { $0.id == id } }
        }
    }

    private func item(_ ids: Set<KeychainItem.ID>) -> KeychainItem? {
        guard let id = ids.first else { return nil }
        return model.keychainItems.first { $0.id == id }
    }

    private func toggleReveal(_ item: KeychainItem) {
        if revealed[item.id] != nil {
            revealed[item.id] = nil
            return
        }
        do {
            revealed[item.id] = try model.password(for: item)
        } catch {
            // Shown in the banner; user cancelled prompts land here too.
            model.refreshKeychain()
        }
    }
}
