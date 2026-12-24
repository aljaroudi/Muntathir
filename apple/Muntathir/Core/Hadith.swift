import Foundation

struct HadithCollection: Identifiable, Hashable, Sendable {
    let id: String
    let arabic: String
    let english: String
    let count: Int

    var group: HadithBookGroup {
        .init(collectionID: id)
    }

    func title(locale: Locale) -> String {
        locale.language.languageCode?.identifier == "ar" || english.isEmpty ? arabic : english
    }

    /// Folded once by the reader so live filtering never renormalizes every title.
    var searchKey = ""

    func matches(_ query: String) -> Bool {
        matches(terms: QuranSearchText.queryTerms(query))
    }

    func matches(terms: [String]) -> Bool {
        let text = QuranSearchText.normalize(arabic + " " + english).lowercased()
        return TitleSearchKey.plausible(searchKey, terms: terms) && SearchRelevance.score(text, terms: terms) != nil
    }
}

/// Cheap rejection before full relevance scoring: scoring discards text missing more than one folded term.
enum TitleSearchKey {
    static func make(_ parts: String...) -> String {
        QuranSearchText.fold(QuranSearchText.normalize(parts.joined(separator: " ")))
    }

    static func plausible(_ key: String, terms: [String]) -> Bool {
        guard !key.isEmpty else { return true }
        var absent = 0
        for term in terms where !key.contains(QuranSearchText.fold(term)) {
            absent += 1
            if absent > 1 {
                return false
            }
        }
        return true
    }
}

struct HadithChapter: Identifiable, Hashable, Sendable {
    let id: Int
    let arabic: String
    let english: String
    let bookArabic: String
    let bookEnglish: String

    var collectionID = ""
    var index = 0
    var bookID = ""
    var count = 0
    var readingWords = 0

    /// Folded once by the reader so live filtering never renormalizes every title.
    var searchKey = ""

    func matches(_ query: String) -> Bool {
        query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || matches(terms: QuranSearchText.queryTerms(query))
    }

    func matches(terms: [String]) -> Bool {
        guard TitleSearchKey.plausible(searchKey, terms: terms) else { return false }
        let text = QuranSearchText.normalize(arabic + " " + english + " " + bookArabic + " " + bookEnglish).lowercased()
        return SearchRelevance.score(text, terms: terms) != nil
    }

    func title(locale: Locale) -> String {
        let book = bookTitle(locale: locale)
        let chapter = chapterTitle(locale: locale)
        return chapter.isEmpty ? book : book + " · " + chapter
    }

    func bookTitle(locale: Locale) -> String {
        locale.language.languageCode?.identifier == "ar" || bookEnglish.isEmpty ? bookArabic : bookEnglish
    }

    func chapterTitle(locale: Locale) -> String {
        (locale.language.languageCode?.identifier == "ar" && !arabic.isEmpty) || english.isEmpty ? arabic : english
    }
}

/// Preview text is prepared one result at a time; pages never retain complete narration text.
struct Hadith: Identifiable, Hashable, Sendable {
    static let supplicationCollectionID = "openiti-Sahifa-Sajjadiyya"

    static let supplicationCollectionIDs = [supplicationCollectionID, "mafatih-supplications"]

    var isSupplication: Bool {
        Self.supplicationCollectionIDs.contains(collectionID)
    }

    var displayNumber: Int? {
        if collectionID == "openiti-wasail" || collectionID == "openiti-bihar" {
            return source?.sourceID
        }
        return isSupplication ? nil : (readingNumber ?? number)
    }

    let id: Int
    let collectionID: String
    let number: Int
    let chapter: HadithChapter
    let arabic: String
    let englishNarrator: String
    let english: String
    var source: HadithSource?
    var layout: HadithLayout?
    var arabicDisplay: AttributedString = .init()
    var englishDisplay: AttributedString = .init()
    var narratorDisplay: AttributedString = .init()
    var readingWords = 0
    var readingNumber: Int?
    var translation: SupplicationTranslation?
}

struct HadithPage: Sendable {
    let rows: [Hadith]
    let hasMore: Bool
    var usedOrderedFallback = false
    var nextCursor: HadithCursor?
    var relatedIDs: Set<Int> = []
}

struct HadithDetail: Sendable {
    let narration: Hadith
    let author: String
    let authorArabic: String

    func authorName(locale: Locale) -> String {
        locale.language.languageCode?.identifier == "ar" && !authorArabic.isEmpty ? authorArabic : author
    }

    let gradings: [HadithGrading]
    let previousID: Int?
    let nextID: Int?
}

struct HadithRequest: Codable, Hashable, Sendable {
    var query = ""
    var collectionID: String?
    var chapterID: Int?
    var number: Int?
    /// Library-level scope; ignored once a single collection is chosen.
    var group: HadithBookGroup?
    var cursor = HadithCursor()
}

struct HadithGrading: Identifiable, Hashable, Sendable {
    let id: Int
    let graderID: String?
    let graderArabic: String
    let graderEnglish: String
    let gradeArabic: String
    let gradeEnglish: String
    let referenceArabic: String
    let referenceEnglish: String
    let status: String
    let originalText: String

    func grader(locale: Locale) -> String {
        localized(arabic: graderArabic, english: graderEnglish, locale: locale)
    }

    func judgment(locale: Locale) -> String {
        localized(arabic: gradeArabic, english: gradeEnglish, locale: locale)
    }

    func reference(locale: Locale) -> String {
        localized(arabic: referenceArabic, english: referenceEnglish, locale: locale)
    }

    private func localized(arabic: String, english: String, locale: Locale) -> String {
        if locale.language.languageCode?.identifier == "ar" {
            arabic.isEmpty ? english : arabic
        } else {
            english.isEmpty ? arabic : english
        }
    }
}

enum HadithBookGroup: String, CaseIterable, Codable, Identifiable, Sendable {
    case four, six, other

    static let fourCollectionIDs = ["alkafi", "additional-Man-La-Yahduruh-al-Faqih-Saduq",
                                    "additional-Tahdhib-al-Ahkam-Tusi", "additional-Al-Istibsar-Tusi"]
    static let sixCollectionIDs = ["bukhari", "muslim", "abudawud", "tirmidhi", "nasai", "ibnmajah"]

    var title: LocalizedStringResource {
        switch self {
        case .four: "The Four"
        case .six: "The Six"
        case .other: "Other"
        }
    }

    var id: Self {
        self
    }

    init(collectionID: String) {
        self = if Self.sixCollectionIDs.contains(collectionID) {
            .six
        } else if Self.fourCollectionIDs.contains(collectionID) {
            .four
        } else {
            .other
        }
    }
}

struct HadithCursor: Codable, Hashable, Sendable {
    enum Phase: Int, Codable, CaseIterable, Sendable { case words, substring, broader }
    var phase: Phase = .words
    var afterID = 0
}

/// Source identity survives generated SQLite row renumbering.
struct HadithSource: Codable, Hashable, Sendable {
    let book: String
    let chapterFile: String
    let number: Int
    let sourceID: Int?
    /// Encoded once; list rows use it as their identity on every render.
    let key: String

    private enum CodingKeys: String, CodingKey { case book, chapterFile, number, sourceID }

    private struct Payload: Encodable {
        let book: String
        let chapterFile: String
        let number: Int
        let sourceID: Int?
    }

    init(book: String, chapterFile: String, number: Int, sourceID: Int?) {
        self.book = book; self.chapterFile = chapterFile; self.number = number; self.sourceID = sourceID
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        key = (try? encoder.encode(Payload(book: book, chapterFile: chapterFile, number: number, sourceID: sourceID)).base64EncodedString()) ?? ""
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(book: container.decode(String.self, forKey: .book), chapterFile: container.decode(String.self, forKey: .chapterFile),
                      number: container.decode(Int.self, forKey: .number), sourceID: container.decodeIfPresent(Int.self, forKey: .sourceID))
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(book, forKey: .book)
        try container.encode(chapterFile, forKey: .chapterFile)
        try container.encode(number, forKey: .number)
        try container.encodeIfPresent(sourceID, forKey: .sourceID)
    }

    var isLegacyNahj: Bool {
        book == "additional-Nahj-al-Balagha-Radi" && chapterFile == "32.json" &&
            number > 0 && (sourceID == nil || sourceID == number)
    }

    init?(key: String) {
        guard let data = Data(base64Encoded: key), let value = try? JSONDecoder().decode(Self.self, from: data) else { return nil }
        self = value
    }
}

/// Groups by source identity, retaining the database's book and chapter order.
struct HadithContentsGroup: Identifiable {
    let id: String
    var chapters: [HadithChapter]

    static func groups(_ chapters: [HadithChapter], matching query: String = "") -> [Self] {
        var groups: [Self] = []
        var indices: [String: Int] = [:]
        for chapter in chapters where chapter.matches(query) {
            if let index = indices[chapter.bookID] {
                groups[index].chapters.append(chapter)
            } else {
                indices[chapter.bookID] = groups.count
                groups.append(Self(id: chapter.bookID, chapters: [chapter]))
            }
        }
        return groups
    }
}

enum HadithSearch {
    static func number(_ query: String) -> Int? {
        let digits = query.filter { !$0.isWhitespace }
        guard digits.unicodeScalars.allSatisfy({ CharacterSet.decimalDigits.contains($0) }),
              let number = QuranSearchText.number(digits), number > 0 else { return nil }
        return number
    }

    static func chapter(_ query: String) -> Int? {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let digits: Substring
        if text.hasPrefix("ch") {
            digits = text.dropFirst(2)
        } else if text.hasPrefix("ج") {
            digits = text.dropFirst()
        } else {
            return nil
        }
        guard !digits.contains(where: \.isWhitespace) else { return nil }
        return number(String(digits))
    }
}
