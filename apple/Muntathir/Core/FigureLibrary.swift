import Foundation

struct Figure: Decodable, Identifiable, Sendable {
    enum NameKind: String, CaseIterable, Sendable {
        case personal = "name"
        case full = "full_name"
        case surname, kunya, laqab, nisba, nickname, title
    }

    struct Names: Decodable, Sendable {
        private struct NameKey: CodingKey {
            let stringValue: String
            var intValue: Int? {
                nil
            }

            init?(stringValue: String) {
                self.stringValue = stringValue
            }

            init?(intValue _: Int) {
                nil
            }
        }

        private let values: [String: [String]]

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: NameKey.self)
            var decoded: [String: [String]] = [:]
            for key in container.allKeys {
                let nameKey = key.stringValue == "fullName" ? "full_name" : key.stringValue
                if nameKey == "name" || nameKey == "full_name" {
                    decoded[nameKey] = try [container.decode(String.self, forKey: key)]
                } else {
                    decoded[key.stringValue] = try container.decode([String].self, forKey: key)
                }
            }
            values = decoded
        }

        subscript(kind: NameKind) -> [String] {
            values[kind.rawValue] ?? []
        }

        var aliases: [String] {
            values.values.flatMap(\.self)
        }
    }

    let id: String
    let verified: Bool?
    let displayNames: [String: String]
    let names: [String: Names]
    let gender: String?
    let lineageName: [String: String]?
    struct LifeEvent: Decodable, Sendable {
        let dates: [FigureDate]
        let place: [String: String]?
    }

    let birth: LifeEvent
    let death: LifeEvent
    var birthPlace: [String: String]? {
        birth.place
    }

    var deathPlace: [String: String]? {
        death.place
    }

    var birthDates: [FigureDate] {
        birth.dates
    }

    var deathDates: [FigureDate] {
        death.dates
    }

    private enum CodingKeys: CodingKey {
        case id, verified, displayNames, names, gender, lineageName, notes
        case birth, death, birthDates, deathDates, birthPlace, deathPlace
    }

    init(from decoder: Decoder) throws {
        let data = try decoder.container(keyedBy: CodingKeys.self)
        id = try data.decode(String.self, forKey: .id)
        verified = try data.decodeIfPresent(Bool.self, forKey: .verified)
        gender = try data.decodeIfPresent(String.self, forKey: .gender)
        lineageName = try data.decodeIfPresent([String: String].self, forKey: .lineageName)
        displayNames = try data.decode([String: String].self, forKey: .displayNames)
        names = try data.decode([String: Names].self, forKey: .names)
        notes = try data.decodeIfPresent([String: String].self, forKey: .notes)
        // Installed asset packs may still have separate date and place fields.
        func event(_ key: CodingKeys, _ dates: CodingKeys, _ place: CodingKeys) throws -> LifeEvent {
            try data.decodeIfPresent(LifeEvent.self, forKey: key) ?? LifeEvent(
                dates: data.decode([FigureDate].self, forKey: dates),
                place: data.decodeIfPresent([String: String].self, forKey: place)
            )
        }
        birth = try event(.birth, .birthDates, .birthPlace)
        death = try event(.death, .deathDates, .deathPlace)
    }

    let notes: [String: String]?

    /// Estimate at the precision shared by the recorded dates.
    var age: DateComponents? {
        age(on: nil)
    }

    func age(on today: DateComponents?) -> DateComponents? {
        let births = birthDates.filter { $0.status == .accepted }
        let deaths = deathDates.filter { $0.status == .accepted }
        for birth in births.isEmpty ? birthDates : births {
            if id == "muhammad-al-mahdi", birth.calendar == .hijri, let today, let year = today.year {
                return birth.elapsed(until: year, month: today.month, day: today.day)
            }
            for death in deaths.isEmpty ? deathDates : deaths where birth.calendar == death.calendar {
                if let age = birth.elapsed(until: death.signedYear, month: death.month, day: death.day) {
                    return age
                }
            }
        }
        return nil
    }

    func title(_ locale: Locale) -> String {
        Self.localized(displayNames, locale) ?? id
    }

    func names(_ kind: NameKind, locale: Locale) -> [String] {
        Self.languageKeys(names, locale).lazy.map { names[$0]?[kind] ?? [] }
            .first { !$0.isEmpty } ?? []
    }

    static func localized<T>(_ values: [String: T], _ locale: Locale) -> T? {
        languageKeys(values, locale).lazy.compactMap { values[$0] }.first
    }

    private static func languageKeys(_ values: [String: some Any], _ locale: Locale) -> [String] {
        let exact = locale.identifier.replacingOccurrences(of: "_", with: "-")
        let language = locale.language.languageCode?.identifier ?? "en"
        let script = locale.language.script.map { "\(language)-\($0.identifier)" }
        return [exact] + (script.map { [$0] } ?? []) + [language, "en", "ar"] + values.keys.sorted()
    }
}

struct FigureNotes: Decodable, Sendable {
    let values: [String: String]

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let legacy = try? container.decode(String.self) {
            values = ["en": legacy]
        } else {
            values = try container.decode([String: String].self)
        }
    }
}

enum FigureClaimStatus: String, Decodable, Sendable {
    case accepted, disputed, unreviewed
}

struct FigureCitation: Decodable, Sendable {
    let sourceId: String
    let locator: String
    let quote: String?
}

struct FigureDate: Decodable, Hashable, Sendable {
    enum CalendarKind: String, Decodable, Sendable { case gregorian, julian, hijri }
    enum Era: String, Decodable, Sendable { case ce = "CE", bce = "BCE", ah = "AH", bh = "BH" }
    enum Precision: String, Decodable, Sendable { case exact, approximate }

    let year: Int
    let month: Int?
    let day: Int?

    var signedYear: Int {
        era == .bh || era == .bce ? 1 - year : year
    }

    func elapsed(until endYear: Int, month endMonth: Int?, day endDay: Int?) -> DateComponents? {
        let years = endYear - signedYear
        guard years >= 0 else { return nil }
        guard let month, let endMonth else { return DateComponents(year: years) }
        var months = years * 12 + endMonth - month
        if let day, let endDay, endDay < day {
            months -= 1
        }
        guard months >= 0 else { return nil }
        return DateComponents(year: months / 12, month: months % 12)
    }

    let calendar: CalendarKind
    let era: Era
    let precision: Precision
    let original: String
    let status: FigureClaimStatus
    let citations: [FigureCitation]
    let notes: FigureNotes?

    private enum CodingKeys: String, CodingKey {
        case calendar, era, precision, year, month, day, original, status, citations, notes, start
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        calendar = try values.decodeIfPresent(CalendarKind.self, forKey: .calendar) ?? .hijri
        era = try values.decode(Era.self, forKey: .era)
        precision = try values.decode(Precision.self, forKey: .precision)
        // Installed asset packs can outlive the app version that downloaded them.
        let date = try values.contains(.year) ? values : values.nestedContainer(keyedBy: CodingKeys.self, forKey: .start)
        year = try date.decode(Int.self, forKey: .year)
        month = try date.decodeIfPresent(Int.self, forKey: .month)
        day = try date.decodeIfPresent(Int.self, forKey: .day)
        original = try values.decode(String.self, forKey: .original)
        status = try values.decode(FigureClaimStatus.self, forKey: .status)
        citations = try values.decodeIfPresent([FigureCitation].self, forKey: .citations) ?? []
        notes = try values.decodeIfPresent(FigureNotes.self, forKey: .notes)
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.calendar == rhs.calendar && lhs.era == rhs.era && lhs.precision == rhs.precision
            && lhs.year == rhs.year && lhs.month == rhs.month && lhs.day == rhs.day && lhs.original == rhs.original && lhs.status == rhs.status
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(calendar)
        hasher.combine(era)
        hasher.combine(precision)
        hasher.combine(year)
        hasher.combine(month)
        hasher.combine(day)
        hasher.combine(original)
        hasher.combine(status)
    }
}

struct FigureParentage: Decodable, Identifiable, Sendable {
    enum Kind: String, Decodable, Sendable { case biological, adoptive, foster }

    let id: String
    let childId: String
    let fatherId: String?
    let motherId: String?
    let unionId: String?
    let kind: Kind
    let status: FigureClaimStatus
    let citations: [FigureCitation]
    let notes: FigureNotes?

    var parentIDs: [String] {
        [fatherId, motherId].compactMap(\.self)
    }

    var isDefault: Bool {
        kind == .biological && status == .accepted
    }

    func otherParent(of id: String) -> String? {
        fatherId == id ? motherId : fatherId
    }
}

struct FigureUnion: Decodable, Identifiable, Sendable {
    enum Kind: String, Decodable, Sendable { case marriage, reportedPartnership = "reported-partnership" }
    let id: String
    let partnerIds: [String]
    let kind: Kind
    let status: FigureClaimStatus
    let citations: [FigureCitation]
    let notes: FigureNotes?
}

struct FigureLibrary: Sendable {
    enum Failure: Error, Equatable { case unsupportedVersion, invalidRelationships, invalidBrowserGroups }
    enum SiblingDegree: String, CaseIterable, Sendable { case full, half, unknown }

    private struct BrowserGroup: Decodable, Sendable {
        let id: String
        let figureIds: [String]
        var sortByName: Bool?
        var motherOf: [String]?
    }

    struct BrowserSection: Identifiable {
        let id: String
        let figures: [Figure]
        var childByMother: [String: Figure] = [:]
    }

    private struct Source: Decodable, Sendable {
        let id: String
        let title: String
        let author: String?
        let edition: String?
        let url: String?
        let notes: String?
    }

    private struct Dataset: Decodable {
        let schemaVersion: Int
        let people: [Figure]
        let parentages: [FigureParentage]
        let unions: [FigureUnion]
        let sources: [Source]
        let browserGroups: [BrowserGroup]?
    }

    let people: [Figure]
    private let browserGroups: [BrowserGroup]
    let byID: [String: Figure]
    let parents: [String: [FigureParentage]]
    let children: [String: [FigureParentage]]
    let partners: [String: [FigureUnion]]
    let events: [String: [IslamicEvent]]
    private let sources: [Source]
    private let searchTerms: [String: [String]]

    static let bundledEvents = Bundle.main.url(forResource: "events", withExtension: "json")
        .flatMap { try? Data(contentsOf: $0) }
        .flatMap { try? JSONDecoder().decode([IslamicEvent].self, from: $0) } ?? []

    init(data: Data, events: [IslamicEvent] = [], verifiedOnly: Bool = true) throws {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let dataset = try decoder.decode(Dataset.self, from: data)
        guard (1 ... 2).contains(dataset.schemaVersion) else { throw Failure.unsupportedVersion }
        let ids = Set(dataset.people.map(\.id))
        let unionIDs = Set(dataset.unions.map(\.id))
        guard ids.count == dataset.people.count, unionIDs.count == dataset.unions.count,
              Set(dataset.parentages.map(\.id)).count == dataset.parentages.count,
              dataset.parentages.allSatisfy({ ids.contains($0.childId) && !$0.parentIDs.isEmpty
                      && !$0.parentIDs.contains($0.childId) && $0.parentIDs.allSatisfy(ids.contains)
                      && ($0.unionId.map(unionIDs.contains) ?? true) }),
              dataset.unions.allSatisfy({ $0.partnerIds.count == 2 && Set($0.partnerIds).count == 2
                      && $0.partnerIds.allSatisfy(ids.contains) })
        else { throw Failure.invalidRelationships }
        if let groups = dataset.browserGroups {
            let assignedIDs = groups.flatMap(\.figureIds)
            guard Set(groups.map(\.id)).count == groups.count,
                  assignedIDs.count == ids.count, Set(assignedIDs) == ids
            else { throw Failure.invalidBrowserGroups }
            browserGroups = groups
        } else {
            browserGroups = [BrowserGroup(id: "all", figureIds: dataset.people.map(\.id))]
        }
        people = dataset.people.filter { !verifiedOnly || $0.verified == true }
        let publishedIDs = Set(people.map(\.id))
        let unions = dataset.unions.filter { $0.partnerIds.allSatisfy(publishedIDs.contains) }
        let publishedUnionIDs = Set(unions.map(\.id))
        let parentages = dataset.parentages.filter {
            publishedIDs.contains($0.childId) && $0.parentIDs.allSatisfy(publishedIDs.contains)
                && ($0.unionId.map(publishedUnionIDs.contains) ?? true)
        }
        byID = Dictionary(uniqueKeysWithValues: people.map { ($0.id, $0) })
        parents = Dictionary(grouping: parentages, by: \.childId)
        children = Dictionary(grouping: parentages.flatMap { claim in
            claim.parentIDs.map { ($0, claim) }
        }, by: \.0).mapValues { $0.map(\.1) }
        partners = Dictionary(grouping: unions.flatMap { union in
            union.partnerIds.map { ($0, union) }
        }, by: \.0).mapValues { $0.map(\.1) }
        self.events = Dictionary(grouping: events.sorted {
            ($0.month, $0.day, $0.id) < ($1.month, $1.day, $1.id)
        }.flatMap { event in
            event.figureIDs.filter(publishedIDs.contains).map { ($0, event) }
        }, by: \.0).mapValues { $0.map(\.1) }
        let citations = people.flatMap { ($0.birthDates + $0.deathDates).flatMap(\.citations) }
            + parentages.flatMap(\.citations) + unions.flatMap(\.citations)
        let sourceIDs = Set(citations.map(\.sourceId))
        guard sourceIDs.isSubset(of: Set(dataset.sources.map(\.id))) else { throw Failure.invalidRelationships }
        sources = dataset.sources.filter { sourceIDs.contains($0.id) }
        searchTerms = people.reduce(into: [:]) { terms, figure in
            terms[figure.id] = Array(figure.displayNames.values) + figure.names.values.flatMap(\.aliases)
        }
    }

    func browserSections(matching query: String, locale: Locale) -> [BrowserSection] {
        let matches = Set(search(query, locale: locale).map(\.id))
        return browserGroups.compactMap { group in
            var figures = group.figureIds.filter(matches.contains).compactMap { byID[$0] }
            guard !figures.isEmpty else { return nil }
            if group.sortByName == true {
                figures.sort { $0.title(locale).compare($1.title(locale), locale: locale) == .orderedAscending }
            }
            var section = BrowserSection(id: group.id, figures: figures)
            for childID in group.motherOf ?? [] {
                for claim in parents[childID, default: []] where claim.isDefault {
                    if let mother = claim.motherId {
                        section.childByMother[mother] = byID[childID]
                    }
                }
            }
            return section
        }
    }

    func search(_ query: String, locale: Locale) -> [Figure] {
        let query = QuranSearchText.searchQuery(query)
        guard !query.isEmpty else { return people }
        return people.filter { person in
            searchTerms[person.id, default: []].contains {
                $0.range(of: query, options: [.caseInsensitive, .diacriticInsensitive], locale: locale) != nil
            }
        }
    }

    func lineage(of id: String, locale: Locale) -> String? {
        guard var person = byID[id], person.gender != nil else { return nil }
        let language = locale.language.languageCode?.identifier ?? "en"
        let arabic = ["ar", "fa", "ur"].contains(language)
        let tag = arabic ? "ar" : "en"
        func name(_ figure: Figure) -> String? {
            figure.lineageName?[tag] ?? figure.names[tag]?[.personal].first
        }
        guard var result = name(person) else { return nil }
        // A kunya takes the nominative only at the head of the chain.
        if result.hasPrefix("أبي ") {
            result = "أبو " + result.dropFirst(4)
        }
        if result.hasPrefix("Abi ") {
            result = "Abu " + result.dropFirst(4)
        }
        var seen: Set<String> = [id]
        while true {
            let fathers = Set(parents[person.id, default: []].filter(\.isDefault).compactMap(\.fatherId))
            guard fathers.count == 1, let next = fathers.first, !seen.contains(next),
                  let father = byID[next], let fatherName = name(father) else { break }
            let female = person.gender == "female"
            let connector = if arabic {
                female ? "بنت" : "بن"
            } else {
                if ["ms", "id"].contains(language) {
                    female ? "binti" : "bin"
                } else {
                    female ? "bint" : "ibn"
                }
            }
            result += " \(connector) \(fatherName)"
            seen.insert(next)
            person = father
        }
        return seen.count > 1 ? result : nil
    }

    struct Ancestor: Identifiable {
        let person: Figure
        let isMother: Bool
        let column: Int
        let childColumn: Int
        var id: String {
            person.id
        }
    }

    /// The first parent continues the child's column. Reserve the entire subtree
    /// before placing the other parent, so neighboring branches cannot cross.
    func ancestors(of id: String) -> [[Ancestor]] {
        var seen: Set<String> = [id]
        var rows: [[Ancestor]] = []
        var lastColumn = 0
        func visit(_ child: String, column: Int, depth: Int) {
            var first = true
            for claim in parents[child, default: []] where claim.isDefault {
                for parent in claim.parentIDs {
                    guard let person = byID[parent], seen.insert(parent).inserted else { continue }
                    if depth == rows.count {
                        rows.append([])
                    }
                    // A leaf can sit beside its partner even if the next row is wider.
                    let continues = parents[parent, default: []].contains(where: \.isDefault)
                    let occupied = continues ? lastColumn : (rows[depth].last?.column ?? column)
                    let position = first ? column : occupied + 1
                    lastColumn = max(lastColumn, position)
                    first = false
                    rows[depth].append(Ancestor(person: person, isMother: parent == claim.motherId,
                                                column: position, childColumn: column))
                    visit(parent, column: position, depth: depth + 1)
                }
            }
        }
        visit(id, column: 0, depth: 0)
        return rows
    }

    func siblings(of id: String, account: FigureParentage?) -> [SiblingDegree: [Figure]] {
        guard let account else { return [:] }
        let candidateIDs = Set(account.parentIDs.flatMap { parent in
            children[parent, default: []].filter(\.isDefault).map(\.childId)
        }).subtracting([id])
        var result: [SiblingDegree: [Figure]] = [:]
        for candidate in people where candidateIDs.contains(candidate.id) {
            let claims = parents[candidate.id, default: []].filter(\.isDefault)
            guard claims.count == 1, let other = claims.first else { continue }
            let shared = Set(account.parentIDs).intersection(other.parentIDs)
            guard !shared.isEmpty else { continue }
            let degree: SiblingDegree = shared.count == 2 ? .full
                : (account.parentIDs.count == 2 && other.parentIDs.count == 2 ? .half : .unknown)
            result[degree, default: []].append(candidate)
        }
        return result
    }

    func childGroups(of id: String, choices: [String: String] = [:]) -> [[FigureParentage]] {
        let claims = children[id, default: []].filter { claim in
            guard claim.isDefault else { return false }
            let accounts = parents[claim.childId, default: []].filter(\.isDefault)
            return accounts.count == 1 || choices[claim.childId] == claim.id
        }
        var groups: [[FigureParentage]] = []
        for claim in claims {
            if let index = groups.firstIndex(where: { $0.first?.otherParent(of: id) == claim.otherParent(of: id) }) {
                groups[index].append(claim)
            } else {
                groups.append([claim])
            }
        }
        return groups
    }
}

/// The figures every screen shares, from the essential `figures` asset pack (see `AssetPackUpdates.figures`).
actor FigureStore {
    static let shared = FigureStore()

    func load() async -> Result<FigureLibrary, any Error> {
        #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--ui-testing"),
               let fixture = ProcessInfo.processInfo.environment["UITEST_FIGURES"],
               let data = Data(base64Encoded: fixture)
            {
                return Result { try FigureLibrary(data: data, events: FigureLibrary.bundledEvents) }
            }
        #endif
        let library = await Self.packLibrary()
        guard !Task.isCancelled else { return .failure(CancellationError()) }
        guard let library else { return .failure(CocoaError(.fileNoSuchFile)) }
        return .success(library)
    }

    /// Waits out the first check, which a launch refresh may already be running.
    @MainActor private static func packLibrary() async -> FigureLibrary? {
        let assets = AssetPackUpdates.shared.figures
        while assets.state == .checking, !Task.isCancelled {
            await assets.refresh()
            if assets.state == .checking {
                try? await Task.sleep(for: .milliseconds(20))
            }
        }
        return await assets.reader.library
    }
}
