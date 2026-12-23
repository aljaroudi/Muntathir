import Foundation
@testable import Muntathir
import SwiftData
import Testing

@MainActor struct QuranUserStoreTests {
    private func configuration(url: URL? = nil) -> ModelConfiguration {
        let schema = Schema([HighlightRecord.self, BookmarkRecord.self])
        if let url {
            return ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        }
        return ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    }

    @Test func multiVerseHighlightsSaveTogetherAndRejectInvalidBatches() throws {
        let store = QuranUserStore(configuration: configuration(), installationID: "A")
        let first = ReadingHighlight(source: "1:1", isHadith: false, excerpt: "first", reference: "1:1", color: .green, note: "Shared note")
        let second = ReadingHighlight(source: "1:2", isHadith: false, excerpt: "second", reference: "1:2", color: .green, note: "Shared note")
        try store.save([first, second])
        #expect(store.highlights.count == 2)
        #expect(store.highlights.allSatisfy { $0.color == .green && $0.note == "Shared note" })
        var invalid = second
        invalid.source = ""
        var changed = first
        changed.note = "Must not save"
        #expect(throws: QuranUserStoreError.self) { try store.save([changed, invalid]) }
        #expect(store.highlights.first { $0.id == first.id }?.note == "Shared note")
    }

    @Test func installationIdentityPersistsAndIsExcludedFromBackups() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let first = try QuranUserStore.localInstallationID(directory: directory)
        #expect(try QuranUserStore.localInstallationID(directory: directory) == first)
        #expect(try directory.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
    }

    @Test func multipleHighlightsKeepNotesAndSeparateQuranFromHadith() throws {
        let store = QuranUserStore(configuration: configuration(), installationID: "A")
        var first = ReadingHighlight(source: "1:1", isHadith: false, excerpt: "verse", reference: "1:1")
        first.note = "A private thought"
        var second = first
        second.id = UUID().uuidString
        second.color = .green
        second.note = "Another thought"
        var hadith = first
        hadith.id = UUID().uuidString
        hadith.isHadith = true
        try store.save(first)
        try store.save(second)
        try store.save(hadith)
        #expect(store.highlights(for: "1:1").count == 2)
        #expect(store.highlights(for: "1:1", isHadith: true).count == 1)
        try store.delete(first)
        #expect(store.highlights(for: "1:1").map(\.note) == ["Another thought"])
        let rows = try #require(store.container).mainContext.fetch(FetchDescriptor<HighlightRecord>())
        #expect(rows.contains { $0.highlightID == first.id && $0.isTombstone })
    }

    @Test func syncUsesStableTieBreakAndLocalEditsBeatImportedState() throws {
        let store = QuranUserStore(configuration: configuration(), installationID: "A")
        let context = try #require(store.container?.mainContext)
        var value = ReadingHighlight(source: "1:1", isHadith: false, excerpt: "text", reference: "1:1")
        for id in ["a", "z"] {
            let row = HighlightRecord(highlightID: value.id, installationID: id)
            row.recordID = id
            value.note = id
            row.payload = try JSONEncoder().encode(value)
            row.modifiedAt = Date(timeIntervalSince1970: 100)
            context.insert(row)
        }
        try context.save()
        let rows = try context.fetch(FetchDescriptor<HighlightRecord>()).map(HighlightSnapshot.init)
        store.receive(rows)
        #expect(store.highlights.first?.note == "z")
        #expect(HighlightSnapshot.winners(rows) == HighlightSnapshot.winners(rows.reversed()))
        value.note = "edited"
        try store.save(value, now: Date(timeIntervalSince1970: 50))
        #expect(store.highlights.first?.note == "edited")
        #expect(try #require(store.highlights.first).modifiedAt > Date(timeIntervalSince1970: 100))
        try store.delete(value, now: Date(timeIntervalSince1970: 50))
        #expect(store.highlights.isEmpty)
    }

    @Test func failedSaveAndDeleteRollBackAndCanRetry() throws {
        var fail = false
        let store = QuranUserStore(configuration: configuration(), installationID: "A") { context in
            if fail {
                throw QuranUserStoreError.unavailable
            }
            try context.save()
        }
        var value = ReadingHighlight(source: "1:1", isHadith: false, excerpt: "text", reference: "1:1")
        value.note = "saved"
        try store.save(value)
        fail = true
        value.note = "draft"
        #expect(throws: QuranUserStoreError.self) { try store.save(value) }
        #expect(store.highlights.first?.note == "saved")
        #expect(throws: QuranUserStoreError.self) { try store.delete(value) }
        #expect(store.highlights.count == 1)
        fail = false
        try store.save(value)
        #expect(store.highlights.first?.note == "draft")
    }

    @Test func highlightsSurviveReopening() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let config = configuration(url: directory.appending(path: "highlights.store"))
        let value = ReadingHighlight(source: "1:1", isHadith: false, excerpt: "text", reference: "1:1")
        do { let store = QuranUserStore(configuration: config, installationID: "A"); try store.save(value) }
        let reopened = QuranUserStore(configuration: config, installationID: "A")
        #expect(reopened.highlights.first?.id == value.id)
    }

    @Test func bookmarksDeduplicateAndRemainSeparateFromHighlights() throws {
        let store = QuranUserStore(configuration: configuration(), installationID: "A")
        let value = ReadingBookmark(source: "1:1", isHadith: false, excerpt: "verse", reference: "1:1")
        try store.save(value)
        try store.save(value)
        try store.save(ReadingBookmark(source: "1:1", isHadith: true, excerpt: "narration", reference: "1:1"))
        #expect(store.bookmarks.count == 2)
        #expect(store.bookmark(for: "1:1")?.createdAt == value.createdAt)
        #expect(store.highlights(for: "1:1").isEmpty)
        try store.delete(value)
        #expect(store.bookmark(for: "1:1") == nil)
        #expect(store.bookmark(for: "1:1", isHadith: true) != nil)
        let rows = try #require(store.container).mainContext.fetch(FetchDescriptor<BookmarkRecord>())
        #expect(rows.contains { $0.bookmarkID == value.id && $0.isTombstone })
    }

    @Test(arguments: [false, true]) func bookmarkFailuresRollBackAndCanRetry(ruling: Bool) throws {
        var fail = true
        let store = QuranUserStore(configuration: configuration(), installationID: "A") { context in
            if fail {
                throw QuranUserStoreError.unavailable
            }
            try context.save()
        }
        let value = ReadingBookmark(source: "1:1", isHadith: false, excerpt: "verse", reference: "1:1", ruling: ruling ? .init(authority: "sistani", language: "ar", siteID: "1:1") : nil)
        #expect(throws: QuranUserStoreError.self) { try store.save(value) }
        #expect(store.bookmarks.isEmpty)
        fail = false
        try store.save(value)
        fail = true
        #expect(throws: QuranUserStoreError.self) { try store.delete(value) }
        #expect(store.bookmarks.count == 1)
        fail = false
        try store.delete(value)
        #expect(store.bookmarks.isEmpty)
    }

    @Test func bookmarkSyncUsesStableWinnersAndLocalEditsBeatImports() throws {
        let store = QuranUserStore(configuration: configuration(), installationID: "A")
        let context = try #require(store.container).mainContext
        var value = ReadingBookmark(source: "1:1", isHadith: false, excerpt: "verse", reference: "1:1")
        for id in ["b", "z"] {
            let row = BookmarkRecord(bookmarkID: value.id, installationID: id)
            row.recordID = id
            value.reference = id
            row.payload = try JSONEncoder().encode(value)
            row.modifiedAt = Date(timeIntervalSince1970: 100)
            context.insert(row)
        }
        try context.save()
        let rows = try context.fetch(FetchDescriptor<BookmarkRecord>()).map(BookmarkSnapshot.init)
        #expect(BookmarkSnapshot.winners(rows) == BookmarkSnapshot.winners(rows.reversed()))
        store.receiveBookmarks(rows)
        #expect(store.bookmarks.first?.reference == "z")
        try store.delete(value, now: Date(timeIntervalSince1970: 1))
        #expect(store.bookmarks.isEmpty)
        try store.save(value, now: Date(timeIntervalSince1970: 1))
        #expect(store.bookmarks.count == 1)
        #expect(try #require(store.bookmarks.first).modifiedAt > Date(timeIntervalSince1970: 100))
    }

    @Test func addingBookmarkSchemaPreservesLegacyHighlightsAndPersistsBookmarks() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "legacy.store")
        var legacy = ReadingHighlight(source: "1:1", isHadith: false, excerpt: "verse", reference: "1:1")
        legacy.note = "Keep my note"
        legacy.color = .purple
        do {
            let config = ModelConfiguration(schema: Schema([HighlightRecord.self]), url: url, cloudKitDatabase: .none)
            let container = try ModelContainer(for: HighlightRecord.self, configurations: config)
            let row = HighlightRecord(highlightID: legacy.id, installationID: "A")
            row.payload = try JSONEncoder().encode(legacy)
            container.mainContext.insert(row)
            try container.mainContext.save()
        }
        let bookmark = ReadingBookmark(source: "1:1", isHadith: false, excerpt: "verse", reference: "1:1")
        do {
            let store = QuranUserStore(configuration: configuration(url: url), installationID: "A")
            #expect(store.unavailable == false)
            #expect(store.highlights == [legacy])
            try store.save(bookmark)
        }
        let reopened = QuranUserStore(configuration: configuration(url: url), installationID: "A")
        #expect(reopened.highlights == [legacy])
        #expect(reopened.bookmarks.first?.id == bookmark.id)
        #expect(reopened.bookmarks.first?.createdAt == bookmark.createdAt)
    }

    @Test func rangesPreserveRepeatedArabicTextAndRejectChangedSource() throws {
        let text = "بِسْمِ الله بِسْمِ الله"
        let range = (text as NSString).range(of: "بِسْمِ", options: .backwards)
        let selection = try #require(HighlightRange(range, in: text))
        let value = ReadingHighlight(source: "1:1", isHadith: false, block: "arabic", ranges: [selection], excerpt: selection.quote, reference: "1:1")
        #expect(value.ranges(in: text, block: "arabic") == [range])
        #expect(value.ranges(in: text, block: "en.qarai").isEmpty)
        #expect(!value.isAvailable(in: ["arabic": "changed"]))
        #expect(HighlightRange(NSRange(location: 999, length: 1), in: text) == nil)
    }

    @Test func multipleSelectionRangesAndWholeItemScope() throws {
        let text = "Arabic English العربية"
        let ranges = try [NSRange(location: 0, length: 6), (text as NSString).range(of: "العربية")].map { try #require(HighlightRange($0, in: text)) }
        let partial = ReadingHighlight(source: "source", isHadith: true, block: "english", ranges: ranges, excerpt: "selection", reference: "source")
        #expect(partial.ranges(in: text, block: "english").count == 2)
        let whole = ReadingHighlight(source: "source", isHadith: true, excerpt: text, reference: "source")
        for block in ["arabic", "english", "englishNarrator", "en.qarai"] {
            #expect(whole.ranges(in: text, block: block) == [NSRange(location: 0, length: text.utf16.count)])
        }
    }
}

extension QuranUserStoreTests {
    @Test func rulingsBookmarksKeepScopeAndLegacyRecords() throws {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = QuranUserStore(configuration: configuration(url: directory.appending(path: "rulings.store")), installationID: "rulings")
        let legacy = Data(#"{"source":"42","isHadith":false,"excerpt":"verse","reference":"42","createdAt":0,"modifiedAt":0}"#.utf8)
        let verse = try JSONDecoder().decode(ReadingBookmark.self, from: legacy)
        #expect(verse.kind == .quran)
        #expect(verse.id == "quran:42")
        try store.save(verse)
        let ids = [Rulings.ID(authority: "sistani", language: "ar", siteID: "42"),
                   Rulings.ID(authority: "sistani", language: "en", siteID: "42"),
                   Rulings.ID(authority: "shirazi", language: "ar", siteID: "42")]
        for id in ids {
            let bookmark = ReadingBookmark(source: id.siteID, isHadith: false, excerpt: "Question", reference: id.authority, ruling: id)
            #expect(try JSONDecoder().decode(ReadingBookmark.self, from: JSONEncoder().encode(bookmark)) == bookmark)
            let payload = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(bookmark)) as? [String: Any])
            #expect(payload["isHadith"] == nil)
            try store.save(bookmark)
        }
        #expect(Set(store.bookmarks.map(\.id)).count == 4)
        #expect(store.bookmarks.filter { $0.kind == .quran }.count == 1)
        #expect(store.bookmarks.filter { $0.kind == .ruling }.count == 3)
        let saved = try #require(store.bookmark(for: "42", ruling: ids[0]))
        #expect(SavedEntry(saved).title(locale: Locale(identifier: "ar")) == "sistani")
        store.reopen()
        #expect(store.bookmark(for: "42", ruling: ids[0])?.id == saved.id)
        try store.delete(saved)
        #expect(store.bookmarks.count == 3)
        #expect(store.bookmark(for: "42")?.id == verse.id)
    }
}

extension QuranUserStoreTests {
    @Test func nahjUpgradeMergesBookmarksAndKeepsSelections() async throws {
        let fixture = try HadithFixture(count: 1)
        defer { fixture.remove() }
        let reader = HadithReader(database: HadithDatabase(url: fixture.url))
        let store = QuranUserStore(configuration: configuration(), installationID: "A")
        let book = "additional-Nahj-al-Balagha-Radi"
        for number in [6, 7] {
            let key = HadithSource(book: book, chapterFile: "32.json", number: number, sourceID: number).key
            try store.save(ReadingBookmark(source: key, isHadith: true, excerpt: "old", reference: "old"))
            let quote = number == 6 ? "intentions" : "00"
            let range = try #require(HighlightRange(NSRange(location: 4, length: quote.count), in: "old " + quote))
            try store.save(ReadingHighlight(source: key, isHadith: true, block: "english", ranges: [range],
                                            excerpt: quote, reference: "old", note: String(number)))
        }
        try await store.migrateNahj(using: reader)
        #expect(store.bookmarks.count == 2)
        let write = try QuranConnection(path: fixture.url.path, flags: 2)
        try write.execute("CREATE TABLE nahj_legacy(number INTEGER PRIMARY KEY, hadith_id INTEGER)")
        try write.execute("INSERT INTO nahj_legacy VALUES(6,1),(7,1)")
        try write.execute("PRAGMA user_version=9")
        try await reader.install(fixture.url)
        #expect(try await reader.resolveSearch(book: book, chapter: "32.json", number: 7) == 1)
        try await store.migrateNahj(using: reader)
        let saved = store.highlights
        try await store.migrateNahj(using: reader)
        #expect(saved == store.highlights)
        #expect(store.bookmarks.count == 1)
        #expect(Set(saved.map(\.note)) == ["6", "7"])
        #expect(saved.allSatisfy { $0.source == store.bookmarks.first?.source })
        #expect(saved.first { $0.note == "6" }?.ranges.first?.location == 0)
        #expect(saved.first { $0.note == "7" }?.block == "legacy:english")
    }
}
