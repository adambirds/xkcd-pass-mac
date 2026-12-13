import XKCDPassCore
import PassphraseKit
import SwiftUI

/// Every passphrase copied or saved, newest first.
struct HistoryView: View {
    @Bindable var model: AppModel
    @State private var search = ""
    @State private var selection = Set<HistoryEntry.ID>()
    @State private var confirmClear = false

    private var entries: [HistoryEntry] {
        let query = search.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return model.history }
        return model.history.filter {
            $0.text.localizedCaseInsensitiveContains(query)
                || $0.savedAs.contains { $0.localizedCaseInsensitiveContains(query) }
        }
    }

    var body: some View {
        Group {
            if !model.keepHistory {
                ContentUnavailableView {
                    Label("History is off", systemImage: "clock.badge.xmark")
                } description: {
                    Text("Turn it on to keep the passphrases you copy and save.")
                } actions: {
                    Button("Turn On History") { model.keepHistory = true }
                }
            } else if model.history.isEmpty {
                ContentUnavailableView(
                    "No history yet", systemImage: "clock",
                    description: Text("Passphrases you copy or save to the keychain appear here."))
            } else {
                table
            }
        }
        .navigationTitle("History")
        .searchable(text: $search, prompt: "Search passphrases and names")
        .toolbar {
            ToolbarItem {
                Button("Clear History", systemImage: "trash") { confirmClear = true }
                    .disabled(model.history.isEmpty)
            }
        }
        .confirmationDialog("Clear all history?", isPresented: $confirmClear) {
            Button("Clear History", role: .destructive) { model.clearHistory() }
        } message: {
            Text("This removes every passphrase from the history. Items saved in the keychain are kept.")
        }
    }

    private var table: some View {
        Table(entries, selection: $selection) {
            TableColumn("Passphrase") { entry in
                PassphraseText(passphrase: entry.passphrase, size: 14)
                    .textSelection(.enabled)
            }
            .width(min: 220, ideal: 340)
            TableColumn("Used") { entry in
                VStack(alignment: .leading, spacing: 2) {
                    if !entry.savedAs.isEmpty {
                        Label(entry.savedAs.joined(separator: ", "), systemImage: "key.fill")
                            .foregroundStyle(.tint)
                    }
                    if entry.copied {
                        Label("Copied", systemImage: "doc.on.doc")
                            .foregroundStyle(.secondary)
                    }
                }
                .font(.callout)
                .lineLimit(1)
            }
            .width(min: 120, ideal: 180)
            TableColumn("Strength") { entry in
                let entropy = Entropy(bits: entry.bits)
                Text("\(entropy.strength.title) · \(Int(entry.bits.rounded())) bits")
                    .foregroundStyle(entropy.strength.colour)
                    .monospacedDigit()
            }
            .width(min: 110, ideal: 130)
            TableColumn("Last used") { entry in
                Text(entry.lastUsed, format: .relative(presentation: .named))
                    .foregroundStyle(.secondary)
                    .help(entry.lastUsed.formatted(date: .abbreviated, time: .shortened))
            }
            .width(min: 90, ideal: 120)
        }
        .contextMenu(forSelectionType: HistoryEntry.ID.self) { ids in
            if let entry = single(ids) {
                Button("Copy") { model.copy(entry.passphrase) }
                Button("Save to Keychain…") { model.pendingSave = entry.passphrase }
                Divider()
            }
            Button("Delete", role: .destructive) { model.deleteHistory(ids) }
        } primaryAction: { ids in
            if let entry = single(ids) { model.copy(entry.passphrase) }
        }
        .onDeleteCommand { model.deleteHistory(selection) }
    }

    private func single(_ ids: Set<HistoryEntry.ID>) -> HistoryEntry? {
        guard ids.count == 1, let id = ids.first else { return nil }
        return model.history.first { $0.id == id }
    }
}
