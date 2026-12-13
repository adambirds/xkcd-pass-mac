import Foundation
import PassphraseKit
import Testing
import XKCDPassCore

@testable import XKCDPassCLI

@Suite struct CLITests {
    /// Settings from an empty domain: the starter profiles.
    let settings = SavedSettings(domain: "app.xkcdpass.tests.\(UUID().uuidString)")

    @Test func defaultsMatchThePythonCLI() throws {
        let command = try XKCDPassCommand.parse([])
        let resolved = try command.resolve(using: settings)
        #expect(resolved.options == PassphraseOptions())
        #expect(resolved.source == .builtIn(.effLong))
    }

    @Test func pythonFlagsMap() throws {
        let command = try XKCDPassCommand.parse([
            "-d", "_", "-c", "5", "--min", "5", "--max", "7", "--padding-digits-num", "4",
            "-n", "6", "-C", "upper", "-w", "eff-short", "-v", "[a-z]",
        ])
        let (options, source) = try command.resolve(using: settings)
        #expect(options.separator == .underscore)
        #expect(options.minLength == 5 && options.maxLength == 7)
        #expect(options.digitCount == 4)
        #expect(options.wordCount == 6)
        #expect(options.caseStyle == .upper)
        #expect(options.validCharacters == "[a-z]")
        #expect(source == .builtIn(.effShort))
        #expect(command.count == 5)
    }

    @Test func noPaddingDigitsWins() throws {
        let command = try XKCDPassCommand.parse(["--padding-digits-num", "5", "--no-padding-digits"])
        #expect(try command.resolve(using: settings).options.digitCount == 0)
    }

    @Test func capitalizeIsAnAlias() throws {
        let command = try XKCDPassCommand.parse(["-C", "capitalize"])
        #expect(try command.resolve(using: settings).options.caseStyle == .capitalise)
    }

    @Test func profileThenOverrides() throws {
        let command = try XKCDPassCommand.parse(["-p", "maximum", "-n", "5", "--no-symbol"])
        let (options, _) = try command.resolve(using: settings)
        let maximum = try #require(Profile.starters.first { $0.name == "Maximum" })
        #expect(options.caseStyle == maximum.options.caseStyle)
        #expect(options.separator == .randomSymbol)
        #expect(options.wordCount == 5)
        #expect(options.appendSymbol == false)
    }

    @Test func unknownProfileFails() throws {
        let command = try XKCDPassCommand.parse(["-p", "nope"])
        #expect(throws: (any Error).self) { try command.resolve(using: settings) }
    }

    @Test func invalidCombinationsAreRejected() {
        #expect(throws: (any Error).self) { try XKCDPassCommand.parse(["-C", "sideways"]) }
        #expect(throws: (any Error).self) { try XKCDPassCommand.parse(["-d", "-", "--random-delimiter", "digit"]) }
        #expect(throws: (any Error).self) { try XKCDPassCommand.parse(["--copy", "-c", "3"]) }
        #expect(throws: (any Error).self) { try XKCDPassCommand.parse(["--account", "me"]) }
        #expect(throws: (any Error).self) { try XKCDPassCommand.parse(["-n", "0"]) }
    }

    @Test func jsonOutput() throws {
        let phrase = Passphrase(parts: [.init(kind: .word, text: "Alpha"), .init(kind: .digits, text: "12")], entropy: Entropy(bits: 58.33))
        let json = try XKCDPassCommand.json(for: [phrase])
        #expect(json.contains(#""passphrase" : "Alpha12""#))
        #expect(json.contains(#""bits" : 58.3"#))
        #expect(json.contains(#""strength" : "good""#))
    }

    @Test func streamerDetection() {
        let watched = CaptureApp.defaultWatched
        #expect(StreamerDetection.detect(watched: watched, runningIDs: ["com.apple.Safari"], processNames: []).isEmpty)
        #expect(StreamerDetection.detect(watched: watched, runningIDs: ["com.obsproject.obs-studio"], processNames: []).map(\.name) == ["OBS Studio"])
        // Versioned bundle IDs match by prefix.
        #expect(StreamerDetection.detect(watched: watched, runningIDs: ["com.techsmith.camtasia2024"], processNames: []).map(\.name) == ["Camtasia"])
        // Services that aren't apps match by process name.
        #expect(StreamerDetection.detect(watched: watched, runningIDs: [], processNames: ["screensharingd"]).map(\.name) == ["macOS Screen Sharing"])
        // Always-running apps are off by default: their sessions show up as capture.
        #expect(StreamerDetection.detect(watched: watched, runningIDs: ["com.teamviewer.TeamViewer", "us.zoom.xos"], processNames: []).isEmpty)
        #expect(StreamerDetection.detect(watched: watched.union(["us.zoom.xos"]), runningIDs: ["us.zoom.xos"], processNames: []).count == 1)
    }

    @Test func streamerStatusRules() {
        let obs = CaptureApp.known.filter { $0.name == "OBS Studio" }
        // Automatic: capture alone, an app alone, or neither.
        let shared = StreamerStatus.evaluate(setting: .automatic, detectsCapture: true, captured: true, apps: [])
        #expect(shared.active && shared.reason == "the screen is being shared or recorded")
        #expect(StreamerStatus.evaluate(setting: .automatic, detectsCapture: true, captured: false, apps: obs).reason == "OBS Studio is running")
        #expect(!StreamerStatus.evaluate(setting: .automatic, detectsCapture: true, captured: false, apps: []).active)
        // Capture detection can be turned off, and nil (unsupported macOS) never counts.
        #expect(!StreamerStatus.evaluate(setting: .automatic, detectsCapture: false, captured: true, apps: []).active)
        #expect(!StreamerStatus.evaluate(setting: .automatic, detectsCapture: true, captured: nil, apps: []).active)
        // Always and Never ignore everything else.
        #expect(StreamerStatus.evaluate(setting: .always, detectsCapture: false, captured: false, apps: []).active)
        #expect(!StreamerStatus.evaluate(setting: .never, detectsCapture: true, captured: true, apps: obs).active)
    }

    @Test func streamerModeSettings() {
        let domain = "app.xkcdpass.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let settings = SavedSettings(domain: domain)
        #expect(settings.streamerMode == .automatic)
        #expect(settings.streamerModeStatus(runningIDs: ["com.obsproject.obs-studio"], captured: false).active)
        #expect(!settings.streamerModeStatus(runningIDs: [], captured: false).active
            || !StreamerDetection.runningProcessNames.isDisjoint(with: ["screensharingd"]))
        #expect(settings.streamerModeStatus(runningIDs: [], captured: true).active)
        defaults.set(false, forKey: SettingsKeys.streamerDetectCapture)
        #expect(!settings.streamerModeStatus(runningIDs: [], captured: true).active
            || !StreamerDetection.runningProcessNames.isDisjoint(with: ["screensharingd"]))
        defaults.set("never", forKey: SettingsKeys.streamerMode)
        #expect(!settings.streamerModeStatus(runningIDs: ["com.obsproject.obs-studio"], captured: true).active)
        defaults.set("always", forKey: SettingsKeys.streamerMode)
        #expect(settings.streamerModeStatus(runningIDs: [], captured: false).active)
    }

    @Test func captureDetectionIsAvailable() {
        // Present on the macOS versions CI and releases build on.
        #expect(StreamerDetection.isScreenBeingCaptured != nil)
    }
}
