import Foundation
import PassphraseKit

/// Where words come from: a list that ships with the app or a file the
/// user picked.
public enum WordSource: Codable, Hashable, Sendable {
    case builtIn(BuiltInWordList)
    case custom(path: String)

    /// The words, or nil if a custom file can't be read.
    public func loadWords() -> [String]? {
        switch self {
        case .builtIn(let list): list.words
        case .custom(let path): try? WordList.load(contentsOf: URL(fileURLWithPath: path))
        }
    }
}

/// A named set of generator settings: every option plus the word list.
public struct Profile: Codable, Identifiable, Hashable, Sendable {
    public var id = UUID()
    public var name: String
    public var options: PassphraseOptions
    public var wordSource: WordSource

    public init(id: UUID = UUID(), name: String, options: PassphraseOptions, wordSource: WordSource) {
        self.id = id
        self.name = name
        self.options = options
        self.wordSource = wordSource
    }

    /// The profiles a fresh install starts with.
    public static var starters: [Profile] {
        var easy = PassphraseOptions()
        easy.wordCount = 5
        easy.minLength = 3
        easy.maxLength = 6
        easy.caseStyle = .lower
        easy.separator = .hyphen
        easy.digitCount = 0

        var strict = PassphraseOptions()
        strict.wordCount = 4
        strict.separator = .hyphen
        strict.digitCount = 2
        strict.appendSymbol = true

        var maximum = PassphraseOptions()
        maximum.wordCount = 7
        maximum.caseStyle = .random
        maximum.separator = .randomSymbol
        maximum.digitCount = 4

        return [
            Profile(name: "Default", options: PassphraseOptions(), wordSource: .builtIn(.effLong)),
            Profile(name: "Easy to type", options: easy, wordSource: .builtIn(.effShort)),
            Profile(name: "Strict sites", options: strict, wordSource: .builtIn(.effLong)),
            Profile(name: "Maximum", options: maximum, wordSource: .builtIn(.effLong)),
        ]
    }
}

/// The app's saved settings in UserDefaults. The command-line tool reads the
/// released app's domain (or the dev app's) to use its profiles.
public enum SettingsKeys {
    public static let options = "options"
    public static let wordSource = "wordSource"
    public static let alternatives = "alternativeCount"
    public static let clearAfter = "clearClipboardAfter"
    public static let keepHistory = "keepHistory"
    public static let hotkey = "hotkeyEnabled"
    public static let menuBar = "showInMenuBar"
    public static let dock = "showInDock"
    public static let profiles = "profiles"
    public static let activeProfile = "activeProfile"
    public static let streamerMode = "streamerMode"
    public static let streamerApps = "streamerWatchedApps"
    public static let streamerDetectCapture = "streamerDetectCapture"
}

public struct SavedSettings {
    public static let releaseDomain = "app.xkcdpass.mac"
    public static let devDomain = "app.xkcdpass.mac.dev"

    let defaults: UserDefaults

    public init(domain: String = SavedSettings.releaseDomain) {
        defaults = UserDefaults(suiteName: domain) ?? .standard
    }

    func load<T: Decodable>(_ type: T.Type, key: String) -> T? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(type, from: $0) }
    }

    /// The app's profiles, or the starter set if it has never run.
    public var profiles: [Profile] { load([Profile].self, key: SettingsKeys.profiles) ?? Profile.starters }

    /// The options and word list the app currently shows.
    public var current: Profile {
        Profile(
            name: "current",
            options: load(PassphraseOptions.self, key: SettingsKeys.options) ?? PassphraseOptions(),
            wordSource: load(WordSource.self, key: SettingsKeys.wordSource) ?? .builtIn(.effLong))
    }

    /// Finds a profile by name, ignoring case; "current" is the app's current settings.
    public func profile(named name: String) -> Profile? {
        if name.lowercased() == "current" { return current }
        return profiles.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }
    }
}
