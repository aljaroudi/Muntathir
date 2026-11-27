import Foundation

struct Poem: Decodable, Identifiable {
    struct Person: Decodable, Identifiable {
        let id: String
        let name: String?
        let figureID: String?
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
        let personID: String?
    }

    struct Run: Decodable {
        let text: String
        let noteIDs: [String]?
        /// The person whose voice (لسان الحال) this run is in. Speaker parts cover whole lines.
        let speakerID: String?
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
    let authors: [String]
    let reciters: [Reciter]?
    let people: [Person]

    /// The Figure a person note is about, if it links one.
    func figureID(of note: Note) -> String? {
        guard let id = note.personID else { return nil }
        return people.first { $0.id == id }?.figureID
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

    /// People named in person notes or speaking a part of the poem, in reading order.
    var mentions: [Person] {
        var seen: Set<String> = []
        return editions.flatMap { edition in
            edition.runs.flatMap { run in
                let named = edition.notes(for: run).filter { $0.kind == .person }.compactMap(\.personID)
                return ([run.speakerID].compactMap(\.self) + named).compactMap { id -> Person? in
                    guard seen.insert(id).inserted else { return nil }
                    return people.first { $0.id == id }
                }
            }
        }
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
