import Foundation
@testable import Muntathir
import Testing

struct PoemTests {
    private final class BundleToken {}

    @Test func bilingualAnnotationsAndPeople() throws {
        let bundle = Bundle(for: BundleToken.self)
        let file = try #require(bundle.url(forResource: "bilingual-poem", withExtension: "json"))
        let poem = try JSONDecoder().decode(Poem.self, from: Data(contentsOf: file))
        #expect(poem.authors == ["First poet", "Second poet"])
        #expect(poem.reciters?.map(\.name) == ["First reciter", "Second reciter"])
        #expect(poem.reciters?.map(\.url) == [URL(string: "https://example.com/recording.mp3"), nil])
        let ar = poem.editions[0]
        #expect(ar.runs[0].text == ar.runs[1].text + "\n\n")
        #expect(ar.notes(for: ar.runs[0]).isEmpty)
        #expect(ar.notes(for: ar.runs[1]).map(\.kind) == [.meaning, .general])
        #expect(ArabicDisplay.plain(ar.runs[1].text) == "نور")
        #expect(ar.description == "قصيدة للاختبار.")
        let en = poem.editions[1]
        #expect(en.description == nil)
        #expect(en.runs.map(\.speakerID) == [nil, "ali", "ali", "ali", "ali"])
        #expect(en.runs.map(\.addresseeID) == [nil, "traveller", "traveller", "traveller", "traveller"])
        #expect(ar.runs.allSatisfy { $0.addresseeID == nil })
        #expect(poem.subjectIDs == ["ali"])
        #expect(poem.subjects.map(\.figureID) == ["ali-ibn-abi-talib"])
        #expect(en.notes(for: en.runs[2]).first?.personIDs == ["ali"])
        #expect(poem.mentions.map(\.id) == ["ali", "traveller"])
        let figures = try #require(bundle.url(forResource: "figures", withExtension: "json"))
        let library = try FigureLibrary(data: Data(contentsOf: figures), events: [])
        #expect(try library.byID[#require(poem.mentions[0].figureID)] != nil)
        #expect(poem.mentions[1].figureID == nil)
    }

    @Test func addresseesAndSubjectsAreOptional() throws {
        let json = """
        {"category":"ritha","mentionedIDs":["x","y"],"id": "p", "title": "T", "authors": ["A"], "people": [{"id": "x", "name": "X"}, {"id": "y", "name": "Y"}],
         "editions": [{"language": "en", "translator": "", "source": "", "notes": {}, "runs": [
           {"text": "Plain\\n"}, {"text": "Said\\n", "speakerID": "x"}, {"text": "To Y\\n", "speakerID": "x", "addresseeID": "y"}]}]}
        """
        let poem = try JSONDecoder().decode(Poem.self, from: Data(json.utf8))
        #expect(poem.subjectIDs == nil)
        #expect(poem.subjects.isEmpty)
        #expect(poem.editions[0].runs.map(\.addresseeID) == [nil, nil, "y"])
        #expect(poem.mentions.map(\.id) == ["x", "y"])
    }

    @Test func searchMatchesTitlesPoetsAndLines() throws {
        let bundle = Bundle(for: BundleToken.self)
        let file = try #require(bundle.url(forResource: "bilingual-poem", withExtension: "json"))
        let poem = try JSONDecoder().decode(Poem.self, from: Data(contentsOf: file))
        // Runs split at notes join into whole lines; the stanza break leaves no blank line.
        #expect(Poem.lines(in: poem.editions[0]) == ["نُورٌ", "نُورٌ عَلِيّ"])
        #expect(Poem.lines(in: poem.editions[1]) == ["Light", "Light for Ali and the traveller"])
        #expect(poem.titleMatches(QuranSearchText.queryTerms("voices")))
        #expect(poem.titleMatches(QuranSearchText.queryTerms("second poet")))
        #expect(!poem.titleMatches(QuranSearchText.queryTerms("traveller")))
        #expect(!poem.titleMatches([]))
        // Typed without diacritics, the Arabic still matches.
        #expect(poem.lineMatches(QuranSearchText.queryTerms("علي")).map(\.id) == ["0:1"])
        #expect(poem.lineMatches(QuranSearchText.queryTerms("traveller")).map(\.text) == ["Light for Ali and the traveller"])
        #expect(poem.lineMatches(QuranSearchText.queryTerms("zzz")).isEmpty)
        #expect(poem.lineMatches([]).isEmpty)
    }

    @Test func filterGroupsMatchIndependently() throws {
        let file = try #require(Bundle(for: BundleToken.self).url(forResource: "bilingual-poem", withExtension: "json"))
        let poem = try JSONDecoder().decode(Poem.self, from: Data(contentsOf: file))
        #expect(poem.category == .ritha)
        let ali = "ali-ibn-abi-talib"
        var filters = PoemFilters()
        filters.mentions.selected = [ali, "absent"]
        #expect(filters.matches(poem))
        filters.mentions.requireAll = true
        #expect(!filters.matches(poem))
        filters.mentions.selected = [ali, poem.mentions[1].filterKey]
        filters.subjects.selected = filters.mentions.selected
        filters.authors = ["Second poet", "Other"]
        #expect(filters.matches(poem))
        filters.subjects.requireAll = true
        #expect(!filters.matches(poem))
        filters.subjects.selected = []
        filters.authors = ["Other"]
        #expect(!filters.matches(poem))
    }

    @Test func sectionsByAuthor() {
        func poem(_ id: String, _ authors: [String]) -> Poem {
            Poem(id: id, title: id, category: .madh, mentionedIDs: [], authors: authors, reciters: nil, subjectIDs: nil, people: [], editions: [])
        }
        let groups = Poem.byAuthor([poem("a", ["Zayd"]), poem("b", ["Amr", "Zayd"]), poem("c", ["Zayd"]), poem("d", ["Amr"])])
        #expect(groups.map(\.byline) == ["Amr", ["Amr", "Zayd"].formatted(.list(type: .and)), "Zayd"])
        #expect(groups.map { $0.poems.map(\.id) } == [["d"], ["b"], ["a", "c"]])
    }
}
