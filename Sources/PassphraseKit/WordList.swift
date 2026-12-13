import Foundation

/// The word lists that ship with the app.
public enum BuiltInWordList: String, CaseIterable, Codable, Sendable, Identifiable {
    case effLong = "eff-long"
    case effShort = "eff-short"
    case effSpecial = "eff-special"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .effLong: "EFF long (7,776 words)"
        case .effShort: "EFF short (1,296 words)"
        case .effSpecial: "EFF special (1,296 words)"
        }
    }

    public var summary: String {
        switch self {
        case .effLong: "Longer, memorable words. The default."
        case .effShort: "Short words: quicker to type, fewer bits per word."
        case .effSpecial: "Distinct prefixes: each word is unique by its first three letters."
        }
    }

    public var words: [String] {
        switch self {
        case .effLong: Self.effLongWords
        case .effShort: Self.effShortWords
        case .effSpecial: Self.effSpecialWords
        }
    }

    private static let effLongWords = WordList.parse(WordListData.effLong)
    private static let effShortWords = WordList.parse(WordListData.effShort)
    private static let effSpecialWords = WordList.parse(WordListData.effSpecial)
}

public enum WordList {
    /// One word per line. Blank lines and surrounding whitespace are ignored,
    /// and duplicates are dropped (keeping the first), so a repeated word
    /// can't be picked more often than the others.
    public static func parse(_ text: String) -> [String] {
        var seen = Set<String>()
        var words: [String] = []
        for line in text.split(whereSeparator: \.isNewline) {
            let word = line.trimmingCharacters(in: .whitespaces)
            guard !word.isEmpty, seen.insert(word).inserted else { continue }
            words.append(word)
        }
        return words
    }

    /// Loads a word file the user picked (UTF-8, one word per line).
    public static func load(contentsOf url: URL) throws -> [String] {
        let text = try String(contentsOf: url, encoding: .utf8)
        let words = parse(text)
        guard !words.isEmpty else { throw WordListError.empty }
        return words
    }

    /// The words between `minLength` and `maxLength` characters long whose
    /// every character matches `validCharacters` (a regular expression for one
    /// character, like the CLI's `--valid-chars`). An empty pattern allows
    /// any character.
    public static func filter(
        _ words: [String], minLength: Int, maxLength: Int, validCharacters: String = ""
    ) throws -> [String] {
        let lower = max(1, minLength)
        let upper = max(lower, maxLength)
        let byLength = words.filter { (lower...upper).contains($0.count) }
        let pattern = validCharacters.trimmingCharacters(in: .whitespaces)
        guard !pattern.isEmpty, pattern != "." else { return byLength }
        let regex: NSRegularExpression
        do {
            regex = try NSRegularExpression(pattern: "^(?:\(pattern))+$")
        } catch {
            throw WordListError.invalidPattern(pattern)
        }
        return byLength.filter { word in
            let range = NSRange(word.startIndex..., in: word)
            return regex.firstMatch(in: word, range: range) != nil
        }
    }
}

public enum WordListError: LocalizedError, Equatable {
    case empty
    case invalidPattern(String)

    public var errorDescription: String? {
        switch self {
        case .empty: "The file has no words in it. Use a plain text file with one word per line."
        case .invalidPattern(let pattern): "“\(pattern)” isn't a valid regular expression."
        }
    }
}
