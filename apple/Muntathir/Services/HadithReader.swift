import Darwin
import Foundation
import SQLite3

actor HadithReader {
    private var database: HadithDatabase
    static let pageSize = 50
    private var recentPages: [(HadithRequest, HadithPage)] = []
    private var rankedRequest: HadithRequest?
    private var rankedMatches: [(id: Int, phase: HadithCursor.Phase)] = []
    private var rankedPositions: [Int: Int] = [:]
    /// One open connection per installed file keeps SQLite's schema and page caches warm between calls.
    private var openConnection: (url: URL, connection: HadithConnection, legacy: Bool)?

    init(database: HadithDatabase = HadithDatabase()) {
        self.database = database
    }

    /// Actor serialization drains an active synchronous query before replacing/removing its file.
    func install(_ url: URL?, fullValidation: Bool = true) throws {
        resetCaches()
        guard let url else { database = HadithDatabase(url: nil); return }
        let candidate = HadithDatabase(url: url)
        try candidate.validate(full: fullValidation)
        database = candidate
    }

    /// Queries and the final atomic replacement share this actor's executor.
    func commit(_ staged: URL, to destination: URL) throws {
        try HadithDatabase(url: staged).validate()
        try Task.checkCancellation()
        // SQLite must not hold the file being replaced open.
        resetCaches()
        guard rename(staged.path, destination.path) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        database = HadithDatabase(url: destination)
    }

    private func resetCaches() {
        recentPages = []
        rankedRequest = nil
        rankedMatches = []
        rankedPositions = [:]
        openConnection = nil
    }

    private func sharedConnection() throws -> HadithConnection {
        try cachedConnection().connection
    }

    private func cachedConnection() throws -> (url: URL, connection: HadithConnection, legacy: Bool) {
        if let openConnection, openConnection.url == database.url {
            return openConnection
        }
        let connection = try database.connection()
        guard let url = database.url else { throw HadithDatabaseError.unavailable }
        let legacy = try connection.query("PRAGMA user_version") { sqlite3_column_int($0, 0) }.first == 7
        openConnection = (url, connection, legacy)
        return (url, connection, legacy)
    }

    func catalog() throws -> [HadithCollection] {
        try sharedConnection().query("""
        SELECT c.id, c.name_ar, c.name_en, count(h.id)
        FROM collection c JOIN book b ON b.collection_id = c.id JOIN hadith h ON h.book_id = b.id
        WHERE c.id NOT IN (?,?)
        GROUP BY c.id ORDER BY c.sort_order, c.id
        """, parameters: Hadith.supplicationCollectionIDs) {
            var collection = HadithCollection(id: QuranConnection.text($0, 0), arabic: QuranConnection.text($0, 1),
                                              english: QuranConnection.text($0, 2), count: Int(sqlite3_column_int($0, 3)))
            collection.searchKey = TitleSearchKey.make(collection.arabic, collection.english)
            return collection
        }
    }

    func chapters(collectionID: String? = nil) throws -> [HadithChapter] {
        try sharedConnection().query("""
        SELECT c.id, c.name_ar, c.name_en, \(Self.bookName("ar")), \(Self.bookName("en")), b.id, c.hadith_count, b.collection_id, c.chapter_idx, (SELECT coalesce(sum(r.words),0) FROM hadith h JOIN hadith_reading r ON r.hadith_id=h.id WHERE h.chapter_id=c.id)
        FROM chapter c JOIN book b ON b.id = c.book_id
        WHERE c.hadith_count > 0 AND b.collection_id NOT IN (?,?) \(collectionID == nil ? "" : "AND b.collection_id = ?")
        ORDER BY b.sort_order, c.chapter_idx, c.id
        """, parameters: Hadith.supplicationCollectionIDs + (collectionID.map { [$0] } ?? [])) { row in
            var chapter = Self.chapter(row, offset: 0)
            chapter.bookID = QuranConnection.text(row, 5)
            chapter.count = Int(sqlite3_column_int(row, 6))
            chapter.collectionID = QuranConnection.text(row, 7)
            chapter.index = Int(sqlite3_column_int(row, 8))
            chapter.readingWords = Int(sqlite3_column_int(row, 9))
            chapter.searchKey = TitleSearchKey.make(chapter.arabic, chapter.english, chapter.bookArabic, chapter.bookEnglish)
            return chapter
        }
    }

    func introductions(collectionID: String, chapterID: Int? = nil) throws -> [HadithIntroduction] {
        try sharedConnection().query("""
        SELECT i.id, i.title, i.arabic, i.english, \(Self.bookName("ar")), \(Self.bookName("en")), i.book_id
        FROM introduction i JOIN book b ON b.id=i.book_id
        WHERE b.collection_id=? AND i.id=(
            SELECT first.id FROM introduction first JOIN book volume ON volume.id=first.book_id
            WHERE volume.collection_id=b.collection_id ORDER BY volume.sort_order, first.sort_order, first.id LIMIT 1
        ) \(chapterID == nil ? "" : "AND i.chapter_id=CAST(? AS INTEGER)")
        ORDER BY b.sort_order, i.sort_order, i.id
        """, parameters: [collectionID] + (chapterID.map { [String($0)] } ?? [])) {
            // Lists only need the reading time, not the full text.
            let introduction = Self.introduction($0)
            return HadithIntroduction(id: introduction.id, title: introduction.title, arabic: "", english: "",
                                      bookArabic: introduction.bookArabic, bookEnglish: introduction.bookEnglish,
                                      bookID: introduction.bookID, readingWords: introduction.readingWords)
        }
    }

    func introduction(id: Int) throws -> HadithIntroduction {
        guard let result = try sharedConnection().query("""
        SELECT i.id, i.title, i.arabic, i.english, \(Self.bookName("ar")), \(Self.bookName("en")), i.book_id
        FROM introduction i JOIN book b ON b.id=i.book_id WHERE i.id=CAST(? AS INTEGER)
        """, parameters: [String(id)], row: Self.introduction).first else { throw HadithDatabaseError.invalidReference }
        return result
    }

    /// Resolves saved introduction highlights, whose book ID survives database rebuilds unlike the row ID.
    func introduction(book: String) throws -> HadithIntroduction? {
        try sharedConnection().query("""
        SELECT i.id, i.title, i.arabic, i.english, \(Self.bookName("ar")), \(Self.bookName("en")), i.book_id
        FROM introduction i JOIN book b ON b.id=i.book_id WHERE i.book_id=? ORDER BY i.sort_order, i.id LIMIT 1
        """, parameters: [book], row: Self.introduction).first
    }

    private static func introduction(_ row: OpaquePointer) -> HadithIntroduction {
        HadithIntroduction(id: Int(sqlite3_column_int(row, 0)), title: QuranConnection.text(row, 1),
                           arabic: QuranConnection.text(row, 2), english: QuranConnection.text(row, 3),
                           bookArabic: QuranConnection.text(row, 4), bookEnglish: QuranConnection.text(row, 5),
                           bookID: QuranConnection.text(row, 6),
                           readingWords: ReadingTime.words(arabic: QuranConnection.text(row, 2), english: QuranConnection.text(row, 3)))
    }

    func page(_ request: HadithRequest) throws -> HadithPage {
        try Task.checkCancellation()
        if let index = recentPages.firstIndex(where: { $0.0 == request }) {
            let entry = recentPages.remove(at: index)
            recentPages.append(entry)
            return entry.1
        }
        let result = try loadPage(request)
        recentPages.append((request, result))
        if recentPages.count > 8 {
            recentPages.removeFirst()
        }
        return result
    }

    private func loadPage(_ request: HadithRequest) throws -> HadithPage {
        try Task.checkCancellation()
        let terms = QuranSearchText.queryTerms(request.query)
        if !request.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, terms.isEmpty {
            return HadithPage(rows: [], hasMore: false)
        }
        if let number = request.number, number <= 0 {
            throw HadithDatabaseError.invalidReference
        }
        var conditions = ["b.collection_id NOT IN (?,?)"]
        var scopeParameters = Hadith.supplicationCollectionIDs
        if let collectionID = request.collectionID {
            conditions.append("b.collection_id = ?")
            scopeParameters.append(collectionID)
        } else if let group = request.group {
            let (condition, parameters) = group.sqlCondition
            conditions.append(condition)
            scopeParameters += parameters
        }
        if let chapterID = request.chapterID {
            conditions.append("h.chapter_id = CAST(? AS INTEGER)")
            scopeParameters.append(String(chapterID))
        }
        if let number = request.number {
            conditions.append("CASE WHEN b.collection_id IN ('openiti-wasail','openiti-bihar') THEN h.source_id ELSE coalesce((SELECT display_number FROM hadith_reading WHERE hadith_id=h.id),h.id_in_book) END = CAST(? AS INTEGER)")
            scopeParameters.append(String(number))
        }
        let (_, connection, legacy) = try cachedConnection()
        let predicate = conditions.joined(separator: " AND ")
        let base = "FROM hadith h JOIN book b ON b.id = h.book_id"
        let usedOrderedFallback = false
        var selected: [(id: Int, phase: HadithCursor.Phase)] = []
        if terms.isEmpty {
            selected = try connection.query("SELECT h.id \(base) WHERE \(predicate) AND h.id > CAST(? AS INTEGER) ORDER BY h.id LIMIT 51",
                                            parameters: scopeParameters + [String(request.cursor.afterID)])
            {
                (Int(sqlite3_column_int($0, 0)), .words)
            }
        } else {
            var key = request
            key.cursor = HadithCursor()
            if rankedRequest != key {
                let (words, phrase) = QuranSearchText.ftsQuery(terms)
                let literalCheck = legacy ? "AND hadith_literal_rank(h.arabic,h.english_narrator || ' ' || h.english_text,?) < 2" : ""
                // Rank IDs in SQLite; never hydrate and score the entire corpus in Swift.
                // Exact phrases rank before prefix and all-word matches. A single exact word is
                // its own phrase, so it skips the second pair of index lookups.
                let single = words == phrase
                let phrases = single ? "" : """
                , phrases AS (
                  SELECT rowid AS id FROM hadith_words WHERE hadith_words MATCH ?
                  UNION SELECT rowid FROM hadith_en WHERE hadith_en MATCH ?
                )
                """
                rankedMatches = try connection.query("""
                WITH matches AS (
                  SELECT rowid AS id FROM hadith_words WHERE hadith_words MATCH ?
                  UNION SELECT rowid FROM hadith_en WHERE hadith_en MATCH ?
                )\(phrases)
                SELECT h.id, \(single ? "0" : "CASE WHEN h.id IN (SELECT id FROM phrases) THEN 0 ELSE 1 END") AS tier
                \(base) WHERE \(predicate) AND h.id IN (SELECT id FROM matches) \(literalCheck)
                ORDER BY tier, h.book_id, (SELECT file_name FROM chapter WHERE id=h.chapter_id), h.id_in_book, h.id
                """, parameters: [words, words] + (single ? [] : [phrase, phrase]) + scopeParameters + (legacy ? [request.query] : [])) {
                    (Int(sqlite3_column_int($0, 0)), HadithCursor.Phase(rawValue: Int(sqlite3_column_int($0, 1)))!)
                }
                rankedPositions = Dictionary(rankedMatches.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
                rankedRequest = key
            }
            let start = request.cursor.afterID == 0 ? 0 : (rankedPositions[request.cursor.afterID].map { $0 + 1 } ?? 0)
            selected = Array(rankedMatches.dropFirst(start).prefix(51))
        }

        let visible = Array(selected.prefix(Self.pageSize))
        guard !visible.isEmpty else { return HadithPage(rows: [], hasMore: false, usedOrderedFallback: usedOrderedFallback) }
        let byID = try previews(ids: visible.map(\.id), terms: terms, in: connection)
        let hasMore = selected.count > Self.pageSize
        let last = visible[visible.count - 1]
        return HadithPage(rows: visible.compactMap { byID[$0.id] }, hasMore: hasMore,
                          usedOrderedFallback: usedOrderedFallback,
                          nextCursor: hasMore ? HadithCursor(phase: last.phase, afterID: last.id) : nil,
                          relatedIDs: Set(visible.filter { $0.phase == .broader }.map(\.id)))
    }

    /// Preview rows only: full narrations stay in the actor, and every row is hydrated by one query.
    private func previews(ids: [Int], terms: [String], in connection: HadithConnection) throws -> [Int: Hadith] {
        guard !ids.isEmpty else { return [:] }
        let placeholders = ids.map { _ in "?" }.joined(separator: ",")
        let values = try connection.query("""
        SELECT \(Self.columns) \(Self.joins)
        WHERE h.id IN (\(placeholders))
        """, parameters: ids.map(String.init)) { row in
            try Task.checkCancellation()
            var narration = Self.narration(row)
            let preview = HadithLayout.preview(narration.arabic, terms: terms)
            narration.arabicDisplay = HadithText.preview(preview, terms: terms)
            narration.englishDisplay = HadithText.preview(narration.englishNarrator + " " + narration.english, terms: terms)
            return Hadith(id: narration.id, collectionID: narration.collectionID, number: narration.number,
                          chapter: narration.chapter, arabic: String(narration.arabicDisplay.characters), englishNarrator: "",
                          english: String(narration.englishDisplay.characters),
                          source: narration.source, arabicDisplay: narration.arabicDisplay, englishDisplay: narration.englishDisplay,
                          readingWords: narration.readingWords, readingNumber: narration.readingNumber)
        }
        return Dictionary(values.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    /// Smart-search references resolved and previewed on one connection, in the order the service ranked them.
    func searchPreviews(_ references: [(book: String, chapter: String, number: Int)], query: String) throws -> [Hadith] {
        var ids: [Int] = []
        var seen = Set<Int>()
        for reference in references {
            if let id = try resolveSearch(book: reference.book, chapter: reference.chapter, number: reference.number), seen.insert(id).inserted {
                ids.append(id)
            }
        }
        let byID = try previews(ids: ids, terms: QuranSearchText.queryTerms(query), in: sharedConnection())
        return ids.compactMap { byID[$0] }.filter { !$0.isSupplication }
    }

    func detail(id: Int, query: String = "", orderedFallback _: Bool = false, translation: String = "auto", languages: [String] = Locale.preferredLanguages) throws -> HadithDetail {
        let connection = try sharedConnection()
        guard var narration = try connection.query("SELECT \(Self.columns) \(Self.joins) WHERE h.id = CAST(? AS INTEGER)", parameters: [String(id)], row: Self.narration).first else {
            throw HadithDatabaseError.invalidReference
        }
        let terms = QuranSearchText.queryTerms(query)
        narration.arabicDisplay = HadithText.highlighted(narration.arabic, terms: terms)
        if !narration.isSupplication {
            narration.layout = HadithLayout(HighlightTextContent.canonical(narration.arabicDisplay))
        }
        narration.englishDisplay = HadithText.highlighted(narration.english, terms: terms)
        narration.narratorDisplay = HadithText.highlighted(narration.englishNarrator, terms: terms)
        if narration.isSupplication {
            narration.translation = try SupplicationTranslation.selected(from: translations(id: id), selection: translation, languages: languages)
        }
        let author = try connection.query("""
        SELECT COALESCE(b.author, ''), b.author_ar FROM hadith h JOIN book b ON b.id = h.book_id WHERE h.id = CAST(? AS INTEGER)
        """, parameters: [String(id)]) { (QuranConnection.text($0, 0), QuranConnection.text($0, 1)) }.first ?? ("", "")
        let gradings = try connection.query("""
        SELECT g.id, g.grader_id, COALESCE(r.name_ar, ''), COALESCE(r.name_en, ''),
               g.grade_ar, g.grade_en, g.reference_ar, g.reference_en, g.status, g.original_text
        FROM hadith_grading g LEFT JOIN grader r ON r.id = g.grader_id
        WHERE g.hadith_id = CAST(? AS INTEGER) ORDER BY g.id
        """, parameters: [String(id)]) {
            HadithGrading(id: Int(sqlite3_column_int($0, 0)),
                          graderID: sqlite3_column_type($0, 1) == SQLITE_NULL ? nil : QuranConnection.text($0, 1),
                          graderArabic: QuranConnection.text($0, 2), graderEnglish: QuranConnection.text($0, 3),
                          gradeArabic: QuranConnection.text($0, 4), gradeEnglish: QuranConnection.text($0, 5),
                          referenceArabic: QuranConnection.text($0, 6), referenceEnglish: QuranConnection.text($0, 7),
                          status: QuranConnection.text($0, 8), originalText: QuranConnection.text($0, 9))
        }
        func adjacent(_ comparison: String, order: String) throws -> Int? {
            try connection.query("""
            SELECT h.id FROM hadith h JOIN book b ON b.id = h.book_id
            WHERE b.collection_id = ? AND h.id \(comparison) CAST(? AS INTEGER)
            ORDER BY h.id \(order) LIMIT 1
            """, parameters: [narration.collectionID, String(id)]) { Int(sqlite3_column_int($0, 0)) }.first
        }
        return try HadithDetail(narration: narration, author: author.0, authorArabic: author.1, gradings: gradings,
                                previousID: adjacent("<", order: "DESC"), nextID: adjacent(">", order: "ASC"))
    }

    func translationLanguages() throws -> [String] {
        let connection = try sharedConnection()
        guard try hasTranslations(connection) else { return [] }
        return try connection.query("SELECT DISTINCT language FROM supplication_translation ORDER BY language") { QuranConnection.text($0, 0) }
    }

    private func hasTranslations(_ connection: HadithConnection) throws -> Bool {
        try !connection.query("SELECT name FROM sqlite_master WHERE type='table' AND name='supplication_translation'", row: { QuranConnection.text($0, 0) }).isEmpty
    }

    func translations(id: Int) throws -> [SupplicationTranslation] {
        let connection = try sharedConnection()
        guard try hasTranslations(connection) else { return [] }
        return try connection.query("SELECT language,edition,text FROM supplication_translation WHERE hadith_id=CAST(? AS INTEGER) ORDER BY language,edition", parameters: [String(id)]) {
            SupplicationTranslation(language: QuranConnection.text($0, 0), edition: QuranConnection.text($0, 1), text: QuranConnection.text($0, 2))
        }
    }

    /// Keep full texts inside the reader actor; lists receive only short matching previews.
    func supplications(query: String = "", translation: String = "auto", languages: [String] = Locale.preferredLanguages, locators: [String]? = nil) throws -> [Hadith] {
        let terms = QuranSearchText.queryTerms(query)
        if locators == nil, !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, terms.isEmpty {
            return []
        }
        let rows = try sharedConnection().query("""
        SELECT \(Self.columns) \(Self.joins)
        WHERE b.collection_id IN (?,?) AND c.chapter_idx > 0
        ORDER BY b.sort_order, c.chapter_idx, h.id
        """, parameters: Hadith.supplicationCollectionIDs, row: Self.narration)
        guard !rows.isEmpty else { throw HadithDatabaseError.incompatible }
        var titled: [Hadith] = []
        var content: [Hadith] = []
        let requested = Set(locators ?? [])
        var ranked: [String: Hadith] = [:]
        for row in rows {
            try Task.checkCancellation()
            let locator = row.source.map { "\($0.book):\($0.chapterFile):\($0.number)" }
            if locators != nil, !requested.contains(locator ?? "") {
                continue
            }
            let variants = try translations(id: row.id)
            let title = QuranSearchText.normalize(row.chapter.arabic + " " + row.chapter.english).lowercased()
            func matches(_ text: String) -> Bool {
                let normalized = title + " " + QuranSearchText.normalize(text).lowercased()
                return terms.allSatisfy { normalized.contains($0) }
            }
            let titleMatch = terms.allSatisfy { title.contains($0) }
            let selected = SupplicationTranslation.selected(from: variants, selection: translation, languages: languages)
            let matched = selected.flatMap { matches($0.text) ? $0 : nil } ?? variants.first { matches($0.text) }
            guard locators != nil || matches(row.arabic + " " + row.english) || matched != nil else { continue }
            let preview = HadithText.preview(row.arabic, terms: terms)
            var result = Hadith(id: row.id, collectionID: row.collectionID, number: row.number,
                                chapter: row.chapter, arabic: String(preview.characters), englishNarrator: "",
                                english: "", source: row.source, arabicDisplay: preview, readingWords: row.readingWords, readingNumber: row.readingNumber)
            if !terms.isEmpty, let matched = titleMatch || locators != nil ? selected : matched {
                let excerpt = HadithText.preview(matched.text, terms: terms)
                result.translation = SupplicationTranslation(language: matched.language, edition: matched.edition, text: String(excerpt.characters))
            }
            if let locator, locators != nil {
                ranked[locator] = result
            } else if titleMatch {
                titled.append(result)
            } else {
                content.append(result)
            }
        }
        return locators?.compactMap { ranked[$0] } ?? (titled + content)
    }

    func source(id: Int) throws -> HadithSource? {
        try sharedConnection().query("SELECT b.id, c.file_name, h.id_in_book, h.source_id \(Self.joins) WHERE h.id = CAST(? AS INTEGER)", parameters: [String(id)]) {
            HadithSource(book: QuranConnection.text($0, 0), chapterFile: QuranConnection.text($0, 1),
                         number: Int(sqlite3_column_int($0, 2)), sourceID: sqlite3_column_type($0, 3) == SQLITE_NULL ? nil : Int(sqlite3_column_int($0, 3)))
        }.first
    }

    /// Preserve collection/volume and chapter boundaries when opting into online search.
    func meaningSearchScope(_ request: HadithRequest) throws -> (sources: [String]?, chapter: String?) {
        if let id = request.chapterID {
            guard let source = try chapterSource(id: id) else { throw URLError(.resourceUnavailable) }
            return ([source.book], source.chapterFile)
        }
        guard let collection = request.collectionID else {
            guard let group = request.group else { return (nil, nil) }
            let (condition, parameters) = group.sqlCondition
            let books = try sharedConnection().query("SELECT b.id FROM book b WHERE \(condition) ORDER BY b.id", parameters: parameters) {
                QuranConnection.text($0, 0)
            }
            guard !books.isEmpty else { throw URLError(.resourceUnavailable) }
            return (books, nil)
        }
        let books = try sharedConnection().query("SELECT id FROM book WHERE collection_id = ? ORDER BY id", parameters: [collection]) {
            QuranConnection.text($0, 0)
        }
        guard !books.isEmpty else { throw URLError(.resourceUnavailable) }
        return (books, nil)
    }

    func chapterSource(id: Int?) throws -> HadithSource? {
        guard let id else { return nil }
        return try sharedConnection().query("SELECT book_id, file_name FROM chapter WHERE id = CAST(? AS INTEGER)", parameters: [String(id)]) {
            HadithSource(book: QuranConnection.text($0, 0), chapterFile: QuranConnection.text($0, 1), number: 0, sourceID: nil)
        }.first
    }

    func chapterID(for source: HadithSource) throws -> Int? {
        try sharedConnection().query("SELECT id FROM chapter WHERE book_id = ? AND file_name = ?", parameters: [source.book, source.chapterFile]) {
            Int(sqlite3_column_int($0, 0))
        }.first
    }

    private func revisedNahj(_ source: HadithSource) throws -> Int? {
        guard source.isLegacyNahj else { return nil }
        let db = try sharedConnection()
        guard try db.query("PRAGMA user_version", row: { sqlite3_column_int($0, 0) }).first == 9 else { return nil }
        return try db.query("SELECT hadith_id FROM nahj_legacy WHERE number = ?", parameters: [source.number]) {
            Int(sqlite3_column_int($0, 0))
        }.first
    }

    func revisedNarration(_ source: HadithSource) throws -> Hadith? {
        guard let id = try revisedNahj(source) else { return nil }
        return try detail(id: id).narration
    }

    func resolve(_ source: HadithSource) throws -> Int? {
        if let id = try revisedNahj(source) { return id }
        let matches = try sharedConnection().query("""
        SELECT h.id \(Self.joins) WHERE b.id = ? AND c.file_name = ?
        AND h.id_in_book = CAST(? AS INTEGER)
        AND (h.source_id = CAST(? AS INTEGER) OR (h.source_id IS NULL AND ? = '')) LIMIT 2
        """, parameters: [source.book, source.chapterFile, String(source.number), source.sourceID.map(String.init) ?? "", source.sourceID.map(String.init) ?? ""]) {
            Int(sqlite3_column_int($0, 0))
        }
        return matches.count == 1 ? matches.first : nil
    }

    /// Compact search references omit source IDs; ambiguous assets must never open the wrong narration.
    func resolveSearch(book: String, chapter: String, number: Int) throws -> Int? {
        if let id = try revisedNahj(HadithSource(book: book, chapterFile: chapter, number: number, sourceID: nil)) { return id }
        let matches = try sharedConnection().query("""
        SELECT h.id \(Self.joins) WHERE b.id = ? AND c.file_name = ?
        AND h.id_in_book = CAST(? AS INTEGER) LIMIT 2
        """, parameters: [book, chapter, String(number)]) {
            Int(sqlite3_column_int($0, 0))
        }
        return matches.count == 1 ? matches.first : nil
    }

    private static let joins = "FROM hadith h JOIN book b ON b.id = h.book_id JOIN chapter c ON c.id = h.chapter_id"

    private static func bookName(_ language: String) -> String {
        let sahifa = language == "ar" ? "WHEN c.id = '\(Hadith.supplicationCollectionID)' THEN 'الصحيفة السجادية' " : ""
        return "(SELECT CASE \(sahifa)WHEN c.name_\(language) = b.name_\(language) OR c.name_\(language) = '' THEN b.name_\(language) ELSE c.name_\(language) || ' · ' || b.name_\(language) END FROM collection c WHERE c.id = b.collection_id)"
    }

    private static var columns: String {
        "h.id, b.collection_id, h.id_in_book, c.id, c.name_ar, c.name_en, \(bookName("ar")), \(bookName("en")), h.arabic, h.english_narrator, h.english_text, b.id, c.file_name, h.source_id, (SELECT words FROM hadith_reading WHERE hadith_id=h.id), (SELECT display_number FROM hadith_reading WHERE hadith_id=h.id)"
    }

    private static func chapter(_ row: OpaquePointer, offset: Int32) -> HadithChapter {
        HadithChapter(id: Int(sqlite3_column_int(row, offset)), arabic: QuranConnection.text(row, offset + 1),
                      english: QuranConnection.text(row, offset + 2), bookArabic: QuranConnection.text(row, offset + 3),
                      bookEnglish: QuranConnection.text(row, offset + 4))
    }

    private static func narration(_ row: OpaquePointer) -> Hadith {
        Hadith(id: Int(sqlite3_column_int(row, 0)), collectionID: QuranConnection.text(row, 1),
               number: Int(sqlite3_column_int(row, 2)), chapter: chapter(row, offset: 3),
               arabic: QuranConnection.text(row, 8), englishNarrator: QuranConnection.text(row, 9),
               english: QuranConnection.text(row, 10),
               source: HadithSource(book: QuranConnection.text(row, 11), chapterFile: QuranConnection.text(row, 12),
                                    number: Int(sqlite3_column_int(row, 2)),
                                    sourceID: sqlite3_column_type(row, 13) == SQLITE_NULL ? nil : Int(sqlite3_column_int(row, 13))),
               readingWords: sqlite3_column_type(row, 14) == SQLITE_NULL
                   ? ReadingTime.words(arabic: QuranConnection.text(row, 8), english: QuranConnection.text(row, 10))
                   : Int(sqlite3_column_int(row, 14)),
               readingNumber: sqlite3_column_type(row, 15) == SQLITE_NULL ? nil : Int(sqlite3_column_int(row, 15)))
    }
}

private extension HadithBookGroup {
    /// Collection filter against `book b`; "Other" is everything outside the canonical groups.
    var sqlCondition: (String, [String]) {
        let ids = switch self {
        case .four: Self.fourCollectionIDs
        case .six: Self.sixCollectionIDs
        case .other: Self.fourCollectionIDs + Self.sixCollectionIDs
        }
        let placeholders = Array(repeating: "?", count: ids.count).joined(separator: ",")
        return ("b.collection_id \(self == .other ? "NOT IN" : "IN") (\(placeholders))", ids)
    }
}
