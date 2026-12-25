import Foundation
import os

/// Index terms with the number of verses holding each.
struct QuranVocabulary: Sendable {
    private let docs: [String: Int]
    private let sorted: [String]

    init(_ terms: [(term: String, docs: Int)]) {
        docs = Dictionary(terms.map { ($0.term, $0.docs) }, uniquingKeysWith: { first, _ in first })
        sorted = docs.keys.sorted()
    }

    /// Verses holding the term, or any term starting with it when `prefix`.
    func weight(_ spelling: String, prefix: Bool) -> Int {
        guard prefix else { return docs[spelling] ?? 0 }
        var low = 0, high = sorted.count
        while low < high {
            let middle = (low + high) / 2
            if sorted[middle] < spelling {
                low = middle + 1
            } else {
                high = middle
            }
        }
        var total = 0
        while low < sorted.count, sorted[low].hasPrefix(spelling) {
            total += docs[sorted[low]] ?? 0
            low += 1
        }
        return total
    }
}

/// Typed Arabic to the spelling the Quran word index holds.
///
/// The index folds the Uthmani text (`QuranSearchText.normalize`): the superscript alef, small ya and
/// other marks are deleted, so words that standard spelling writes with a long vowel lose it:
/// الصلاة is indexed as الصلوه, الكتاب as الكتب, النبيين as النبين, آمنوا as ءامنوا. Typing the standard
/// spelling finds nothing. `resolve` rewrites a typed key to a spelling the index really contains, so it
/// never invents a match. Port of shared/search/quran_spelling.py; shared/fixtures/quran-spelling.json
/// holds the cases both must agree on.
enum QuranSpelling {
    static func candidates(_ key: String) -> [String: Int] {
        quranCandidates(key: key).mapValues { Int($0) }
    }

    /// The key if the index holds it, else the spelling it holds with the fewest edits, then the most
    /// typed letters kept (replacing an alef beats deleting it), then the most verses.
    static func resolve(_ key: String, in vocabulary: QuranVocabulary, prefix: Bool) -> String {
        if vocabulary.weight(key, prefix: prefix) > 0 {
            return key
        }
        var best: (Int, Int, Int, String)?
        for (spelling, edits) in candidates(key) {
            let weight = vocabulary.weight(spelling, prefix: prefix)
            guard weight > 0 else { continue }
            let candidate = (edits, -spelling.count, -weight, spelling)
            if best == nil || candidate < best! {
                best = candidate
            }
        }
        return best?.3 ?? key
    }

    /// Query terms in the spelling the Arabic index holds. The last term also matches as a prefix
    /// once it has three letters (`QuranSearchText.ftsQuery`), so it resolves as one.
    static func resolve(_ terms: [String], in vocabulary: QuranVocabulary) -> [String] {
        terms.enumerated().map { offset, term in
            resolve(term, in: vocabulary, prefix: offset == terms.count - 1 && term.count >= 3)
        }
    }

    private static let alternativeCache = OSAllocatedUnfairLock(initialState: [String: [String]]())
    private static let alternativeLimit = 40

    /// Other spellings of a typed term to look for in text, likeliest first, in the folded form
    /// `SearchMatch` compares: the same candidates `resolve` weighs, judged by the text being highlighted
    /// instead of the index. Only used when the typed term itself does not occur.
    static func alternatives(for term: String) -> [String] {
        let key = QuranSearchText.normalize(term)
        if let known = alternativeCache.withLock({ $0[key] }) {
            return known
        }
        let own = QuranSearchText.fold(key)
        var seen: Set<String> = [own]
        let ordered = candidates(key).filter { $0.value <= 2 }
            .sorted { ($0.value, -$0.key.count, $0.key) < ($1.value, -$1.key.count, $1.key) }
            .map { QuranSearchText.fold(QuranSearchText.normalize($0.key)) }
            .filter { seen.insert($0).inserted }
        let result = Array(ordered.prefix(alternativeLimit))
        alternativeCache.withLock { cache in
            if cache.count > 256 {
                cache.removeAll()
            }
            cache[key] = result
        }
        return result
    }
}
