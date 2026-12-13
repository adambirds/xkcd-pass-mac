import ArgumentParser
import Foundation
import PassphraseKit
import XKCDPassCore

/// `xkcdpass`: the command-line generator. Flags match the Python xkcd-pass
/// CLI, plus profiles, clipboard, JSON and Keychain options from the app.
@main
struct XKCDPassCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "xkcdpass",
        abstract: "Generate strong, memorable passphrases, inspired by XKCD 936.",
        discussion: """
            With no options: four capitalised EFF long words of 5–9 letters and two digits.
            Options given on the command line override the chosen profile.
            """,
        version: CLIVersion.text)

    // MARK: Words

    @Option(name: [.short, .customLong("wordfile")], help: ArgumentHelp(
        "Word list: eff-long (default), eff-short, eff-special, or a file with one word per line.",
        valueName: "WORDFILE"))
    var wordfile: String?

    @Option(name: .customLong("min"), help: ArgumentHelp("Shortest word length.", valueName: "MIN_LENGTH"))
    var minLength: Int?

    @Option(name: .customLong("max"), help: ArgumentHelp("Longest word length.", valueName: "MAX_LENGTH"))
    var maxLength: Int?

    @Option(name: [.short, .customLong("numwords")], help: ArgumentHelp("Number of words.", valueName: "NUM_WORDS"))
    var numwords: Int?

    @Option(name: [.short, .customLong("valid-chars")], help: ArgumentHelp(
        "Only use words made of characters matching this regex, e.g. '[a-z]'.", valueName: "VALID_CHARS"))
    var validChars: String?

    // MARK: Style

    @Option(name: [.customShort("C"), .customLong("case")], help: ArgumentHelp(
        "Case: first (default), capitalize, lower, upper, alternating or random.", valueName: "CASE"))
    var caseName: String?

    @Option(name: [.short, .customLong("delimiter")], help: ArgumentHelp(
        "Put DELIM between words.", valueName: "DELIM"))
    var delimiter: String?

    @Option(name: .customLong("random-delimiter"), help: ArgumentHelp(
        "Put a random symbol or digit between words.", valueName: "symbol|digit"))
    var randomDelimiter: RandomDelimiter?

    @Flag(name: .customLong("no-padding-digits"), help: "Don't add digits at the end.")
    var noPaddingDigits = false

    @Option(name: .customLong("padding-digits-num"), help: ArgumentHelp(
        "Number of digits at the end.", valueName: "PADDING_DIGITS_NUM"))
    var paddingDigitsNum: Int?

    @Flag(name: .customLong("symbol"), inversion: .prefixedNo, help: "Add a random symbol at the end.")
    var symbol: Bool?

    // MARK: Profiles

    @Option(name: [.short, .customLong("profile")], help: ArgumentHelp(
        "Start from an XKCDPass app profile; 'current' uses the app's current settings.", valueName: "NAME"))
    var profile: String?

    @Flag(name: .customLong("list-profiles"), help: "List the app's profiles and exit.")
    var listProfiles = false

    @Flag(name: .customLong("dev"), help: ArgumentHelp("Read profiles from XKCDPass Dev.", visibility: .hidden))
    var dev = false

    // MARK: Output

    @Option(name: [.short, .customLong("count")], help: ArgumentHelp("Generate COUNT passphrases.", valueName: "COUNT"))
    var count = 1

    @Option(name: [.short, .customLong("separator")], help: ArgumentHelp(
        "Separate passphrases with SEP (default: newline).", valueName: "SEP"))
    var separator = "\n"

    @Flag(name: [.short, .customLong("interactive")], help: "Ask for the number of words, then offer passphrases until you accept one.")
    var interactive = false

    @Flag(name: [.customShort("V"), .customLong("verbose")], help: "Report the word list size, entropy and crack time (on stderr).")
    var verbose = false

    @Flag(name: .customLong("json"), help: "Print JSON: each passphrase with its entropy.")
    var json = false

    @Flag(name: .customLong("copy"), help: "Copy the passphrase to the clipboard, hidden from clipboard managers.")
    var copy = false

    @Flag(name: .customLong("show"), help: "Print passphrases even while the app's streamer mode is on.")
    var show = false

    // MARK: Keychain

    @Option(name: .customLong("save"), help: ArgumentHelp(
        "Save the passphrase in the login keychain under NAME.", valueName: "NAME"))
    var saveName: String?

    @Option(name: .customLong("save-website"), help: ArgumentHelp(
        "Save the passphrase in the login keychain as a login for URL.", valueName: "URL"))
    var saveWebsite: String?

    @Option(name: .customLong("account"), help: ArgumentHelp(
        "Username or account to save with --save or --save-website.", valueName: "ACCOUNT"))
    var account: String?

    @Flag(name: .customLong("replace"), help: "Replace an existing keychain item instead of failing.")
    var replace = false

    enum RandomDelimiter: String, ExpressibleByArgument, CaseIterable {
        case symbol, digit
    }

    // MARK: Validation

    mutating func validate() throws {
        if count < 1 { throw ValidationError("--count must be at least 1.") }
        if let n = numwords, !PassphraseOptions.wordCountRange.contains(n) {
            throw ValidationError("--numwords must be between 1 and \(PassphraseOptions.wordCountRange.upperBound).")
        }
        if let n = paddingDigitsNum, !PassphraseOptions.digitCountRange.contains(n) {
            throw ValidationError("--padding-digits-num must be between 0 and \(PassphraseOptions.digitCountRange.upperBound).")
        }
        if delimiter != nil, randomDelimiter != nil {
            throw ValidationError("Use either --delimiter or --random-delimiter, not both.")
        }
        if let caseName, Self.caseStyle(named: caseName) == nil {
            throw ValidationError("Unknown case '\(caseName)'. Use first, capitalize, lower, upper, alternating or random.")
        }
        if saveName != nil, saveWebsite != nil {
            throw ValidationError("Use either --save or --save-website, not both.")
        }
        if (saveName != nil || saveWebsite != nil || copy), count > 1 {
            throw ValidationError("--save, --save-website and --copy work with one passphrase: drop --count.")
        }
        if account != nil, saveName == nil, saveWebsite == nil {
            throw ValidationError("--account goes with --save or --save-website.")
        }
    }

    static func caseStyle(named name: String) -> CaseStyle? {
        switch name.lowercased() {
        case "first", "capitalize", "capitalise": .capitalise
        default: CaseStyle(rawValue: name.lowercased())
        }
    }

    // MARK: Resolving settings

    /// The profile's settings (or the CLI defaults) with every flag given on
    /// the command line applied on top.
    func resolve(using settings: SavedSettings) throws -> (options: PassphraseOptions, source: WordSource) {
        var options = PassphraseOptions()
        var source = WordSource.builtIn(.effLong)
        if let profile {
            guard let found = settings.profile(named: profile) else {
                let names = settings.profiles.map(\.name).joined(separator: ", ")
                throw ValidationError("No profile named '\(profile)'. Profiles: \(names), current.")
            }
            options = found.options
            source = found.wordSource
        }
        if let wordfile {
            if let list = BuiltInWordList(rawValue: wordfile) {
                source = .builtIn(list)
            } else {
                let path = (wordfile as NSString).expandingTildeInPath
                guard FileManager.default.fileExists(atPath: path) else {
                    throw ValidationError("Could not find a word file, or word file does not exist: \(wordfile)")
                }
                source = .custom(path: path)
            }
        }
        if let numwords { options.wordCount = numwords }
        if let minLength { options.minLength = minLength }
        if let maxLength {
            if maxLength < options.minLength {
                FileHandle.standardError.write(Data(
                    "Warning: maximum word length less than minimum. Setting maximum equal to minimum.\n".utf8))
            }
            options.maxLength = maxLength
        }
        if let validChars { options.validCharacters = validChars }
        if let caseName, let style = Self.caseStyle(named: caseName) { options.caseStyle = style }
        if let delimiter { options.separator = delimiter.isEmpty ? .none : .text(delimiter) }
        switch randomDelimiter {
        case .symbol: options.separator = .randomSymbol
        case .digit: options.separator = .randomDigit
        case nil: break
        }
        if let paddingDigitsNum { options.digitCount = paddingDigitsNum }
        if noPaddingDigits { options.digitCount = 0 }
        if let symbol { options.appendSymbol = symbol }
        options.clamp()
        return (options, source)
    }

    // MARK: Running

    func run() throws {
        let settings = SavedSettings(domain: dev ? SavedSettings.devDomain : SavedSettings.releaseDomain)
        if listProfiles {
            for profile in settings.profiles { print(profile.name) }
            return
        }

        var (options, source) = try resolve(using: settings)

        // Streamer mode: don't put secrets on a terminal that may be on screen.
        // Pipes and files are fine; so is --show.
        let streamer = settings.streamerModeStatus()
        let hideOutput = streamer.active && !show && isatty(STDOUT_FILENO) == 1
        if hideOutput {
            if interactive || count > 1 {
                throw ValidationError(
                    "Streamer mode is on\(Self.because(streamer)), so passphrases aren't printed. "
                        + "Use --show, or pipe the output somewhere.")
            }
        }

        if interactive { options.wordCount = try askWordCount(default: options.wordCount) }

        guard let words = source.loadWords() else {
            throw ValidationError("Could not read the word file.")
        }
        let generator: PassphraseGenerator
        do {
            generator = try PassphraseGenerator(words: words, options: options)
        } catch {
            throw ValidationError(error.localizedDescription)
        }

        if verbose { report(generator) }

        let phrases: [Passphrase] = interactive
            ? [try acceptLoop(generator)]
            : generator.generate(count: count)

        if hideOutput {
            let note = "Streamer mode is on\(Self.because(streamer)): passphrase hidden and copied to the clipboard. Use --show to print it."
            FileHandle.standardError.write(Data((note + "\n").utf8))
        } else if json {
            print(try Self.json(for: phrases))
        } else if !interactive {
            print(phrases.map(\.text).joined(separator: separator), terminator: separator == "\n" ? "\n" : "")
        }

        guard let first = phrases.first else { return }
        if hideOutput {
            ConcealedPasteboard.copy(first.text)
        } else if copy {
            ConcealedPasteboard.copy(first.text)
            FileHandle.standardError.write(Data("Copied to the clipboard.\n".utf8))
        }
        try saveIfAsked(first)
    }

    static func because(_ status: StreamerStatus) -> String {
        status.reason.isEmpty ? "" : " (\(status.reason))"
    }

    private func report(_ generator: PassphraseGenerator) {
        let entropy = generator.entropy
        let bits = String(format: "%.1f", entropy.bits)
        let lines = [
            "With the current options, your word list contains \(generator.words.count) words.",
            "Each passphrase has about \(bits) bits of entropy (\(entropy.strength.title.lowercased())), "
                + "assuming the attacker knows these settings.",
            "Average time to crack at 10 billion guesses a second: \(entropy.crackTimeDescription).",
            "",
        ]
        FileHandle.standardError.write(Data(lines.joined(separator: "\n").utf8))
    }

    private func askWordCount(default value: Int) throws -> Int {
        print("Enter number of words (default \(value)):")
        guard let answer = readLine()?.trimmingCharacters(in: .whitespaces) else { throw ExitCode.success }
        if answer.isEmpty { return value }
        guard let number = Int(answer), PassphraseOptions.wordCountRange.contains(number) else {
            throw ValidationError("Please enter a whole number from 1 to \(PassphraseOptions.wordCountRange.upperBound).")
        }
        return number
    }

    private func acceptLoop(_ generator: PassphraseGenerator) throws -> Passphrase {
        while true {
            let phrase = generator.generate()
            print("Generated: \(phrase.text)")
            print("Accept? [yN] ", terminator: "")
            guard let answer = readLine() else {
                print("")
                throw ExitCode.success
            }
            if ["y", "yes"].contains(answer.lowercased().trimmingCharacters(in: .whitespaces)) {
                return phrase
            }
        }
    }

    private func saveIfAsked(_ phrase: Passphrase) throws {
        var request = KeychainSaveRequest()
        if let saveName {
            request.kind = .named
            request.name = saveName
        } else if let saveWebsite {
            request.kind = .website
            request.website = saveWebsite
            guard request.websiteURL != nil else { throw ValidationError("'\(saveWebsite)' isn't a website address.") }
        } else {
            return
        }
        request.account = account ?? ""
        do {
            try Keychain.save(request, password: phrase.text, replacing: replace)
        } catch KeychainError.duplicate {
            throw ValidationError("That keychain item already exists. Add --replace to overwrite it.")
        }
        FileHandle.standardError.write(Data("Saved to the login keychain.\n".utf8))
    }

    struct JSONEntry: Encodable {
        let passphrase: String
        let bits: Double
        let strength: String
    }

    static func json(for phrases: [Passphrase]) throws -> String {
        let entries = phrases.map {
            JSONEntry(
                passphrase: $0.text, bits: ($0.entropy.bits * 10).rounded() / 10,
                strength: $0.entropy.strength.title.lowercased())
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return String(decoding: try encoder.encode(entries), as: UTF8.self)
    }
}

enum CLIVersion {
    /// The app's version when run from inside XKCDPass.app; "dev" otherwise.
    static var text: String {
        let exe = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
        // …/XKCDPass.app/Contents/Helpers/xkcdpass → …/XKCDPass.app/Contents/Info.plist
        let plist = exe.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Info.plist")
        guard let info = NSDictionary(contentsOf: plist),
            let version = info["CFBundleShortVersionString"] as? String
        else { return "dev" }
        return version
    }
}
