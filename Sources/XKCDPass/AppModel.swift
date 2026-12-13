import AppKit
import Observation
import PassphraseKit

/// Where words come from: a list that ships with the app or a file the
/// user picked.
enum WordSource: Codable, Hashable {
    case builtIn(BuiltInWordList)
    case custom(path: String)
}

/// A passphrase the user copied or saved. The history lives in the login
/// keychain (encrypted), never in a plain file.
struct HistoryEntry: Identifiable, Codable, Hashable {
    let id: UUID
    let parts: [Passphrase.Part]
    let bits: Double
    let created: Date
    var lastUsed: Date
    var copied = false
    /// Names of Keychain items it was saved as.
    var savedAs: [String] = []

    init(_ passphrase: Passphrase, at date: Date) {
        id = passphrase.id
        parts = passphrase.parts
        bits = passphrase.entropy.bits
        created = date
        lastUsed = date
    }

    var passphrase: Passphrase { Passphrase(id: id, parts: parts, entropy: Entropy(bits: bits)) }
    var text: String { parts.map(\.text).joined() }
}

/// App state: the options, the current passphrases, the history, Keychain
/// items and app preferences. Options and preferences persist in
/// UserDefaults; passphrases only ever go to the keychain.
@MainActor
@Observable
final class AppModel {
    var options: PassphraseOptions {
        didSet {
            guard options != oldValue else { return }
            save(options, key: Keys.options)
            rebuild()
        }
    }

    var wordSource: WordSource {
        didSet {
            guard wordSource != oldValue else { return }
            save(wordSource, key: Keys.wordSource)
            loadCustomWords()
            rebuild()
        }
    }

    /// How many extra suggestions to show under the main one (0–10).
    var alternativeCount: Int {
        didSet {
            defaults.set(alternativeCount, forKey: Keys.alternatives)
            regenerate()
        }
    }

    /// Seconds after copying before the clipboard is cleared (0 = never).
    var clearClipboardAfter: Int {
        didSet { defaults.set(clearClipboardAfter, forKey: Keys.clearAfter) }
    }

    var keepHistory: Bool {
        didSet {
            defaults.set(keepHistory, forKey: Keys.keepHistory)
            if !keepHistory { clearHistory() }
        }
    }

    var hotkeyEnabled: Bool {
        didSet {
            defaults.set(hotkeyEnabled, forKey: Keys.hotkey)
            updateHotkey()
        }
    }

    var showInMenuBar: Bool {
        didSet {
            defaults.set(showInMenuBar, forKey: Keys.menuBar)
            if !showInMenuBar && !showInDock { showInDock = true }
        }
    }

    var showInDock: Bool {
        didSet {
            defaults.set(showInDock, forKey: Keys.dock)
            if !showInDock && !showInMenuBar { showInMenuBar = true }
            applyActivationPolicy()
        }
    }

    /// The sidebar selection.
    var screen: Screen? = .generate
    /// The passphrase the Save to Keychain sheet is open for.
    var pendingSave: Passphrase?

    /// Saved sets of options; the active one is what the hotkey and menu
    /// bar use (they always use the current options).
    var profiles: [Profile] {
        didSet { save(profiles, key: Keys.profiles) }
    }

    var activeProfileID: Profile.ID? {
        didSet { save(activeProfileID, key: Keys.activeProfile) }
    }

    private(set) var current: Passphrase?
    private(set) var alternatives: [Passphrase] = []
    private(set) var history: [HistoryEntry] = []
    private(set) var keychainItems: [KeychainItem] = []
    private(set) var keychainProblem: String?
    private(set) var entropy: Entropy?
    private(set) var wordCount = 0
    private(set) var problem: String?
    private(set) var customWordListName: String?
    private(set) var hotkeyFailed = false
    /// Bumped on every copy so views can flash a "Copied" badge.
    private(set) var copyTick = 0

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var generator: PassphraseGenerator?
    @ObservationIgnored private var customWords: [String]?
    @ObservationIgnored private let clipboard = Clipboard()
    @ObservationIgnored private var hotkey: Hotkey?

    static let historyLimit = 500
    private static var historyService: String { "\(AppFlavour.name) History" }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        options = Self.load(PassphraseOptions.self, key: Keys.options, from: defaults) ?? PassphraseOptions()
        wordSource = Self.load(WordSource.self, key: Keys.wordSource, from: defaults) ?? .builtIn(.effLong)
        let savedProfiles = Self.load([Profile].self, key: Keys.profiles, from: defaults)
        let initialProfiles = savedProfiles ?? Profile.starters
        profiles = initialProfiles
        activeProfileID = savedProfiles == nil
            ? initialProfiles.first?.id
            : Self.load(UUID.self, key: Keys.activeProfile, from: defaults)
        alternativeCount = (defaults.object(forKey: Keys.alternatives) as? Int ?? 4).clamped(to: 0...10)
        clearClipboardAfter = defaults.object(forKey: Keys.clearAfter) as? Int ?? 60
        keepHistory = defaults.object(forKey: Keys.keepHistory) as? Bool ?? true
        hotkeyEnabled = defaults.object(forKey: Keys.hotkey) as? Bool ?? true
        showInMenuBar = defaults.object(forKey: Keys.menuBar) as? Bool ?? true
        showInDock = defaults.object(forKey: Keys.dock) as? Bool ?? true
        if savedProfiles == nil {
            // Seed once, so the starters keep their IDs across launches.
            save(initialProfiles, key: Keys.profiles)
            save(activeProfileID, key: Keys.activeProfile)
        }
        loadCustomWords()
        rebuild()
        if keepHistory, let data = Keychain.readData(service: Self.historyService) {
            history = (try? JSONDecoder().decode([HistoryEntry].self, from: data)) ?? []
        }
        // After launch, once NSApp exists. The activation policy also makes
        // `swift run` (no app bundle) show a Dock icon and menu bar.
        Task { @MainActor in
            self.applyActivationPolicy()
            self.updateHotkey()
            self.refreshKeychain()
        }
        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.clipboard.clearIfOurs() }
        }
    }

    // MARK: - Generating

    func regenerate() {
        guard let generator else {
            current = nil
            alternatives = []
            return
        }
        let phrases = generator.generate(count: 1 + alternativeCount)
        current = phrases.first
        alternatives = Array(phrases.dropFirst())
    }

    /// Makes an alternative the main passphrase.
    func promote(_ passphrase: Passphrase) {
        guard let index = alternatives.firstIndex(of: passphrase) else { return }
        if let current { alternatives[index] = current } else { alternatives.remove(at: index) }
        current = passphrase
    }

    func copy(_ passphrase: Passphrase) {
        clipboard.copy(passphrase.text, clearAfter: clearClipboardAfter)
        copyTick += 1
        record(passphrase) { $0.copied = true }
    }

    // MARK: - History

    private func record(_ passphrase: Passphrase, update: (inout HistoryEntry) -> Void) {
        guard keepHistory else { return }
        let now = Date.now
        var entry = history.first { $0.id == passphrase.id || $0.text == passphrase.text } ?? HistoryEntry(passphrase, at: now)
        entry.lastUsed = now
        update(&entry)
        history.removeAll { $0.id == entry.id }
        history.insert(entry, at: 0)
        if history.count > Self.historyLimit { history.removeLast(history.count - Self.historyLimit) }
        saveHistory()
    }

    func deleteHistory(_ ids: Set<HistoryEntry.ID>) {
        history.removeAll { ids.contains($0.id) }
        saveHistory()
    }

    func clearHistory() {
        history = []
        Keychain.writeData(nil, service: Self.historyService)
    }

    private func saveHistory() {
        guard keepHistory else { return }
        Keychain.writeData(try? JSONEncoder().encode(history), service: Self.historyService)
    }

    // MARK: - Keychain

    func refreshKeychain() {
        do {
            keychainItems = try Keychain.items()
            keychainProblem = nil
        } catch {
            keychainProblem = error.localizedDescription
        }
    }

    /// Throws `KeychainError.duplicate` when an item with the same name (or
    /// website) and account exists and `replacing` is false.
    func saveToKeychain(_ passphrase: Passphrase, request: KeychainSaveRequest, replacing: Bool) throws {
        try Keychain.save(request, password: passphrase.text, replacing: replacing)
        let name = request.kind == .website && request.trimmedName.isEmpty
            ? request.websiteURL?.host() ?? request.website : request.trimmedName
        record(passphrase) { entry in
            if !entry.savedAs.contains(name) { entry.savedAs.append(name) }
        }
        refreshKeychain()
    }

    func password(for item: KeychainItem) throws -> String {
        try Keychain.password(for: item)
    }

    func copyPassword(of item: KeychainItem) {
        do {
            clipboard.copy(try Keychain.password(for: item), clearAfter: clearClipboardAfter)
            copyTick += 1
        } catch {
            keychainProblem = error.localizedDescription
        }
    }

    func deleteKeychainItem(_ item: KeychainItem) {
        do {
            try Keychain.delete(item)
        } catch {
            keychainProblem = error.localizedDescription
        }
        refreshKeychain()
    }

    func copyCurrent() {
        if let current { copy(current) }
    }

    /// The global hotkey and the menu bar: a fresh passphrase straight to
    /// the clipboard.
    func generateAndCopy(announce: Bool) {
        regenerate()
        guard let current else {
            if announce { Toast.show(problem ?? "Couldn't make a passphrase", symbol: "exclamationmark.triangle") }
            return
        }
        copy(current)
        if announce { Toast.show("Passphrase copied", symbol: "checkmark.circle") }
    }

    func resetOptions() {
        options = PassphraseOptions()
        wordSource = .builtIn(.effLong)
    }

    // MARK: - Word lists

    func useCustomWordList(at url: URL) {
        do {
            _ = try WordList.load(contentsOf: url)
            if wordSource == .custom(path: url.path) {
                loadCustomWords()
                rebuild()
            } else {
                wordSource = .custom(path: url.path)
            }
        } catch {
            problem = error.localizedDescription
        }
    }

    private func loadCustomWords() {
        guard case .custom(let path) = wordSource else {
            customWords = nil
            customWordListName = nil
            return
        }
        let url = URL(fileURLWithPath: path)
        customWordListName = url.lastPathComponent
        customWords = try? WordList.load(contentsOf: url)
    }

    private var sourceWords: [String]? {
        switch wordSource {
        case .builtIn(let list): list.words
        case .custom: customWords
        }
    }

    private func rebuild() {
        guard let words = sourceWords else {
            generator = nil
            entropy = nil
            wordCount = 0
            problem = "Couldn't read \(customWordListName ?? "the word list"). Choose it again or pick another list."
            regenerate()
            return
        }
        do {
            let generator = try PassphraseGenerator(words: words, options: options)
            self.generator = generator
            entropy = generator.entropy
            wordCount = generator.words.count
            problem = nil
        } catch {
            generator = nil
            entropy = nil
            wordCount = 0
            problem = error.localizedDescription
        }
        regenerate()
    }

    // MARK: - App behaviour

    private func applyActivationPolicy() {
        guard NSApp != nil else { return }
        NSApp.setActivationPolicy(showInDock ? .regular : .accessory)
    }

    private func updateHotkey() {
        hotkey = nil
        hotkeyFailed = false
        guard hotkeyEnabled else { return }
        hotkey = Hotkey(combo: .generateAndCopy) { [weak self] in
            self?.generateAndCopy(announce: true)
        }
        hotkeyFailed = hotkey == nil
    }

    // MARK: - Persistence

    private enum Keys {
        static let options = "options"
        static let wordSource = "wordSource"
        static let alternatives = "alternativeCount"
        static let clearAfter = "clearClipboardAfter"
        static let keepHistory = "keepHistory"
        static let hotkey = "hotkeyEnabled"
        static let menuBar = "showInMenuBar"
        static let dock = "showInDock"
        static let profiles = "profiles"
        static let activeProfile = "activeProfile"
    }

    private func save(_ value: some Encodable, key: String) {
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) }
    }

    private static func load<T: Decodable>(_ type: T.Type, key: String, from defaults: UserDefaults) -> T? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(type, from: $0) }
    }
}

extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
