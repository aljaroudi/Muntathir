import Foundation

struct Poem: Decodable, Identifiable {
    struct Person: Decodable, Identifiable {
        let id: String
        let name: String?
        let figureID: String?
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
    }

    struct Edition: Decodable {
        let language, translator, source: String
        let runs: [Run]
        let notes: [String: Note]

        func notes(for run: Run) -> [Note] {
            (run.noteIDs ?? []).compactMap { notes[$0] }
        }
    }

    let id, title: String
    let authors: [String]
    let people: [Person]

    /// The Figure a person note is about, if it links one.
    func figureID(of note: Note) -> String? {
        guard let id = note.personID else { return nil }
        return people.first { $0.id == id }?.figureID
    }

    let editions: [Edition]

    var mentions: [Person] {
        var seen: Set<String> = []
        return editions.flatMap { edition in
            edition.runs.flatMap { run in
                edition.notes(for: run).compactMap { note -> Person? in
                    guard note.kind == .person, let id = note.personID, seen.insert(id).inserted else { return nil }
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
