import Foundation
import PassphraseKit
import XKCDPassCore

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
