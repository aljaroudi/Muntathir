import Foundation

struct Poem: Decodable, Identifiable {
    enum Category: String, Decodable { case ritha, madh }

    struct Person: Decodable, Identifiable {
        let id: String
        let name: String?
        let figureID: String?

        /// Local person IDs only identify someone within one poem.
        var filterKey: String { figureID ?? name ?? id }
    }

    /// Someone who recited the poem, with an optional link to the recording.
    struct Reciter: Decodable, Hashable {
        let name: String
        let url: URL?
    }

    struct Note: Decodable {
        enum Kind: String, Decodable { case person, meaning, general }
        let kind: Kind
        let body: String
        /// Who a person note is about: ids in `people`.
        let personIDs: [String]?
    }

    struct Run: Decodable {
        let text: String
        let noteIDs: [String]?
        /// The person whose voice (لسان الحال) this run is in. Speaker parts cover whole lines.
        let speakerID: String?
        /// The person the speaker addresses in this part; only set alongside `speakerID`.
        let addresseeID: String?
    }

    struct Edition: Decodable {
        let language, translator, source: String
        /// The poem's significance or backstory, in this edition's language.
        let description: String?
        let runs: [Run]
        let notes: [String: Note]

        func notes(for run: Run) -> [Note] {
            (run.noteIDs ?? []).compactMap { notes[$0] }
        }
    }

    let id, title: String
    let category: Category
    let mentionedIDs: [String]
    let authors: [String]
    let reciters: [Reciter]?
    /// Who the poem is about: ids in `people`.
    let subjectIDs: [String]?
    let people: [Person]

    /// The people the poem is about, in the poem's order.
    var subjects: [Person] {
        (subjectIDs ?? []).compactMap { id in people.first { $0.id == id } }
    }

    /// The people a person note is about, in the note's order.
    func people(in note: Note) -> [Person] {
        (note.personIDs ?? []).compactMap { id in people.first { $0.id == id } }
    }

    /// The Figures a person note links.
    func figureIDs(of note: Note) -> [String] {
        people(in: note).compactMap(\.figureID)
    }

    let editions: [Edition]

    /// The authors as one credit, joined the way the current locale lists names.
    var byline: String {
        authors.formatted(.list(type: .and))
    }

    /// Poems sectioned by byline, sorted by name; a co-written poem sits under its joint byline, once.
    static func byAuthor(_ poems: [Self]) -> [(byline: String, poems: [Self])] {
        Dictionary(grouping: poems, by: \.byline)
            .map { (byline: $0.key, poems: $0.value) }
            .sorted { $0.byline.localizedStandardCompare($1.byline) == .orderedAscending }
    }

    /// A line of verse matching a search, in one edition.
    struct LineMatch: Identifiable {
        let edition, line: Int
        let text: String
        var id: String {
            "\(edition):\(line)"
        }
    }

    /// The edition's lines of verse, with runs joined so a line split at a note reads whole; blank lines left out.
    static func lines(in edition: Edition) -> [String] {
        edition.runs.map(\.text).joined().components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    /// Whether the title or the poets match the search.
    func titleMatches(_ terms: [String]) -> Bool {
        !terms.isEmpty && ([title] + authors).contains { !SearchMatch.ranges(in: $0, terms: terms).isEmpty }
    }

    /// Each line, in every edition, that matches the search.
    func lineMatches(_ terms: [String]) -> [LineMatch] {
        guard !terms.isEmpty else { return [] }
        return editions.indices.flatMap { edition in
            Self.lines(in: editions[edition]).enumerated().compactMap { line, text in
                SearchMatch.ranges(in: text, terms: terms).isEmpty ? nil : LineMatch(edition: edition, line: line, text: text)
            }
        }
    }

    var mentions: [Person] {
        mentionedIDs.compactMap { id in people.first { $0.id == id } }
    }

    @concurrent static func collection() async throws -> [Self] {
        #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--ui-testing"),
               let encoded = ProcessInfo.processInfo.environment["UITEST_POEM"],
               let data = Data(base64Encoded: encoded)
            {
                return try [JSONDecoder().decode(Self.self, from: data)]
            }
        #endif
        let files = Bundle.main.urls(forResourcesWithExtension: "json", subdirectory: nil) ?? []
        return try files.filter { $0.lastPathComponent.hasSuffix(".poem.json") }.map {
            let poem = try JSONDecoder().decode(Self.self, from: Data(contentsOf: $0))
            guard !poem.editions.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
            return poem
        }.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }
}

struct PoemFilters: Equatable {
    struct People: Equatable {
        var selected: Set<String> = []
        var requireAll = false

        func matches(_ people: [Poem.Person]) -> Bool {
            guard !selected.isEmpty else { return true }
            let keys = people.map(\.filterKey)
            return requireAll ? selected.isSubset(of: keys) : !selected.isDisjoint(with: keys)
        }
    }

    var mentions = People()
    var subjects = People()
    var authors: Set<String> = []

    var count: Int { mentions.selected.count + subjects.selected.count + authors.count }

    func matches(_ poem: Poem) -> Bool {
        (authors.isEmpty || !authors.isDisjoint(with: poem.authors.isEmpty ? [""] : poem.authors))
            && mentions.matches(poem.mentions) && subjects.matches(poem.subjects)
    }
}
