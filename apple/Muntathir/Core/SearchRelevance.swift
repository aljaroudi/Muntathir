import Foundation

/// Comparable relevance within explicit match tiers. Source text stays untouched.
struct SearchRelevance: Comparable, Sendable {
    let tier: Int
    let missing: Int
    let fragments: Int
    let distance: Int
    let length: Int

    static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.tier, lhs.missing, lhs.fragments, lhs.distance, lhs.length)
            < (rhs.tier, rhs.missing, rhs.fragments, rhs.distance, rhs.length)
    }

    static func score(_ text: String, terms: [String]) -> Self? {
        guard !text.isEmpty, !terms.isEmpty else { return nil }
        let query = terms.map(fold)
        let asciiQuery = query.allSatisfy { $0.utf8.allSatisfy { $0 < 128 } }
        if asciiQuery, query.contains(where: { $0.contains(where: \.isLetter) }),
           !text.unicodeScalars.contains(where: { $0.value < 128 && CharacterSet.letters.contains($0) })
        {
            return nil
        }
        let normalized = fold(QuranSearchText.normalize(text))
        let absent = query.filter { !normalized.contains($0) }
        if absent.count > 1 {
            return nil
        }
        if !absent.isEmpty, query.contains(where: { $0.count < 3 }) {
            return nil
        }
        let words = QuranSearchText.terms(text).map(fold)
        guard !query.isEmpty, !words.isEmpty else { return nil }
        let tier = min(2, QuranSearchText.literalRank(text, terms: terms))
        guard let score = rankWords(words: words, query: query, tier: Int32(tier)) else { return nil }
        return Self(tier: tier, missing: Int(score.missing), fragments: Int(score.fragments),
                    distance: Int(score.distance), length: words.count)
    }

    private static func fold(_ text: String) -> String {
        QuranSearchText.fold(text)
    }
}
