import Foundation

/// A generated passphrase, kept in parts so the UI can colour each one.
public struct Passphrase: Sendable, Hashable, Identifiable {
    public enum Kind: String, Codable, Sendable, Hashable {
        case word, separator, digits, symbol
    }

    public struct Part: Codable, Sendable, Hashable {
        public let kind: Kind
        public let text: String

        public init(kind: Kind, text: String) {
            self.kind = kind
            self.text = text
        }
    }

    public let id: UUID
    public let parts: [Part]
    public let entropy: Entropy

    public init(id: UUID = UUID(), parts: [Part], entropy: Entropy) {
        self.id = id
        self.parts = parts
        self.entropy = entropy
    }

    public var text: String { parts.map(\.text).joined() }
}

public enum GeneratorError: LocalizedError, Equatable {
    case noWords

    public var errorDescription: String? {
        switch self {
        case .noWords: "No words match these settings. Widen the word length range or relax the allowed characters."
        }
    }
}

/// Builds passphrases from a filtered word list. Every random choice comes
/// from `SystemRandomNumberGenerator` (the kernel's CSPRNG) unless a test
/// passes its own generator.
public struct PassphraseGenerator: Sendable {
    public let words: [String]
    public let options: PassphraseOptions

    public init(words: [String], options: PassphraseOptions) throws {
        var options = options
        options.clamp()
        let filtered = try WordList.filter(
            words, minLength: options.minLength, maxLength: options.maxLength,
            validCharacters: options.validCharacters)
        guard !filtered.isEmpty else { throw GeneratorError.noWords }
        self.words = filtered
        self.options = options
    }

    public var entropy: Entropy { Entropy(wordListSize: words.count, options: options) }

    public func generate() -> Passphrase {
        var rng = SystemRandomNumberGenerator()
        return generate(using: &rng)
    }

    public func generate(count: Int) -> [Passphrase] {
        (0..<max(1, count)).map { _ in generate() }
    }

    public func generate(using rng: inout some RandomNumberGenerator) -> Passphrase {
        // randomElement(using:) draws without modulo bias.
        let chosen = (0..<options.wordCount).map { _ in words.randomElement(using: &rng)! }
        let cased = options.caseStyle.apply(to: chosen, using: &rng)

        var parts: [Passphrase.Part] = []
        for (index, word) in cased.enumerated() {
            if index > 0, let separator = separator(using: &rng) {
                parts.append(.init(kind: .separator, text: separator))
            }
            parts.append(.init(kind: .word, text: word))
        }
        if options.digitCount > 0 {
            // Each digit 0–9, so leading zeros count too: full log2(10) bits each.
            let digits = (0..<options.digitCount).map { _ in String(Int.random(in: 0...9, using: &rng)) }.joined()
            parts.append(.init(kind: .digits, text: digits))
        }
        if options.appendSymbol {
            parts.append(.init(kind: .symbol, text: String(passphraseSymbols.randomElement(using: &rng)!)))
        }
        return Passphrase(parts: parts, entropy: entropy)
    }

    private func separator(using rng: inout some RandomNumberGenerator) -> String? {
        switch options.separator {
        case .none: nil
        case .text(let text): text.isEmpty ? nil : text
        case .randomSymbol: String(passphraseSymbols.randomElement(using: &rng)!)
        case .randomDigit: String(Int.random(in: 0...9, using: &rng))
        }
    }
}
