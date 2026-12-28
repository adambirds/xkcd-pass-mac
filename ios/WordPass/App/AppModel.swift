import Foundation
import Observation
import PassphraseKit
import XKCDPassCore

/// App state. Options and preferences persist in UserDefaults; passphrases
/// only ever go to the keychain.
@MainActor
@Observable
final class AppModel {
    static let shared = AppModel()

    /// Profiles a free copy can hold: the four starters and one more.
    static let freeProfileLimit = 5
    static let historyLimit = 500

    enum Tab: Hashable { case generate, saved, history, settings }

    let store: ProStore
    let privacy: PrivacyGuard

    var options: PassphraseOptions {
        didSet {
            guard options != oldValue else { return }
            save(options, key: SettingsKeys.options)
            rebuild()
        }
    }

    private(set) var wordSource: WordSource {
        didSet {
            guard wordSource != oldValue else { return }
            save(wordSource, key: SettingsKeys.wordSource)
            rebuild()
        }
    }

    var alternativeCount: Int {
        didSet {
            guard alternativeCount != oldValue else { return }
            defaults.set(alternativeCount, forKey: SettingsKeys.alternatives)
            regenerate()
        }
    }

    /// Seconds after copying before the clipboard is cleared (0 = never).
    var clearClipboardAfter: Int {
        didSet { defaults.set(clearClipboardAfter, forKey: SettingsKeys.clearAfter) }
    }

    /// Lets Universal Clipboard pass copied passphrases to other devices.
    var shareClipboard: Bool {
        didSet { defaults.set(shareClipboard, forKey: "shareClipboard") }
    }

    var hideWhenCaptured: Bool {
        didSet { defaults.set(hideWhenCaptured, forKey: "hideWhenCaptured") }
    }

    var keepHistory: Bool {
        didSet {
            defaults.set(keepHistory, forKey: SettingsKeys.keepHistory)
            if !keepHistory { clearHistory() }
        }
    }

    private(set) var profiles: [Profile] {
        didSet { save(profiles, key: SettingsKeys.profiles) }
    }

    private(set) var activeProfileID: Profile.ID? {
        didSet { save(activeProfileID, key: SettingsKeys.activeProfile) }
    }

    var tab: Tab = .generate
    var pendingSave: Passphrase?
    /// Set to show the Pro screen, led by this feature.
    var paywall: ProFeature?

    private(set) var current: Passphrase?
    private(set) var alternatives: [Passphrase] = []
    private(set) var entropy: Entropy?
    private(set) var wordCount = 0
    private(set) var problem: String?
    private(set) var history: [HistoryEntry] = []
    private(set) var savedItems: [KeychainItem] = []
    var savedProblem: String?
    /// Bumped on every copy so views can confirm it.
    private(set) var copyTick = 0

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let historyService: String
    @ObservationIgnored private let wordListFolder: URL
    @ObservationIgnored private var generator: PassphraseGenerator?
    @ObservationIgnored private var wantsCopy = false

    init(
        defaults: UserDefaults = .standard, historyService: String = "WordPass History",
        wordListFolder: URL = .applicationSupportDirectory.appending(path: "WordLists"),
        store: ProStore = ProStore()
    ) {
        self.defaults = defaults
        self.historyService = historyService
        self.wordListFolder = wordListFolder
        self.store = store
        privacy = PrivacyGuard(defaults: defaults)
        options = Self.load(PassphraseOptions.self, key: SettingsKeys.options, from: defaults) ?? PassphraseOptions()
        wordSource = Self.load(WordSource.self, key: SettingsKeys.wordSource, from: defaults) ?? .builtIn(.effLong)
        let savedProfiles = Self.load([Profile].self, key: SettingsKeys.profiles, from: defaults)
        let initial = savedProfiles ?? Profile.starters
        profiles = initial
        activeProfileID = savedProfiles == nil
            ? initial.first?.id : Self.load(UUID.self, key: SettingsKeys.activeProfile, from: defaults)
        alternativeCount = min(10, max(0, defaults.object(forKey: SettingsKeys.alternatives) as? Int ?? 3))
        clearClipboardAfter = defaults.object(forKey: SettingsKeys.clearAfter) as? Int ?? 60
        shareClipboard = defaults.bool(forKey: "shareClipboard")
        hideWhenCaptured = defaults.object(forKey: "hideWhenCaptured") as? Bool ?? true
        keepHistory = defaults.object(forKey: SettingsKeys.keepHistory) as? Bool ?? true
        if savedProfiles == nil {
            // Seed once, so the starters keep their IDs across launches.
            save(initial, key: SettingsKeys.profiles)
            save(activeProfileID, key: SettingsKeys.activeProfile)
        }
        if keepHistory, let data = Keychain.readData(service: historyService) {
            history = (try? JSONDecoder().decode([HistoryEntry].self, from: data)) ?? []
        }
        rebuild()
        refreshSaved()
        privacy.onReady = { [weak self] in
            guard let self else { return }
            copyIfRequested()
            // Catches refunds and approvals that arrived while suspended.
            Task { await self.store.refresh() }
        }
    }

    // MARK: - Pro

    /// True if Pro is owned; otherwise shows the Pro screen.
    func requirePro(_ feature: ProFeature) -> Bool {
        if store.isPro { return true }
        paywall = feature
        return false
    }

    // MARK: - Generating

    func regenerate() {
        let phrases = generator?.generate(count: 1 + alternativeCount) ?? []
        current = phrases.first
        alternatives = Array(phrases.dropFirst())
    }

    /// Swaps a suggestion with the main passphrase.
    func promote(_ passphrase: Passphrase) {
        guard let index = alternatives.firstIndex(of: passphrase) else { return }
        if let current { alternatives[index] = current } else { alternatives.remove(at: index) }
        current = passphrase
    }

    private func rebuild() {
        do {
            guard let words = words(for: wordSource) else {
                throw WordListProblem.unreadable
            }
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

    func resetOptions() {
        options = PassphraseOptions()
        wordSource = .builtIn(.effLong)
    }

    // MARK: - Copying

    func copy(_ passphrase: Passphrase) {
        copyText(passphrase.text)
        record(passphrase) { $0.copied = true }
    }

    private func copyText(_ text: String) {
        Clipboard.copy(text, clearAfter: clearClipboardAfter, shareWithDevices: shareClipboard)
        copyTick += 1
    }

    /// From a widget or shortcut: makes a passphrase and copies it once the
    /// app is on screen and unlocked.
    func requestCopy() {
        wantsCopy = true
        privacy.runWhenReady()
    }

    private func copyIfRequested() {
        guard wantsCopy else { return }
        wantsCopy = false
        Task {
            if !store.isLoaded { await store.refresh() }
            tab = .generate
            guard requirePro(.shortcuts) else { return }
            regenerate()
            if let current { copy(current) }
        }
    }

    // MARK: - Word lists

    enum WordListProblem: LocalizedError {
        case unreadable
        var errorDescription: String? { "Couldn't read your word list. Import it again or pick another list." }
    }

    static let freeWordLists: Set<BuiltInWordList> = [.effLong, .effShort]

    func choose(_ list: BuiltInWordList) {
        guard Self.freeWordLists.contains(list) || requirePro(.wordLists) else { return }
        wordSource = .builtIn(list)
    }

    var customWordListName: String? {
        if case .custom(let path) = wordSource { return path }
        return nil
    }

    /// Copies the file into the app and uses it. Only its name is stored:
    /// the app's folder moves when iOS updates it.
    func importWordList(from url: URL) throws {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let words = try WordList.load(contentsOf: url)
        try FileManager.default.createDirectory(at: wordListFolder, withIntermediateDirectories: true)
        let name = url.lastPathComponent
        try words.joined(separator: "\n").write(
            to: wordListFolder.appending(path: name), atomically: true, encoding: .utf8)
        if wordSource == .custom(path: name) { rebuild() } else { wordSource = .custom(path: name) }
    }

    private func words(for source: WordSource) -> [String]? {
        switch source {
        case .builtIn(let list): list.suitableWords
        case .custom(let name): try? WordList.load(contentsOf: wordListFolder.appending(path: name))
        }
    }

    // MARK: - Profiles

    var activeProfile: Profile? { profiles.first { $0.id == activeProfileID } }

    var isProfileModified: Bool {
        guard let activeProfile else { return false }
        return activeProfile.options != options || activeProfile.wordSource != wordSource
    }

    func applyProfile(_ id: Profile.ID) {
        guard let profile = profiles.first(where: { $0.id == id }) else { return }
        activeProfileID = id
        wordSource = profile.wordSource
        options = profile.options
    }

    var canAddProfile: Bool { store.isPro || profiles.count < Self.freeProfileLimit }

    func addProfile(named name: String) {
        guard canAddProfile || requirePro(.profiles) else { return }
        let profile = Profile(name: Self.cleanName(name), options: options, wordSource: wordSource)
        profiles.append(profile)
        activeProfileID = profile.id
    }

    func updateActiveProfile() {
        guard let index = profiles.firstIndex(where: { $0.id == activeProfileID }) else { return }
        profiles[index].options = options
        profiles[index].wordSource = wordSource
    }

    func renameProfile(_ id: Profile.ID, to name: String) {
        guard let index = profiles.firstIndex(where: { $0.id == id }) else { return }
        profiles[index].name = Self.cleanName(name)
    }

    func deleteProfiles(at offsets: IndexSet) {
        let ids = offsets.map { profiles[$0].id }
        profiles.removeAll { ids.contains($0.id) }
        if let active = activeProfileID, ids.contains(active) { activeProfileID = nil }
    }

    func moveProfiles(from offsets: IndexSet, to destination: Int) {
        var reordered = profiles
        let moving = offsets.map { reordered[$0] }
        let target = destination - offsets.filter { $0 < destination }.count
        for index in offsets.sorted(by: >) { reordered.remove(at: index) }
        reordered.insert(contentsOf: moving, at: target)
        profiles = reordered
    }

    private static func cleanName(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Untitled" : trimmed
    }

    // MARK: - History (Pro)

    private func record(_ passphrase: Passphrase, update: (inout HistoryEntry) -> Void) {
        guard keepHistory, store.isPro else { return }
        let now = Date.now
        var entry = history.first { $0.id == passphrase.id || $0.text == passphrase.text }
            ?? HistoryEntry(passphrase, at: now)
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
        Keychain.writeData(nil, service: historyService)
    }

    private func saveHistory() {
        Keychain.writeData(try? JSONEncoder().encode(history), service: historyService)
    }

    // MARK: - Saved passwords

    func refreshSaved() {
        do {
            savedItems = try Keychain.items()
        } catch {
            savedProblem = error.localizedDescription
        }
    }

    /// Throws `KeychainError.duplicate` if the item exists and `replacing` is false.
    func save(_ passphrase: Passphrase, request: KeychainSaveRequest, replacing: Bool) throws {
        try Keychain.save(request, password: passphrase.text, replacing: replacing)
        let name = request.kind == .website && request.trimmedName.isEmpty
            ? request.websiteURL?.host() ?? request.website : request.trimmedName
        record(passphrase) { entry in
            if !entry.savedAs.contains(name) { entry.savedAs.append(name) }
        }
        refreshSaved()
    }

    func password(of item: KeychainItem) -> String? {
        do {
            return try Keychain.password(for: item)
        } catch {
            savedProblem = "Couldn't read “\(item.name)”: \(error.localizedDescription)"
            return nil
        }
    }

    func copyPassword(of item: KeychainItem) {
        if let password = password(of: item) { copyText(password) }
    }

    func delete(_ item: KeychainItem) {
        do {
            try Keychain.delete(item)
        } catch {
            savedProblem = error.localizedDescription
        }
        refreshSaved()
    }

    // MARK: - Persistence

    private func save(_ value: some Encodable, key: String) {
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) }
    }

    private static func load<T: Decodable>(_ type: T.Type, key: String, from defaults: UserDefaults) -> T? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(type, from: $0) }
    }
}
