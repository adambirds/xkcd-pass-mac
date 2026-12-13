import Foundation
import PassphraseKit

/// A named set of generator settings: every option plus the word list.
struct Profile: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var options: PassphraseOptions
    var wordSource: WordSource

    /// The profiles a fresh install starts with.
    static var starters: [Profile] {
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

extension AppModel {
    var activeProfile: Profile? { profiles.first { $0.id == activeProfileID } }

    /// The current options differ from the active profile's.
    var isProfileModified: Bool {
        guard let profile = activeProfile else { return false }
        return profile.options != options || profile.wordSource != wordSource
    }

    func applyProfile(_ id: Profile.ID) {
        guard let profile = profiles.first(where: { $0.id == id }) else { return }
        activeProfileID = id
        wordSource = profile.wordSource
        options = profile.options
    }

    /// Saves the current settings as a new profile and makes it active.
    func saveAsNewProfile(named name: String) {
        let profile = Profile(name: Self.cleanName(name), options: options, wordSource: wordSource)
        profiles.append(profile)
        activeProfileID = profile.id
    }

    /// Writes the current settings into the active profile.
    func updateActiveProfile() {
        guard let index = profiles.firstIndex(where: { $0.id == activeProfileID }) else { return }
        profiles[index].options = options
        profiles[index].wordSource = wordSource
    }

    func revertToActiveProfile() {
        if let id = activeProfileID { applyProfile(id) }
    }

    func renameProfile(_ id: Profile.ID, to name: String) {
        guard let index = profiles.firstIndex(where: { $0.id == id }) else { return }
        profiles[index].name = Self.cleanName(name)
    }

    func deleteProfile(_ id: Profile.ID) {
        profiles.removeAll { $0.id == id }
        if activeProfileID == id { activeProfileID = nil }
    }

    static func cleanName(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Untitled" : trimmed
    }
}
