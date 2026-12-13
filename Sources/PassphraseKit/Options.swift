import Foundation

/// How each word's letters are cased.
public enum CaseStyle: String, CaseIterable, Codable, Sendable, Identifiable {
    /// First letter of each word upper case: `CorrectHorse`.
    case capitalise = "first"
    case lower
    case upper
    /// Every other word upper case, starting with the first: `CORRECThorse`.
    case alternating
    /// Each word upper case or not at random: adds one bit per word.
    case random

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .capitalise: "Capitalise"
        case .lower: "lower case"
        case .upper: "UPPER CASE"
        case .alternating: "ALTERNATING case"
        case .random: "RaNdOm words"
        }
    }

    func apply(to words: [String], using rng: inout some RandomNumberGenerator) -> [String] {
        switch self {
        case .capitalise: return words.map(Self.capitalised)
        case .lower: return words.map { $0.lowercased() }
        case .upper: return words.map { $0.uppercased() }
        case .alternating:
            return words.enumerated().map { $0.offset.isMultiple(of: 2) ? $0.element.uppercased() : $0.element.lowercased() }
        case .random:
            return words.map { Bool.random(using: &rng) ? $0.uppercased() : $0.lowercased() }
        }
    }

    /// Like Python's `str.capitalize()`: first character upper, rest lower.
    static func capitalised(_ word: String) -> String {
        guard let first = word.first else { return word }
        return first.uppercased() + word.dropFirst().lowercased()
    }
}

/// What goes between the words.
public enum Separator: Codable, Sendable, Hashable {
    case none
    case text(String)
    /// A different random symbol between each pair of words.
    case randomSymbol
    /// A different random digit between each pair of words.
    case randomDigit

    public static let hyphen = Separator.text("-")
    public static let underscore = Separator.text("_")
    public static let period = Separator.text(".")
    public static let space = Separator.text(" ")
}

/// The symbols used for random separators and the trailing symbol: ones
/// that most sites accept and that are easy to type on any keyboard.
public let passphraseSymbols: [Character] = Array("!@#$%&*?-_=+")

/// Every setting that shapes a passphrase. Defaults match the xkcd-pass CLI:
/// four capitalised EFF long words of 5–9 letters, then two digits.
public struct PassphraseOptions: Codable, Sendable, Hashable {
    public var wordCount: Int = 4
    public var minLength: Int = 5
    public var maxLength: Int = 9
    public var caseStyle: CaseStyle = .capitalise
    public var separator: Separator = .none
    /// Digits added after the words (0 for none).
    public var digitCount: Int = 2
    /// Adds one random symbol at the very end.
    public var appendSymbol: Bool = false
    /// A regular expression for one character; words must be made only of
    /// matching characters. Empty allows anything.
    public var validCharacters: String = ""

    public static let wordCountRange = 1...12
    public static let lengthRange = 1...20
    public static let digitCountRange = 0...8

    public init() {}

    // Tolerates settings saved by older versions that lack newer keys.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = PassphraseOptions()
        wordCount = try c.decodeIfPresent(Int.self, forKey: .wordCount) ?? d.wordCount
        minLength = try c.decodeIfPresent(Int.self, forKey: .minLength) ?? d.minLength
        maxLength = try c.decodeIfPresent(Int.self, forKey: .maxLength) ?? d.maxLength
        caseStyle = (try? c.decodeIfPresent(CaseStyle.self, forKey: .caseStyle)) ?? d.caseStyle
        separator = (try? c.decodeIfPresent(Separator.self, forKey: .separator)) ?? d.separator
        digitCount = try c.decodeIfPresent(Int.self, forKey: .digitCount) ?? d.digitCount
        appendSymbol = try c.decodeIfPresent(Bool.self, forKey: .appendSymbol) ?? d.appendSymbol
        validCharacters = try c.decodeIfPresent(String.self, forKey: .validCharacters) ?? d.validCharacters
        clamp()
    }

    /// Pulls every number back into range; a maximum below the minimum
    /// is raised to it (erring towards security, like the CLI).
    public mutating func clamp() {
        wordCount = wordCount.clamped(to: Self.wordCountRange)
        minLength = minLength.clamped(to: Self.lengthRange)
        maxLength = max(minLength, maxLength.clamped(to: Self.lengthRange))
        digitCount = digitCount.clamped(to: Self.digitCountRange)
    }
}

extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
