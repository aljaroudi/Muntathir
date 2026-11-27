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
        let ar = poem.editions[0]
        #expect(ar.runs[0].text == ar.runs[1].text + "\n\n")
        #expect(ar.notes(for: ar.runs[0]).isEmpty)
        #expect(ar.notes(for: ar.runs[1]).map(\.kind) == [.meaning, .general])
        #expect(ArabicDisplay.plain(ar.runs[1].text) == "نور")
        let en = poem.editions[1]
        #expect(en.notes(for: en.runs[1]).first?.personID == "ali")
        #expect(poem.mentions.map(\.id) == ["ali", "traveller"])
        let figures = try #require(bundle.url(forResource: "figures", withExtension: "json"))
        let library = try FigureLibrary(data: Data(contentsOf: figures), events: [])
        #expect(try library.byID[#require(poem.mentions[0].figureID)] != nil)
        #expect(poem.mentions[1].figureID == nil)
    }
}
