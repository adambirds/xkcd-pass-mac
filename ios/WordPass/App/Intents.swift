import AppIntents

struct ProRequired: Error, CustomLocalizedStringResourceConvertible {
    var localizedStringResource: LocalizedStringResource {
        "Shortcuts are part of WordPass Pro. Open WordPass to unlock it."
    }
}

/// Hands a new passphrase to the next step of a shortcut.
struct GeneratePassphraseIntent: AppIntent {
    static let title: LocalizedStringResource = "Generate Passphrase"
    static let description = IntentDescription("Makes a passphrase with your current WordPass options.")

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        guard await ProStore.ownsPro() else { throw ProRequired() }
        let model = AppModel.shared
        model.regenerate()
        guard let passphrase = model.current else { throw AppModel.WordListProblem.unreadable }
        return .result(value: passphrase.text)
    }
}

/// Opens WordPass, which copies a new passphrase.
struct CopyPassphraseIntent: AppIntent {
    static let title: LocalizedStringResource = "Copy New Passphrase"
    static let description = IntentDescription("Opens WordPass and copies a new passphrase.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AppModel.shared.requestCopy()
        return .result()
    }
}

struct WordPassShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CopyPassphraseIntent(),
            phrases: ["Copy a new passphrase with \(.applicationName)", "New \(.applicationName) passphrase"],
            shortTitle: "Copy New Passphrase", systemImageName: "key.fill")
    }
}
