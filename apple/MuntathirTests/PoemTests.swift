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
        #expect(en.notes(for: en.runs[2]).first?.personID == "ali")
        #expect(poem.mentions.map(\.id) == ["ali", "traveller"])
        let figures = try #require(bundle.url(forResource: "figures", withExtension: "json"))
        let library = try FigureLibrary(data: Data(contentsOf: figures), events: [])
        #expect(try library.byID[#require(poem.mentions[0].figureID)] != nil)
        #expect(poem.mentions[1].figureID == nil)
    }

    @Test func sectionsByAuthor() {
        func poem(_ id: String, _ authors: [String]) -> Poem {
            Poem(id: id, title: id, authors: authors, reciters: nil, people: [], editions: [])
        }
        let groups = Poem.byAuthor([poem("a", ["Zayd"]), poem("b", ["Amr", "Zayd"]), poem("c", ["Zayd"]), poem("d", ["Amr"])])
        #expect(groups.map(\.byline) == ["Amr", ["Amr", "Zayd"].formatted(.list(type: .and)), "Zayd"])
        #expect(groups.map { $0.poems.map(\.id) } == [["d"], ["b"], ["a", "c"]])
    }
}
