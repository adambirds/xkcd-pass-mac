import SwiftUI
import XKCDPassCore

struct SavedView: View {
    @Bindable var model: AppModel
    @State private var search = ""

    private var items: [KeychainItem] {
        let query = search.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return model.savedItems }
        return model.savedItems.filter { item in
            [item.name, item.account, item.server ?? ""].contains { $0.localizedCaseInsensitiveContains(query) }
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if model.savedItems.isEmpty {
                    ContentUnavailableView(
                        "Nothing saved yet", systemImage: "key",
                        description: Text("Tap Save on a passphrase to keep it here, encrypted on this device."))
                } else if items.isEmpty {
                    ContentUnavailableView.search(text: search)
                } else {
                    List(items) { item in
                        NavigationLink(value: item) {
                            VStack(alignment: .leading) {
                                Text(item.name)
                                if !item.account.isEmpty {
                                    Text(item.account).font(.footnote).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .swipeActions(edge: .leading) {
                            Button("Copy", systemImage: "doc.on.doc") { model.copyPassword(of: item) }.tint(.accentColor)
                        }
                    }
                }
            }
            .navigationTitle("Saved")
            .searchable(text: $search)
            .navigationDestination(for: KeychainItem.self) { SavedItemView(model: model, item: $0) }
            .alert(
                "Something Went Wrong",
                isPresented: Binding { model.savedProblem != nil } set: { if !$0 { model.savedProblem = nil } }
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(model.savedProblem ?? "")
            }
        }
    }
}

private struct SavedItemView: View {
    let model: AppModel
    let item: KeychainItem
    @Environment(\.dismiss) private var dismiss
    @Environment(\.secretsHidden) private var hidden
    @State private var password: String?
    @State private var showCopied = false
    @State private var confirmDelete = false

    /// Zero-width spaces let long passwords wrap without iOS adding a
    /// hyphen that isn't part of the password. For display only.
    private static func breakingAnywhere(_ password: String) -> String {
        password.map(String.init).joined(separator: "\u{200B}")
    }

    var body: some View {
        Form {
            Section("Password") {
                if hidden {
                    HiddenSecret()
                } else {
                    Text(password.map(Self.breakingAnywhere) ?? "••••••••••••")
                        .font(.body.monospaced())
                        .accessibilityLabel(password ?? "Hidden")
                        .accessibilityIdentifier("savedPassword")
                    Button(password == nil ? "Show" : "Hide") {
                        password = password == nil ? model.password(of: item) : nil
                    }
                }
                Button(showCopied ? "Copied" : "Copy") {
                    let before = model.copyTick
                    model.copyPassword(of: item)
                    showCopied = model.copyTick != before
                }
            }
            Section {
                if !item.account.isEmpty { LabeledContent("Account", value: item.account) }
                if let url = item.websiteURL { Link(item.server ?? "Website", destination: url) }
                if let notes = item.notes { LabeledContent("Notes", value: notes) }
                if let created = item.created {
                    LabeledContent("Saved", value: created.formatted(date: .abbreviated, time: .shortened))
                }
            }
            Section { Button("Delete", role: .destructive) { confirmDelete = true } }
        }
        .navigationTitle(item.name)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: showCopied) {
            guard showCopied else { return }
            try? await Task.sleep(for: .seconds(1.5))
            showCopied = false
        }
        .onDisappear { password = nil }
        .alert("Delete “\(item.name)”?", isPresented: $confirmDelete) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                model.delete(item)
                dismiss()
            }
        } message: {
            Text("The password can't be recovered.")
        }
    }
}
