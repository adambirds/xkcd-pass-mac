import Foundation

/// How hard a passphrase is to guess, assuming the attacker knows exactly
/// how it was made (word list and every setting) and only the random choices
/// are secret. That's the honest measure for generated passphrases.
public struct Entropy: Sendable, Hashable {
    public let bits: Double
    public let wordListSize: Int

    /// Guesses per second for an offline attack on a fast, unsalted hash
    /// with a rig of GPUs: a deliberately pessimistic attacker.
    public static let offlineGuessesPerSecond = 1e10

    public init(bits: Double, wordListSize: Int = 0) {
        self.bits = bits
        self.wordListSize = wordListSize
    }

    public init(wordListSize: Int, options: PassphraseOptions) {
        let words = Double(options.wordCount)
        var bits = words * log2(Double(max(1, wordListSize)))
        if options.caseStyle == .random { bits += words }
        let gaps = Double(max(0, options.wordCount - 1))
        switch options.separator {
        case .randomSymbol: bits += gaps * log2(Double(passphraseSymbols.count))
        case .randomDigit: bits += gaps * log2(10)
        case .none, .text: break
        }
        bits += Double(options.digitCount) * log2(10)
        if options.appendSymbol { bits += log2(Double(passphraseSymbols.count)) }
        self.init(bits: bits, wordListSize: wordListSize)
    }

    public enum Strength: Int, CaseIterable, Sendable, Comparable {
        case weak, fair, good, strong, excellent

        public var title: String {
            switch self {
            case .weak: "Weak"
            case .fair: "Fair"
            case .good: "Good"
            case .strong: "Strong"
            case .excellent: "Excellent"
            }
        }

        public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    }

    public var strength: Strength {
        switch bits {
        case ..<40: .weak
        case ..<56: .fair
        case ..<72: .good
        case ..<90: .strong
        default: .excellent
        }
    }

    /// 0–1 for a meter; full at 100 bits.
    public var meterFraction: Double { min(1, max(0, bits / 100)) }

    /// Average seconds to find it at `offlineGuessesPerSecond` (half the space).
    public var averageCrackSeconds: Double {
        pow(2, bits - 1) / Self.offlineGuessesPerSecond
    }

    /// "3 days", "40 thousand years", "longer than the universe has existed".
    public var crackTimeDescription: String {
        Self.describe(seconds: averageCrackSeconds)
    }

    static func describe(seconds: Double) -> String {
        if seconds < 1 { return "less than a second" }
        let units: [(Double, String)] = [
            (60, "second"), (60, "minute"), (24, "hour"), (365.25, "day"),
        ]
        var value = seconds
        for (size, name) in units {
            if value < size { return plural(value, name) }
            value /= size
        }
        // value is now in years.
        if value >= 1.38e10 { return "longer than the universe has existed" }
        let scales: [(Double, String)] = [(1e9, "billion"), (1e6, "million"), (1e3, "thousand")]
        for (scale, word) in scales where value >= scale {
            return "\(Int(value / scale)) \(word) years"
        }
        if value >= 100 { return "\(Int(value / 100)) centur\(Int(value / 100) == 1 ? "y" : "ies")" }
        return plural(value, "year")
    }

    private static func plural(_ value: Double, _ unit: String) -> String {
        let n = Int(value)
        return "\(n) \(unit)\(n == 1 ? "" : "s")"
    }
}
