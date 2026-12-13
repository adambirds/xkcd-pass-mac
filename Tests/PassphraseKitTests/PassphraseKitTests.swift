import Foundation
import Testing

@testable import PassphraseKit

/// Deterministic generator for tests (SplitMix64).
struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

@Suite struct WordListTests {
    @Test func builtInListsHaveTheirFullSize() {
        #expect(BuiltInWordList.effLong.words.count == 7776)
        #expect(BuiltInWordList.effShort.words.count == 1296)
        #expect(BuiltInWordList.effSpecial.words.count == 1296)
    }

    @Test func parseTrimsAndDeduplicates() {
        #expect(WordList.parse("  apple\n\nbanana\r\napple\n") == ["apple", "banana"])
    }

    @Test func filterByLength() throws {
        let words = ["a", "abcd", "abcde", "abcdefghij"]
        #expect(try WordList.filter(words, minLength: 4, maxLength: 5) == ["abcd", "abcde"])
        // Max below min is raised to min.
        #expect(try WordList.filter(words, minLength: 5, maxLength: 2) == ["abcde"])
    }

    @Test func filterByValidCharacters() throws {
        let words = ["apple", "yo-yo", "t-shirt"]
        #expect(try WordList.filter(words, minLength: 1, maxLength: 20, validCharacters: "[a-z]") == ["apple"])
        #expect(try WordList.filter(words, minLength: 1, maxLength: 20, validCharacters: ".").count == 3)
        #expect(throws: WordListError.invalidPattern("[a-")) {
            try WordList.filter(words, minLength: 1, maxLength: 20, validCharacters: "[a-")
        }
    }

    @Test func loadRejectsEmptyFile() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("empty-\(UUID()).txt")
        try "\n  \n".write(to: url, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(throws: WordListError.empty) { try WordList.load(contentsOf: url) }
    }
}

@Suite struct GeneratorTests {
    @Test func defaultsMatchTheCLI() throws {
        let generator = try PassphraseGenerator(words: BuiltInWordList.effLong.words, options: PassphraseOptions())
        var rng = SeededGenerator(state: 1)
        let phrase = generator.generate(using: &rng)
        let words = phrase.parts.filter { $0.kind == .word }.map(\.text)
        #expect(words.count == 4)
        for word in words {
            #expect((5...9).contains(word.count))
            #expect(word.first!.isUppercase)
            #expect(word.dropFirst() == word.dropFirst().lowercased())
        }
        #expect(phrase.text.range(of: #"^[A-Za-z-]+[0-9]{2}$"#, options: .regularExpression) != nil)
        #expect(!phrase.parts.contains { $0.kind == .separator })
    }

    @Test func sameSeedSamePassphrase() throws {
        let generator = try PassphraseGenerator(words: BuiltInWordList.effShort.words, options: PassphraseOptions())
        var a = SeededGenerator(state: 42), b = SeededGenerator(state: 42)
        #expect(generator.generate(using: &a).text == generator.generate(using: &b).text)
    }

    @Test func separatorsAndPadding() throws {
        var options = PassphraseOptions()
        options.separator = .hyphen
        options.digitCount = 4
        options.appendSymbol = true
        options.caseStyle = .lower
        let generator = try PassphraseGenerator(words: ["alpha", "bravo"], options: options)
        var rng = SeededGenerator(state: 7)
        let text = generator.generate(using: &rng).text
        #expect(text.range(of: #"^[a-z]+-[a-z]+-[a-z]+-[a-z]+[0-9]{4}[!@#$%&*?\-_=+]$"#, options: .regularExpression) != nil)
    }

    @Test func randomSeparatorsDifferBetweenWords() throws {
        var options = PassphraseOptions()
        options.separator = .randomDigit
        options.wordCount = 12
        options.digitCount = 0
        let generator = try PassphraseGenerator(words: ["alpha"], options: options)
        var rng = SeededGenerator(state: 3)
        let separators = generator.generate(using: &rng).parts.filter { $0.kind == .separator }.map(\.text)
        #expect(separators.count == 11)
        #expect(Set(separators).count > 1)
        #expect(separators.allSatisfy { $0.count == 1 && $0.first!.isNumber })
    }

    @Test(arguments: [
        (CaseStyle.capitalise, ["Alpha", "Bravo", "Charlie"]),
        (.lower, ["alpha", "bravo", "charlie"]),
        (.upper, ["ALPHA", "BRAVO", "CHARLIE"]),
        (.alternating, ["ALPHA", "bravo", "CHARLIE"]),
    ])
    func caseStyles(style: CaseStyle, expected: [String]) {
        var rng = SeededGenerator(state: 0)
        #expect(style.apply(to: ["aLpha", "BRAVO", "charlie"], using: &rng) == expected)
    }

    @Test func randomCaseUppersSomeWords() {
        var rng = SeededGenerator(state: 9)
        let words = Array(repeating: "word", count: 40)
        let result = CaseStyle.random.apply(to: words, using: &rng)
        #expect(result.contains("WORD"))
        #expect(result.contains("word"))
        #expect(Set(result).isSubset(of: ["WORD", "word"]))
    }

    @Test func noWordsThrows() {
        var options = PassphraseOptions()
        options.minLength = 15
        options.maxLength = 20
        #expect(throws: GeneratorError.noWords) {
            try PassphraseGenerator(words: BuiltInWordList.effShort.words, options: options)
        }
    }

    @Test func generatesManyDistinct() throws {
        let generator = try PassphraseGenerator(words: BuiltInWordList.effLong.words, options: PassphraseOptions())
        let phrases = generator.generate(count: 20).map(\.text)
        #expect(phrases.count == 20)
        #expect(Set(phrases).count == 20)
    }
}

@Suite struct OptionsTests {
    @Test func clampFixesOutOfRangeValues() {
        var options = PassphraseOptions()
        options.wordCount = 99
        options.minLength = 8
        options.maxLength = 3
        options.digitCount = -1
        options.clamp()
        #expect(options.wordCount == 12)
        #expect(options.maxLength == 8)
        #expect(options.digitCount == 0)
    }

    @Test func roundTripsAndToleratesMissingKeys() throws {
        var options = PassphraseOptions()
        options.separator = .text("~")
        options.caseStyle = .random
        let data = try JSONEncoder().encode(options)
        #expect(try JSONDecoder().decode(PassphraseOptions.self, from: data) == options)

        let partial = try JSONDecoder().decode(PassphraseOptions.self, from: Data(#"{"wordCount": 6}"#.utf8))
        var expected = PassphraseOptions()
        expected.wordCount = 6
        #expect(partial == expected)
    }
}

@Suite struct EntropyTests {
    @Test func defaultEntropy() {
        // 4 × log2(7776) + 2 × log2(10) ≈ 51.7 + 6.6
        let e = Entropy(wordListSize: 7776, options: PassphraseOptions())
        #expect(abs(e.bits - 58.336) < 0.01)
        #expect(e.strength == .good)
    }

    @Test func extrasAddBits() {
        var options = PassphraseOptions()
        let base = Entropy(wordListSize: 7776, options: options).bits
        options.caseStyle = .random
        #expect(abs(Entropy(wordListSize: 7776, options: options).bits - base - 4) < 0.001)
        options.separator = .randomDigit
        #expect(abs(Entropy(wordListSize: 7776, options: options).bits - base - 4 - 3 * log2(10)) < 0.001)
        options.separator = .hyphen
        #expect(abs(Entropy(wordListSize: 7776, options: options).bits - base - 4) < 0.001)
    }

    @Test func strengthBands() {
        #expect(Entropy(bits: 30).strength == .weak)
        #expect(Entropy(bits: 50).strength == .fair)
        #expect(Entropy(bits: 80).strength == .strong)
        #expect(Entropy(bits: 120).strength == .excellent)
    }

    @Test func crackTimeWording() {
        #expect(Entropy.describe(seconds: 0.2) == "less than a second")
        #expect(Entropy.describe(seconds: 1) == "1 second")
        #expect(Entropy.describe(seconds: 90) == "1 minute")
        #expect(Entropy.describe(seconds: 3 * 86_400) == "3 days")
        #expect(Entropy.describe(seconds: 250 * 31_557_600) == "2 centuries")
        #expect(Entropy.describe(seconds: 5e3 * 31_557_600) == "5 thousand years")
        #expect(Entropy.describe(seconds: 1e30) == "longer than the universe has existed")
    }
}
