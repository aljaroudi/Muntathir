import SwiftUI

struct LiteratureView: View {
    @State private var poems: [Poem]?
    @State private var category = Poem.Category.ritha
    @State private var filters = PoemFilters()
    @State private var filtering = false
    @State private var failed = false
    @State private var query = ""
    /// Matches for `query`, found once per search instead of on every render.
    @State private var matches = Matches()
    @AppStorage("showArabicDiacritics") private var showMarks = true
    @Environment(\.locale) private var locale

    private nonisolated struct Matches: Sendable {
        /// The search these matches answer; nil until the first search finishes.
        var query: String?
        var terms: [String] = []
        var titles: Set<String> = []
        var lines: [String: [Poem.LineMatch]] = [:]
        var results: [Poem] = []

        /// Searches off the main actor; returns nil if cancelled part-way.
        @concurrent static func find(_ query: String, in poems: [Poem]) async -> Matches? {
            var found = Matches(query: query, terms: QuranSearchText.queryTerms(query))
            for poem in poems {
                if Task.isCancelled {
                    return nil
                }
                if poem.titleMatches(found.terms) {
                    found.titles.insert(poem.id)
                }
                let lines = poem.lineMatches(found.terms)
                if !lines.isEmpty {
                    found.lines[poem.id] = lines
                }
            }
            found.results = poems.filter(found.shows)
            return found
        }

        func shows(_ poem: Poem) -> Bool {
            terms.isEmpty || titles.contains(poem.id) || lines[poem.id] != nil
        }
    }

    private struct Filter: Equatable {
        let query: String
        let loaded: Bool
    }

    var body: some View {
        Group {
            if let poems, !poems.isEmpty, !failed {
                AdaptiveSplit(restorationKey: "literature", defaultSelection: poems.first(where: { $0.category == category && filters.matches($0) }).map { .poem($0.id) }) { selection in
                    list(poems, selection: selection)
                        // On the list itself, so the split's list column has a title.
                        .navigationTitle("Literature")
                }
            } else {
                // Placeholders get the stack and title the split would otherwise give them.
                Group {
                    if failed {
                        ContentUnavailableView("Literature unavailable", systemImage: "exclamationmark.triangle")
                    } else if poems != nil {
                        ContentUnavailableView("No poems yet", systemImage: "text.book.closed")
                    } else {
                        ProgressView()
                    }
                }
                .navigationTitle("Literature")
                .splitFallbackStack()
            }
        }
        .task(id: Filter(query: query, loaded: poems != nil)) { await refreshMatches() }
        .task {
            // Runs again whenever the list reappears; the bundled poems don't change.
            guard poems == nil else { return }
            do { poems = try await Poem.collection() }
            catch { failed = true }
        }
    }

    private func list(_ poems: [Poem], selection: Binding<FigureRoute?>) -> some View {
        let groups = Poem.byAuthor(matches.results.filter { $0.category == category && filters.matches($0) })
        return AdaptiveList(selection: selection) {
            Picker("Category", selection: $category) {
                Text("Elegies").tag(Poem.Category.ritha)
                Text("Praise").tag(Poem.Category.madh)
            }
            .pickerStyle(.segmented)
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)

            // Wait for the search to catch up with the field, so typing never flashes "no results".
            if groups.isEmpty, matches.query == query {
                if query.isEmpty {
                    ContentUnavailableView("No results", systemImage: "line.3.horizontal.decrease")
                } else {
                    ContentUnavailableView.search(text: query)
                }
            }
            ForEach(groups, id: \.byline) { group in
                Section {
                    ForEach(group.poems) { poem in
                        row(poem)
                    }
                } header: {
                    group.byline.isEmpty ? Text("Unknown poet") : Text(verbatim: group.byline)
                }
            }
        }
        .toolbar {
            Button {
                filtering = true
            } label: {
                Label("Filters", systemImage: filters.count == 0 ? "line.3.horizontal.decrease" : "line.3.horizontal.decrease.circle.fill")
            }
            .badge(filters.count)
            .accessibilityIdentifier("poem-filters")
        }
        .sheet(isPresented: $filtering) {
            PoemFilterSheet(poems: poems, filters: $filters)
        }
        .searchable(text: $query, placement: .alwaysVisible, prompt: "Search literature")
    }

    /// A poem's title, unless only its lines match, followed by its matching lines.
    @ViewBuilder private func row(_ poem: Poem) -> some View {
        if matches.terms.isEmpty || matches.titles.contains(poem.id) {
            AdaptiveLink(route: .poem(poem.id)) { Text(verbatim: poem.title) }
        }
        ForEach(matches.lines[poem.id] ?? []) { match in
            let language = poem.editions[match.edition].language
            AdaptiveLink(route: .poemLine(id: poem.id, edition: match.edition, line: match.line)) {
                VStack(alignment: .leading) {
                    Text(verbatim: poem.title + " · " + (locale.localizedString(forIdentifier: language) ?? language))
                    let text = showMarks ? match.text : ArabicDisplay.plain(match.text)
                    SearchMatchText(SearchMatch.preview(HadithText.highlighted(text, terms: matches.terms), compact: true))
                }
            }
        }
    }

    /// Clearing the field answers at once; typing waits for a pause, and the previous results stay up meanwhile.
    private func refreshMatches() async {
        guard let poems else { return }
        let search = query
        if !search.isEmpty {
            do { try await Task.sleep(for: .milliseconds(150)) } catch { return }
        }
        // A newer search may have started (and even finished) while this one ran.
        if let found = await Matches.find(search, in: poems), !Task.isCancelled {
            matches = found
        }
    }
}

private struct PoemFilterSheet: View {
    let poems: [Poem]
    @Binding var filters: PoemFilters
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var figures: FigureLibrary?

    var body: some View {
        NavigationStack {
            List {
                peopleSection("People mentioned", people: poems.flatMap(\.mentions), group: $filters.mentions)
                peopleSection("Main subjects", people: poems.flatMap(\.subjects), group: $filters.subjects)
                NavigationLink {
                    PoemChoices(title: "Poets", names: poets, selected: $filters.authors)
                } label: {
                    Text("Poets").badge(filters.authors.count)
                }
            }
            .navigationTitle("Filters")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Reset") { filters = PoemFilters() }.disabled(filters.count == 0)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .task { figures = try? await FigureStore.shared.load().get() }
    }

    private var poets: [String: String] {
        var names = Dictionary(uniqueKeysWithValues: Set(poems.flatMap(\.authors)).map { ($0, $0) })
        if poems.contains(where: \.authors.isEmpty) {
            names[""] = String(localized: "Unknown poet", locale: locale)
        }
        return names
    }

    private func peopleSection(_ title: LocalizedStringKey, people: [Poem.Person], group: Binding<PoemFilters.People>) -> some View {
        let names = Dictionary(people.map { person in
            let title = person.figureID.flatMap { figures?.byID[$0]?.title(locale) }
            return (person.filterKey, title ?? person.name ?? person.id)
        }, uniquingKeysWith: { first, _ in first })
        return NavigationLink {
            PoemChoices(title: title, names: names, selected: group.selected, requireAll: group.requireAll)
        } label: {
            Text(title).badge(group.wrappedValue.selected.count)
        }
    }
}

private struct PoemChoices: View {
    let title: LocalizedStringKey
    let names: [String: String]
    @Binding var selected: Set<String>
    var requireAll: Binding<Bool>?
    @State private var query = ""

    var body: some View {
        let terms = QuranSearchText.queryTerms(query)
        let options = names.filter { terms.isEmpty || !SearchMatch.ranges(in: $0.value, terms: terms).isEmpty }
            .sorted { $0.value.localizedStandardCompare($1.value) == .orderedAscending }
        VStack(spacing: 0) {
            if let requireAll, selected.count > 1 {
                Picker(title, selection: requireAll) {
                    Text("Any of").tag(false)
                    Text("All of").tag(true)
                }
                .pickerStyle(.segmented)
                .padding()
            }
            List(selection: $selected) {
                ForEach(options, id: \.key) { item in
                    Text(verbatim: item.value).tag(item.key)
                }
            }
            #if os(iOS)
            .environment(\.editMode, .constant(.active))
            #endif
            .overlay {
                if options.isEmpty { ContentUnavailableView.search(text: query) }
            }
        }
        .navigationTitle(title)
        .searchable(text: $query)
    }
}

struct PoemDestination: View {
    let id: String
    /// The edition to open in: the one a search match was found in.
    var edition = 0
    @State private var poem: Poem?
    @State private var failed = false

    var body: some View {
        Group {
            if let poem {
                PoemReader(poem: poem, edition: edition)
                    // A fresh reader per edition, so moving between matches in one poem switches its translation.
                    .id(edition)
            } else if failed {
                ContentUnavailableView("Literature unavailable", systemImage: "exclamationmark.triangle")
            } else {
                ProgressView()
            }
        }
        .task(id: id) {
            // Runs again whenever the poem reappears, as after a figure's profile.
            guard poem?.id != id else { return }
            poem = try? await Poem.collection().first { $0.id == id }
            failed = poem == nil
        }
    }
}

struct PoemReader: View {
    let poem: Poem
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var textSizePresented = false
    @State private var language: Int
    private struct Selection: Identifiable {
        let stanza: Int
        let id: Int
        var anchor: CGRect?
        var width: CGFloat = 300
    }

    @State private var selected: Selection?
    @State private var sheetNote: Selection?
    @Environment(\.dynamicTypeSize) private var noteTypeSize
    @State private var figures: FigureLibrary?
    @State private var profile: String?
    @AppStorage("showArabicDiacritics") private var showMarks = true
    @Environment(\.locale) private var locale
    @Environment(\.layoutDirection) private var layoutDirection

    init(poem: Poem, edition: Int = 0) {
        self.poem = poem
        _language = State(initialValue: poem.editions.indices.contains(edition) ? edition : 0)
    }

    private var edition: Poem.Edition {
        poem.editions[language]
    }

    private var verseAlignment: Alignment {
        let rightToLeft = Locale.Language(identifier: edition.language).characterDirection == .rightToLeft
        return rightToLeft == (layoutDirection == .rightToLeft) ? .leading : .trailing
    }

    /// Room for the rule beside a speaker's lines.
    private func speakerInset(_ speaker: String?) -> CGFloat {
        speaker == nil ? 0 : 12
    }

    private var arabic: Bool {
        Locale.Language(identifier: edition.language).languageCode?.identifier == "ar"
    }

    #if !os(iOS)
        /// Keep pointer movement out of the reader's rendering state.
        private final class Pointer {
            var location: CGPoint?
        }

        @State private var pointer = Pointer()
        @State private var columnWidth: CGFloat?
        @AppStorage("readingSizePercent") private var percent = 100
        @ScaledMetric(relativeTo: .title2) private var arabicSize = 28

        /// Stretches each Arabic line with tatweel to the poem's widest line, as `readingText(arabic:hadith:)` sets it.
        private func justified(_ text: AttributedString, lines: [(text: String, inset: CGFloat)], inset: CGFloat) -> AttributedString {
            let size = arabicSize * CGFloat(min(160, max(80, percent))) / 100
            guard arabic, let columnWidth, let font = PlatformFont(name: "ScheherazadeNew-Regular", size: size) else { return text }
            let measure: (String) -> CGFloat = { NSAttributedString(string: $0, attributes: [.font: font]).size().width }
            let tiers = KashidaTiers.tiers(for: lines, width: columnWidth - 1, size: size, measure: measure)
            var result = text
            for insertion in Kashida.justify(String(text.characters), tiers: tiers, inset: inset, measure: measure).reversed() {
                let index = result.unicodeScalars.index(result.startIndex, offsetBy: insertion.offset)
                // The tatweel takes the attributes of the letter before it, so note links span the stretched word.
                result.unicodeScalars.insert(contentsOf: repeatElement(Kashida.tatweel, count: insertion.count), at: index)
            }
            return result
        }
    #endif

    private func wording(_ run: Poem.Run) -> String {
        showMarks ? run.text : ArabicDisplay.plain(run.text)
    }

    private struct Fragment {
        let index: Int
        let text: String
    }

    /// A paragraph of the poem, in one voice: the poet's, or a speaker's (لسان الحال).
    private struct Stanza {
        var speakerID: String?
        /// Whom the speaker addresses in this paragraph, if anyone.
        var addresseeID: String?
        var fragments: [Fragment] = []

        var isBlank: Bool {
            fragments.allSatisfy { $0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        }
    }

    private var stanzas: [Stanza] {
        var result = [Stanza()]
        for (index, run) in edition.runs.enumerated() {
            for (part, text) in wording(run).components(separatedBy: "\n\n").enumerated() {
                if part > 0 {
                    result.append(Stanza(speakerID: run.speakerID, addresseeID: run.addresseeID))
                }
                // A new voice, or the same voice turning to someone else, starts a new paragraph.
                // Line breaks between voices stay with the one before.
                let last = result[result.count - 1]
                if (run.speakerID, run.addresseeID) != (last.speakerID, last.addresseeID),
                   !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                {
                    if last.isBlank {
                        result[result.count - 1].speakerID = run.speakerID
                        result[result.count - 1].addresseeID = run.addresseeID
                    } else {
                        result.append(Stanza(speakerID: run.speakerID, addresseeID: run.addresseeID))
                    }
                }
                result[result.count - 1].fragments.append(Fragment(index: index, text: text))
            }
        }
        return result
    }

    private func verse(_ fragments: [Fragment]) -> AttributedString {
        var verse = AttributedString()
        for (position, fragment) in fragments.enumerated() {
            let index = fragment.index
            let run = edition.runs[index]
            var text = Substring(fragment.text)
            // Paragraphs split at a change of voice; drop the line break left at either edge.
            if position == 0 {
                text = text.drop { $0.isNewline }
            }
            if position == fragments.count - 1 {
                while text.last?.isNewline == true {
                    text = text.dropLast()
                }
            }
            var part = AttributedString(text)
            if let first = edition.notes(for: run).first {
                part.link = URL(string: "poem-note:///\(index)")
                part.underlineStyle = .single
                part.foregroundColor = NoteInk.color(for: first, in: poem)
            }
            verse += part
        }
        return verse
    }

    var body: some View {
        List {
            Section {
                (poem.byline.isEmpty ? Text("Unknown poet") : Text(verbatim: poem.byline))
                    .font(.subheadline).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: verseAlignment)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                if let description = edition.description {
                    Text(verbatim: description)
                        .font(.callout).foregroundStyle(.secondary)
                        .multilineTextAlignment(verseAlignment == .leading ? .leading : .trailing)
                        .frame(maxWidth: .infinity, alignment: verseAlignment)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
                let paragraphs = stanzas
                let verses = paragraphs.map { verse($0.fragments) }
                // Every line of the poem, so each stanza stretches to the same width.
                let lines = paragraphs.indices.flatMap { stanza in
                    String(verses[stanza].characters).components(separatedBy: "\n").map { line in
                        (text: line, inset: speakerInset(paragraphs[stanza].speakerID))
                    }
                }
                ForEach(paragraphs.indices, id: \.self) { stanza in
                    let text = verses[stanza]
                    let speaker = paragraphs[stanza].speakerID
                    let addressee = paragraphs[stanza].addresseeID
                    let inset = speakerInset(speaker)
                    let opensPart = speaker != nil && (stanza == 0
                        || (paragraphs[stanza - 1].speakerID, paragraphs[stanza - 1].addresseeID) != (speaker, addressee))
                    VStack(alignment: verseAlignment.horizontal, spacing: 4) {
                        if opensPart, let person = poem.people.first(where: { $0.id == speaker }) {
                            speakerCaption(person, addressing: poem.people.first { $0.id == addressee })
                        }
                        Group {
                            #if os(iOS)
                                PoemPassage(text: text, language: edition.language, lines: lines, inset: inset) { index, anchor, space in
                                    presentNote(index, stanza: stanza, anchor: anchor, space: space)
                                }
                            #else
                                Text(justified(text, lines: lines, inset: inset))
                                    .readingText(arabic: arabic, hadith: true)
                                    .multilineTextAlignment(verseAlignment == .leading ? .leading : .trailing)
                                    .frame(maxWidth: .infinity, alignment: verseAlignment)
                                    .onGeometryChange(for: CGFloat.self) { $0.size.width + inset } action: { columnWidth = $0 }
                                    .onContinuousHover { phase in
                                        switch phase {
                                        case let .active(point): pointer.location = point
                                        case .ended: pointer.location = nil
                                        }
                                    }
                                    .environment(\.openURL, OpenURLAction { url in
                                        guard let index = Int(url.lastPathComponent) else { return .discarded }
                                        if let point = pointer.location, let window = NSApp.keyWindow {
                                            let frame = window.contentLayoutRect
                                            let y = window.mouseLocationOutsideOfEventStream.y
                                            let space = CGSize(width: frame.width, height: max(y - frame.minY, frame.maxY - y))
                                            let anchor = CGRect(origin: point, size: .zero).insetBy(dx: -1, dy: -12)
                                            presentNote(index, stanza: stanza, anchor: anchor, space: space)
                                        } else {
                                            sheetNote = Selection(stanza: stanza, id: index)
                                        }
                                        return .handled
                                    })
                            #endif
                        }
                        .popover(item: Binding(get: {
                            selected?.stanza == stanza ? selected : nil
                        }, set: { value in
                            if selected?.stanza == stanza {
                                selected = value
                            }
                        }), attachmentAnchor: selected?.anchor.map { .rect(.rect($0)) } ?? .rect(.bounds)) { selection in
                            notes(at: selection.id)
                                .frame(width: selection.width)
                                .fixedSize(horizontal: false, vertical: true)
                                .presentationCompactAdaptation(.popover)
                        }
                        .padding(verseAlignment == .leading ? .leading : .trailing, inset)
                        .overlay(alignment: verseAlignment) {
                            if let speaker {
                                // A quiet rule on the side the verse starts from marks the speaker's lines.
                                Rectangle().fill(speakerInk(speaker).opacity(0.5)).frame(width: 2)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: verseAlignment)
                }
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }

            if !poem.mentions.isEmpty {
                Section("People mentioned") {
                    ForEach(poem.mentions) { person in personView(person) }
                }
            }
            if !poem.subjects.isEmpty {
                Section("About") {
                    ForEach(poem.subjects) { person in personView(person, identifier: "poem-subject-") }
                }
            }
            if let reciters = poem.reciters, !reciters.isEmpty {
                Section("Reciters") {
                    ForEach(reciters, id: \.self) { reciter in
                        if let url = reciter.url {
                            Link(destination: url) {
                                Label { Text(verbatim: reciter.name) } icon: { Image(systemName: "play.circle") }
                            }
                        } else {
                            Text(verbatim: reciter.name)
                        }
                    }
                }
            }
            if !edition.translator.isEmpty || !edition.source.isEmpty {
                Section {
                    if !edition.translator.isEmpty {
                        Text(verbatim: edition.translator)
                    }
//                    if !edition.source.isEmpty {
//                        Text(verbatim: edition.source)
//                    }
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
        }
        .readingListColumn()
        .readingBackground()
        .navigationTitle(poem.title)
        .task { figures = try? await FigureStore.shared.load().get() }
        .toolbar {
            ToolbarItemGroup(placement: .trailingBar) {
                if poem.editions.count > 1 {
                    Picker("Translation", selection: $language) {
                        ForEach(poem.editions.indices, id: \.self) { index in
                            let code = poem.editions[index].language
                            Text(verbatim: locale.localizedString(forIdentifier: code) ?? code).tag(index)
                        }
                    }
                    .pickerStyle(.menu)
                    .accessibilityIdentifier("poem-edition")
                }
                Menu {
                    ReadingSizeMenu(isPresented: $textSizePresented)
                    ArabicDiacriticsToggle()
                } label: {
                    Label("Reading options", systemImage: "textformat")
                }
                .accessibilityIdentifier("reading-options")
                .readingSizePresentation(isPresented: $textSizePresented, compact: sizeClass != .regular)
            }
        }
        .sheet(item: $sheetNote) { selection in
            #if os(macOS)
                VStack {
                    ScrollView { notes(at: selection.id) }
                    Button("Done") { sheetNote = nil }.keyboardShortcut(.cancelAction)
                }.padding().frame(width: 360, height: 320)
            #else
                ScrollView { notes(at: selection.id) }
                    .accessibilityIdentifier("poem-note-sheet")
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            #endif
        }
        .navigationDestination(item: $profile) { FigureDestination(id: $0) }
    }

    private func presentNote(_ index: Int, stanza: Int, anchor: CGRect, space: CGSize) {
        let width = min(300, max(1, space.width - 48))
        let selection = Selection(stanza: stanza, id: index, anchor: anchor, width: width)
        let content = notes(at: index)
            .environment(\.dynamicTypeSize, noteTypeSize)
            .environment(\.layoutDirection, layoutDirection)
            .frame(width: width)
        #if os(iOS)
            let height = UIHostingController(rootView: content)
                .sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude)).height
        #else
            let height = NSHostingView(rootView: content).fittingSize.height
        #endif
        // Allow room for the popover arrow and the window edge.
        if height + 36 <= space.height {
            selected = selection
        } else {
            sheetNote = selection
        }
    }

    private func notes(at index: Int) -> some View {
        let run = edition.runs[index]
        return VStack(alignment: .leading, spacing: 12) {
            ForEach(run.noteIDs ?? [], id: \.self) { id in
                if let note = edition.notes[id] {
                    VStack(alignment: .leading, spacing: 4) {
                        if !note.body.isEmpty {
                            Text(verbatim: note.body)
                        }
                        ForEach(poem.people(in: note)) { person in
                            personView(person, inNote: true)
                        }
                    }
                }
            }
        }.frame(maxWidth: .infinity, alignment: .leading).padding()
    }

    private func speakerInk(_ personID: String) -> Color {
        poem.people.first { $0.id == personID }?.figureID == "husayn-ibn-ali" ? NoteInk.husayn : NoteInk.person
    }

    private func name(of person: Poem.Person) -> String {
        person.figureID.map { figures?.byID[$0]?.title(locale) ?? $0 } ?? person.name ?? person.id
    }

    /// A person's name, linking to their Figure profile when they have one.
    private func linkedName(of person: Poem.Person) -> AttributedString {
        var name = AttributedString(name(of: person))
        if let id = person.figureID {
            name.link = URL(string: "poem-figure:///" + id)
        }
        return name
    }

    /// «لسان حال … مخاطبًا …» above a part of the poem spoken in someone's voice, to someone if the part says.
    @ViewBuilder private func speakerCaption(_ person: Poem.Person, addressing addressee: Poem.Person?) -> some View {
        let ink = speakerInk(person.id)
        if let addressee {
            Text(AttributedString(localized: "In the voice of \(linkedName(of: person)), addressing \(linkedName(of: addressee))"))
                .font(.caption.weight(.medium)).foregroundStyle(ink).tint(ink)
                .environment(\.openURL, OpenURLAction { url in
                    guard url.scheme == "poem-figure" else { return .systemAction }
                    profile = url.lastPathComponent
                    return .handled
                })
                .accessibilityIdentifier("poem-speaker-" + (person.figureID ?? person.id))
        } else {
            plainSpeakerCaption(person, ink: ink)
        }
    }

    @ViewBuilder private func plainSpeakerCaption(_ person: Poem.Person, ink: Color) -> some View {
        let caption = Text("In the voice of \(name(of: person))").font(.caption.weight(.medium)).foregroundStyle(ink)
        if let id = person.figureID {
            Button { profile = id } label: { caption }
                .buttonStyle(.plain)
                .accessibilityIdentifier("poem-speaker-" + id)
        } else {
            caption
        }
    }

    @ViewBuilder private func personView(_ person: Poem.Person, inNote: Bool = false, identifier: String = "poem-mentioned-") -> some View {
        if let id = person.figureID {
            let title = figures?.byID[id]?.title(locale) ?? id
            if !inNote {
                NavigationLink(value: FigureRoute.profile(id)) { Text(verbatim: title) }
                    .accessibilityIdentifier(identifier + id)
            } else {
                Button(title) {
                    selected = nil
                    sheetNote = nil
                    profile = id
                }
                .accessibilityIdentifier("poem-figure-" + id)
            }
        } else {
            Text(verbatim: person.name ?? person.id)
        }
    }
}

/// Note text colors: low-chroma inks close to the text color, so a noted phrase never reads as a highlight.
/// Notes about Imam al-Husayn are red. The literature editor uses the same values.
private enum NoteInk {
    static let person = ink(light: 0x1F4E79, dark: 0xA9C8EA)
    static let meaning = ink(light: 0x6B4E16, dark: 0xE6CC94)
    static let general = ink(light: 0x4B5563, dark: 0xBAC2CC)
    static let husayn = ink(light: 0xB3261E, dark: 0xF28B82)

    static func color(for note: Poem.Note, in poem: Poem) -> Color {
        if poem.figureIDs(of: note).contains("husayn-ibn-ali") {
            return husayn
        }
        switch note.kind {
        case .person: return person
        case .meaning: return meaning
        case .general: return general
        }
    }

    /// Built once so unchanged attributed text compares equal across view updates.
    private static func ink(light: UInt32, dark: UInt32) -> Color {
        func rgb(_ value: UInt32) -> PlatformColor {
            PlatformColor(red: CGFloat(value >> 16 & 0xFF) / 255, green: CGFloat(value >> 8 & 0xFF) / 255,
                          blue: CGFloat(value & 0xFF) / 255, alpha: 1)
        }
        #if os(macOS)
            return Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? rgb(dark) : rgb(light) })
        #else
            return Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? rgb(dark) : rgb(light) })
        #endif
    }
}

/// Every stanza of a poem shares its tiers; work them out once per width and text size.
@MainActor private enum KashidaTiers {
    private static var last: (key: String, tiers: [CGFloat])?

    static func tiers(for lines: [(text: String, inset: CGFloat)], width: CGFloat, size: CGFloat, measure: (String) -> CGFloat) -> [CGFloat] {
        let key = "\(width) \(size) " + lines.map { "\($0.inset) \($0.text)" }.joined(separator: "\n")
        if let last, last.key == key {
            return last.tiers
        }
        let tiers = Kashida.tiers(for: lines, width: width, measure: measure)
        last = (key, tiers)
        return tiers
    }
}

#if os(iOS)
    private extension NSAttributedString.Key {
        /// Marks tatweels added to justify a line, so copying leaves them out.
        static let kashida = NSAttributedString.Key("MuntathirKashida")
    }

    private struct PoemPassage: UIViewRepresentable {
        let text: AttributedString
        let language: String
        /// Every line of the poem; the widest that fits sets the width each line stretches to.
        let lines: [(text: String, inset: CGFloat)]
        /// How far a speaker's rule indents this passage from the column's edge.
        let inset: CGFloat
        let select: (Int, CGRect, CGSize) -> Void
        @AppStorage("readingSizePercent") private var percent = 100
        @ScaledMetric(relativeTo: .body) private var bodySize = 17
        @ScaledMetric(relativeTo: .title2) private var arabicSize = 28

        func makeUIView(context: Context) -> UITextView {
            let view = PoemTextView()
            view.isEditable = false
            view.isScrollEnabled = false
            view.backgroundColor = .clear
            view.textContainerInset = .zero
            view.textContainer.lineFragmentPadding = 0
            view.linkTextAttributes = [:]
            view.delegate = context.coordinator
            return view
        }

        func updateUIView(_ view: UITextView, context: Context) {
            context.coordinator.select = select
            render(view, context.coordinator)
        }

        private func render(_ view: UITextView, _ coordinator: Coordinator) {
            let locale = Locale.Language(identifier: language)
            let arabic = locale.languageCode?.identifier == "ar"
            let size = (arabic ? arabicSize : bodySize) * CGFloat(min(160, max(80, percent))) / 100
            let font = (arabic ? UIFont(name: "ScheherazadeNew-Regular", size: size) : nil) ?? .systemFont(ofSize: size)
            let paragraph = NSMutableParagraphStyle()
            paragraph.baseWritingDirection = locale.characterDirection == .rightToLeft ? .rightToLeft : .leftToRight
            paragraph.alignment = locale.characterDirection == .rightToLeft ? .right : .left
            paragraph.lineSpacing = max(0, size * 1.75 - font.lineHeight)
            var styled = text
            for run in text.runs {
                styled[run.range].uiKit.foregroundColor = run.foregroundColor.map { UIColor($0) } ?? .label
                if run.link != nil {
                    styled[run.range].uiKit.underlineStyle = .single
                }
            }
            let value = NSMutableAttributedString(attributedString: NSAttributedString(styled))
            value.addAttributes([.font: font, .paragraphStyle: paragraph], range: NSRange(location: 0, length: value.length))
            if arabic, let width = coordinator.width {
                if coordinator.source != value || coordinator.justifiedWidth != width {
                    coordinator.source = value.copy() as? NSAttributedString
                    coordinator.justifiedWidth = width
                    coordinator.justified = justify(value, font: font, width: width)
                }
                if let justified = coordinator.justified, view.attributedText != justified {
                    view.attributedText = justified
                }
            } else if view.attributedText != value {
                view.attributedText = value
            }
        }

        /// Stretches each line with tatweel to the poem's widest line that fits the column.
        private func justify(_ value: NSAttributedString, font: UIFont, width: CGFloat) -> NSAttributedString {
            let measure: (String) -> CGFloat = { NSAttributedString(string: $0, attributes: [.font: font]).size().width }
            // A point of slack, so rounding never pushes a stretched line onto a second row.
            let tiers = KashidaTiers.tiers(for: lines, width: width + inset - 1, size: font.pointSize, measure: measure)
            let string = value.string
            let result = NSMutableAttributedString(attributedString: value)
            for insertion in Kashida.justify(string, tiers: tiers, inset: inset, measure: measure).reversed() {
                let index = string.unicodeScalars.index(string.unicodeScalars.startIndex, offsetBy: insertion.offset)
                let location = index.utf16Offset(in: string)
                // The tatweel takes the attributes of the letter before it, so note links span the stretched word.
                var attributes = value.attributes(at: max(0, location - 1), effectiveRange: nil)
                attributes[.kashida] = true
                let tatweels = String(repeating: Character(Kashida.tatweel), count: insertion.count)
                result.insert(NSAttributedString(string: tatweels, attributes: attributes), at: location)
            }
            return result
        }

        func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
            guard let width = proposal.width else { return nil }
            if width.isFinite, context.coordinator.width != width {
                context.coordinator.width = width
                render(uiView, context.coordinator)
            }
            return uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        }

        func makeCoordinator() -> Coordinator {
            Coordinator(select: select)
        }

        final class Coordinator: NSObject, UITextViewDelegate {
            var select: (Int, CGRect, CGSize) -> Void
            /// The width SwiftUI last laid the passage out at, and the justified text cached for it.
            var width: CGFloat?
            var source: NSAttributedString?
            var justifiedWidth: CGFloat?
            var justified: NSAttributedString?
            init(select: @escaping (Int, CGRect, CGSize) -> Void) {
                self.select = select
            }

            func textView(_ view: UITextView, primaryActionFor textItem: UITextItem, defaultAction: UIAction) -> UIAction? {
                guard case let .link(url) = textItem.content, let index = Int(url.lastPathComponent) else { return defaultAction }
                let range = textItem.range
                return UIAction { [weak view] _ in
                    guard let view, let window = view.window,
                          let start = view.position(from: view.beginningOfDocument, offset: range.location),
                          let end = view.position(from: start, offset: range.length),
                          let textRange = view.textRange(from: start, to: end) else { return }
                    let anchor = view.selectionRects(for: textRange).reduce(CGRect.null) { $0.union($1.rect) }
                    guard !anchor.isNull else { return }
                    let bounds = view.convert(anchor, to: window)
                    let safe = window.safeAreaLayoutGuide.layoutFrame
                    let height = max(bounds.minY - safe.minY, safe.maxY - bounds.maxY)
                    self.select(index, anchor, CGSize(width: safe.width, height: height))
                }
            }
        }
    }

    /// Copies the verse as written, without the tatweels added to justify it.
    private final class PoemTextView: UITextView {
        override func copy(_: Any?) {
            guard let attributedText, selectedRange.length > 0 else { return }
            let selection = attributedText.attributedSubstring(from: selectedRange)
            var text = ""
            selection.enumerateAttribute(.kashida, in: NSRange(location: 0, length: selection.length)) { value, range, _ in
                if value == nil {
                    text += (selection.string as NSString).substring(with: range)
                }
            }
            UIPasteboard.general.string = text
        }
    }
#endif
