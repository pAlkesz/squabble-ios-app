import Foundation

/// Replying "Don't think so" to a bill challenges it (docs/specs/games.md, "Starting one"): the
/// whole reply, tidied up, within two edits of one of the phrases, in any app language.
nonisolated enum ChallengePhrase {
    static let phrases = ["don't think so", "i don't think so", "nem hinnem"]
    static let maxDistance = 2
    private static let longest = phrases.map(\.count).max() ?? 0

    static func matches(_ text: String) -> Bool {
        let tidy = normalized(text)
        guard !tidy.isEmpty, tidy.count <= longest + maxDistance else { return false }
        return phrases.contains { distance(tidy, $0, limit: maxDistance) <= maxDistance }
    }

    /// Lower case, straight apostrophes, no accents, single spaces, and no punctuation or emoji
    /// at either end.
    static func normalized(_ text: String) -> String {
        var tidy = text
            .replacingOccurrences(of: "\u{2019}", with: "'")
            .replacingOccurrences(of: "\u{2018}", with: "'")
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "en"))
            .lowercased()
        tidy = tidy.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let isWordy = { (character: Character) in character.isLetter || character.isNumber }
        while let first = tidy.first, !isWordy(first) { tidy.removeFirst() }
        while let last = tidy.last, !isWordy(last) { tidy.removeLast() }
        return tidy
    }

    /// Levenshtein distance, giving up past `limit`.
    static func distance(_ a: String, _ b: String, limit: Int) -> Int {
        let a = Array(a), b = Array(b)
        guard abs(a.count - b.count) <= limit else { return limit + 1 }
        var previous = Array(0...b.count)
        for (i, ca) in a.enumerated() {
            var current = [i + 1] + Array(repeating: 0, count: b.count)
            for (j, cb) in b.enumerated() {
                current[j + 1] = min(previous[j + 1] + 1, current[j] + 1, previous[j] + (ca == cb ? 0 : 1))
            }
            if (current.min() ?? 0) > limit { return limit + 1 }
            previous = current
        }
        return previous[b.count]
    }
}
