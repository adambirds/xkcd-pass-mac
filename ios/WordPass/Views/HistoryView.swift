import PassphraseKit
import SwiftUI
import XKCDPassCore

struct HistoryView: View {
    @Bindable var model: AppModel
    @State private var search = ""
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
        NavigationStack {
            Group {
                // Anything already recorded stays visible, even without Pro.
                if !model.history.isEmpty {
                    list
                } else if !model.store.isPro {
                    ContentUnavailableView {
                        Label("Keep a history", systemImage: "clock.arrow.circlepath")
                    } description: {
                        Text("WordPass Pro remembers the passphrases you copy and save, encrypted on this device.")
                    } actions: {
                        Button("See WordPass Pro") { model.paywall = .history }.buttonStyle(.borderedProminent)
                    }
                } else if !model.keepHistory {
                    ContentUnavailableView {
                        Label("History is off", systemImage: "clock.badge.xmark")
                    } actions: {
                        Button("Turn On History") { model.keepHistory = true }
                    }
                } else {
                    ContentUnavailableView(
                        "No history yet", systemImage: "clock",
                        description: Text("Passphrases you copy or save appear here."))
                }
            }
            .navigationTitle("History")
        }
    }

    private var list: some View {
        List {
            ForEach(entries) { entry in
                VStack(alignment: .leading, spacing: 6) {
                    PassphraseText(passphrase: entry.passphrase)
                    HStack {
                        if entry.savedAs.isEmpty {
                            Text("Copied")
                        } else {
                            Label(entry.savedAs.joined(separator: ", "), systemImage: "key.fill").lineLimit(1)
                        }
                        Spacer()
                        Text(entry.lastUsed, format: .relative(presentation: .named))
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
                .swipeActions(edge: .leading) {
                    Button("Copy", systemImage: "doc.on.doc") { model.copy(entry.passphrase) }.tint(.accentColor)
                }
                .contextMenu {
                    Button("Copy", systemImage: "doc.on.doc") { model.copy(entry.passphrase) }
                    Button("Save…", systemImage: "key") { model.pendingSave = entry.passphrase }
                    Button("Delete", systemImage: "trash", role: .destructive) { model.deleteHistory([entry.id]) }
                }
            }
            .onDelete { offsets in model.deleteHistory(Set(offsets.map { entries[$0].id })) }
        }
        .searchable(text: $search)
        .toolbar { Button("Clear", role: .destructive) { confirmClear = true } }
        .alert("Clear all history?", isPresented: $confirmClear) {
            Button("Cancel", role: .cancel) {}
            Button("Clear", role: .destructive) { model.clearHistory() }
        } message: {
            Text("Passwords under Saved are kept.")
        }
    }
}
