import SwiftUI

struct RulingsView: View {
    @Environment(\.rulingsAssets) private var assets

    var body: some View {
        if let assets {
            if assets.state == .ready {
                RulingsBrowser(reader: assets.reader)
                    .id(assets.revision)
            } else {
                List { RulingsIntroSection(); RulingsDownloadSection(assets: assets) }
                    .navigationTitle("Rulings")
                    .splitFallbackStack()
            }
        }
    }
}

struct RulingsDownloadSection: View {
    @Bindable var assets: RulingsAssetStore

    var body: some View {
        Section {
            if assets.state == .downloading {
                AssetDownloadProgress(progress: assets.progress, preparing: assets.progress == nil)
            } else if assets.busy || assets.state == .checking {
                ProgressView()
            } else if assets.state == .ready {
                LabeledContent {
                    AssetSizeText(bytes: assets.installedBytes)
                } label: { Text("Total size") }
                    .accessibilityIdentifier("downloads-size-rulings")
                    .removeDownloadControl("Remove download", id: "downloads-remove-rulings") {
                        Task { await assets.remove() }
                    }
            } else {
                if assets.state == .incompatible {
                    Text("This download needs an update.")
                } else if assets.state == .failed {
                    Text("Unable to download. Please try again.")
                }
                AssetDownloadButton(pack: "rulings-v2", retry: assets.state == .failed || assets.state == .incompatible) {
                    Task { await assets.download() }
                }
                .accessibilityIdentifier("downloads-get-rulings")
            }
        } header: { Text("Rulings") }
            .alert("Unable to finish storage cleanup", isPresented: $assets.storageError) {
                Button("Try again") { Task { await assets.remove() } }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Some files remain on this device. Please try again.")
            }
    }
}

private struct RulingsBrowser: View {
    let reader: RulingsReader
    @Environment(\.locale) private var locale
    @AppStorage("rulings.authority") private var authority = "sistani"
    @State private var search = RulingsSearchState()
    @State private var contents: [String: [RulingsSection]] = [:]
    /// The authority `contents` were loaded for.
    @State private var contentsAuthority: String?
    @State private var counts: [String: Int] = [:]
    @State private var authorities: [RulingsAuthority] = []
    @State private var languages: [RulingsLanguage] = []
    @State private var submitted = ""
    @State private var query = ""
    @State private var failed = false
    @State private var loading = true
    @State private var retry = 0
    /// The authority, language and retry the sections were last loaded for.
    @State private var loadedKey: String?

    private var authorityName: String {
        authorities.first(where: { $0.id == authority }).map { locale.language.languageCode?.identifier == "ar" ? $0.arabic : $0.english } ?? authority
    }

    var body: some View {
        // Sections in the sidebar, the selected section's sub-sections and questions beside them, and the answer in the detail.
        AdaptiveSplit(restorationKey: "rulings", scope: authority, placeholder: ("Rulings", "text.page"),
                      threeColumn: true, defaultContent: firstSection)
        { selection in
            browser(selection: selection)
        }
    }

    /// The first top-level section of the leading language.
    private var firstSection: FigureRoute? {
        // Right after the authority changes, the previous authority's sections are still loaded.
        guard contentsAuthority == authority,
              let language = languages.first, let section = contents[language.id]?.first else { return nil }
        return .rulings(.section(authority: authority, language: language.id, id: section.id, title: section.title))
    }

    private func browser(selection: Binding<FigureRoute?>) -> some View {
        AdaptiveList(selection: selection) {
            RulingsIntroSection()
            Section {
                Picker("Religious authority", selection: $authority) {
                    ForEach(authorities) { value in
                        Text(locale.language.languageCode?.identifier == "ar" ? value.arabic : value.english).tag(value.id)
                    }
                }
                .accessibilityIdentifier("rulings-authority")
            }
            if loading {
                ProgressView()
            } else if failed {
                Button("Try again") { retry += 1 }
            } else if submitted.isEmpty {
                ForEach(languages) { language in
                    if let sections = contents[language.id], !sections.isEmpty {
                        Section {
                            ForEach(sections) { section in
                                AdaptiveLink(route: .rulings(.section(authority: authority, language: language.id, id: section.id,
                                                                      title: section.title)))
                                {
                                    Text(section.title)
                                }
                            }
                        } header: {
                            LabeledContent {
                                if let count = counts[language.id] {
                                    Text(count, format: .number)
                                }
                            } label: {
                                Text(language.name).accessibilityIdentifier("rulings-language-\(language.id)")
                            }
                        }
                    }
                }
            } else if search.failed {
                Button("Try again") { search.retry += 1 }
            } else if search.groups.isEmpty {
                if search.loading {
                    ProgressView().frame(maxWidth: .infinity)
                } else {
                    ContentUnavailableView("No Results", systemImage: "magnifyingglass")
                }
            } else {
                if search.loading {
                    // Earlier results stay visible below until the next search replaces them.
                    ProgressView().frame(maxWidth: .infinity)
                }
                ForEach(search.groups) { group in
                    RulingsResults(reader: reader, authorityName: authorityName, language: group.language, query: submitted,
                                   questions: group.questions, header: group.language.name) { search.retry += 1 }
                }
            }
        }
        .navigationTitle("Rulings")
        .readingBackground()
        .searchable(text: $query, placement: .alwaysVisible)
        .searchHistory($query, area: .rulings)
        .submitsSearch($query, submitted: $submitted)
        .intentSearch(.rulings) { query = $0; submitted = $0 }
        .autocorrectionDisabled()
        .scrollDismissesKeyboard(.interactively)
        .task(id: [authority, submitted, String(search.retry), languages.map(\.id).joined(separator: ",")]) {
            guard !submitted.isEmpty, !languages.isEmpty else { search.clear(); return }
            await search.load(reader: reader, authority: authority, languages: languages, query: submitted)
        }
        .task(id: "\(authority)|\(locale.identifier)|\(retry)") {
            // Runs again whenever the list reappears; keep what's shown (and the search built on it) unless it changed.
            let key = "\(authority)|\(locale.identifier)|\(retry)"
            guard loadedKey != key else { return }
            loading = true
            languages = []
            contents = [:]
            counts = [:]
            failed = false
            do {
                let choices = try await reader.authorities()
                let available = try await reader.languages(authority: authority)
                let totals = try await reader.questionCounts(authority: authority)
                var found: [String: [RulingsSection]] = [:]
                for language in available {
                    found[language.id] = try await reader.contents(authority: authority, language: language.id)
                }
                try Task.checkCancellation()
                authorities = choices
                // The app's language leads; the rest keep the pack's order.
                let preferred = RulingsReader.preferredLanguage(saved: nil, locale: locale.identifier, available: available)
                languages = available.filter { $0.id == preferred } + available.filter { $0.id != preferred }
                contents = found
                contentsAuthority = authority
                counts = totals
                loading = false
                loadedKey = key
            } catch {
                guard !Task.isCancelled else { return }
                loading = false
                failed = true
            }
        }
    }
}

private struct RulingsResults: View {
    @AppStorage("showArabicDiacritics") private var showMarks = true
    let reader: RulingsReader
    let authorityName: String
    let language: RulingsLanguage
    var query = ""
    let questions: [Rulings]
    var loading = false
    var failed = false
    var header: String?
    let retry: () -> Void

    var body: some View {
        Section {
            if loading {
                ProgressView().frame(maxWidth: .infinity)
                rows(questions)
            } else if failed {
                Button("Try again", action: retry)
            } else {
                rows(questions)
                if questions.isEmpty {
                    ContentUnavailableView("No Results", systemImage: "magnifyingglass")
                }
            }
        } header: {
            if let header {
                LabeledContent {
                    // The count of rows shown; hidden until they've loaded.
                    if !loading, !failed {
                        Text(questions.count, format: .number)
                    }
                } label: {
                    Text(header)
                }
            }
        }
    }

    private func rows(_ values: [Rulings]) -> some View {
        ForEach(values) { value in
            AdaptiveLink(route: .rulings(.question(value.id)), search: (query, .rulings)) {
                VStack(alignment: .leading) {
                    if !value.context.isEmpty {
                        Text(value.context).font(.caption)
                    }
                    Text(showMarks ? value.preview : ArabicDisplay.plain(value.preview)).lineLimit(3)
                }
                .environment(\.layoutDirection, language.rightToLeft ? .rightToLeft : .leftToRight)
            }
            .accessibilityIdentifier("rulings-question-\(value.id.siteID)")
        }
    }
}

@MainActor @Observable private final class RulingsResultsState {
    var questions: [Rulings] = []
    var loading = true
    var failed = false
    var retry = 0
    private(set) var loaded = false

    func load(reader: RulingsReader, authority: String, language: String, section: RulingsSection) async {
        loading = true
        failed = false
        do {
            let found = try await reader.questions(authority: authority, language: language, section: section)
            try Task.checkCancellation()
            questions = found
            loading = false
            loaded = true
        } catch {
            guard !Task.isCancelled else { return }
            failed = true
            loading = false
        }
    }
}

private struct RulingsGroup: Identifiable {
    let language: RulingsLanguage
    let questions: [Rulings]
    var id: String {
        language.id
    }
}

/// Searches every language of an authority, grouping matches by language.
@MainActor @Observable private final class RulingsSearchState {
    var groups: [RulingsGroup] = []
    var loading = false
    var failed = false
    var retry = 0
    private var loadedAuthority = ""
    /// The last search that finished, so the list reappearing doesn't search (and call the network) again.
    private var completed: [String]?

    func clear() {
        groups = []
        loading = false
        failed = false
        completed = nil
    }

    func load(reader: RulingsReader, authority: String, languages: [RulingsLanguage], query: String) async {
        let request = [authority, query, String(retry)] + languages.map(\.id)
        guard request != completed else { return }
        loading = true
        failed = false
        // Results from another authority shouldn't linger while the new ones load.
        if authority != loadedAuthority {
            groups = []
            loadedAuthority = authority
        }
        do {
            // Semantic matches lead each language, in ranked order; local matches fill in after them.
            var ranked: [String: [Rulings]] = [:]
            var seen: Set<Rulings.ID> = []
            do {
                guard let client = SemanticSearchClient.configured else { throw URLError(.unsupportedURL) }
                let codes = Set(languages.map(\.id))
                let results = try await client.search(query, kind: "rulings", sources: [authority], languages: languages.map(\.id))
                for result in results {
                    guard case let .rulings(source, code, id) = result.reference,
                          source == authority, codes.contains(code) else { continue }
                    let key = Rulings.ID(authority: source, language: code, siteID: id)
                    guard !seen.contains(key), let value = try await reader.question(key) else { continue }
                    seen.insert(key)
                    ranked[code, default: []].append(value)
                }
            } catch {
                try Task.checkCancellation()
                ranked = [:]
                seen = []
            }
            var found: [RulingsGroup] = []
            for language in languages {
                let local = try await reader.questions(authority: authority, language: language.id, query: query)
                let questions = (ranked[language.id] ?? []) + local.filter { !seen.contains($0.id) }
                if !questions.isEmpty {
                    found.append(RulingsGroup(language: language, questions: questions))
                }
            }
            try Task.checkCancellation()
            groups = found
            loading = false
            completed = request
        } catch {
            guard !Task.isCancelled else { return }
            failed = true
            loading = false
        }
    }
}

private struct RulingsSectionView: View {
    let reader: RulingsReader
    let authority: String
    let authorityName: String
    let language: RulingsLanguage
    let section: RulingsSection
    @State private var results = RulingsResultsState()

    @State private var children: [RulingsSection] = []

    var body: some View {
        AdaptiveList {
            ForEach(children) { child in
                AdaptiveLink(route: .rulings(.section(authority: authority, language: language.id, id: child.id, title: child.title))) {
                    Text(child.title)
                }
            }
            if children.isEmpty || !results.questions.isEmpty {
                RulingsResults(reader: reader, authorityName: authorityName, language: language, questions: results.questions,
                               loading: results.loading, failed: results.failed,
                               header: String(localized: "Questions")) { results.retry += 1 }
            }
        }
        .navigationTitle(section.title)
        .readingBackground()
        .task(id: results.retry) {
            // Runs again whenever the section reappears; only a retry reloads what's already shown.
            guard !results.loaded || results.failed else { return }
            do { children = try await reader.contents(authority: authority, language: language.id, parent: section.id) }
            catch {
                guard !Task.isCancelled else { return }
                // `RulingsResults` shows the spinner while loading, so end it for "Try again" to appear.
                results.loading = false
                results.failed = true
                return
            }
            await results.load(reader: reader, authority: authority, language: language.id, section: section)
        }
    }
}

private struct RulingsDetailView: View {
    let reader: RulingsReader
    let rulings: Rulings
    let authorityName: String
    let language: RulingsLanguage
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var textSizePresented = false
    @State private var bookmarkFailed = false
    @State private var sections: [RulingsSection] = []
    @State private var notes: [RulingFootnote] = []
    @State private var expandedNotes: Set<RulingFootnote.ID> = []
    @State private var translationTarget: Locale.Language?
    /// The ruling whose notes, sections and saved-highlight scroll are ready.
    @State private var prepared: Rulings.ID?
    var highlight: ReadingHighlight?

    var body: some View {
        ScrollViewReader { proxy in
            List {
                Section {
                    segments(question, heading: 2)
                    if !rulings.answer.isEmpty {
                        segments(answer)
                    }
                }
                .environment(\.layoutDirection, language.rightToLeft ? .rightToLeft : .leftToRight)
                if let target = translationTarget {
                    let question = MachineTranslation.paragraphs(rulings.question)
                    MachineTranslationSection(source: Locale.Language(identifier: language.id), target: target, paragraphs: question + MachineTranslation.paragraphs(rulings.answer),
                                              headings: question.count, inList: true)
                        .id(rulings.id)
                }
                if !notes.isEmpty {
                    Section("Notes") {
                        ForEach(notes) { note in
                            DisclosureGroup(isExpanded: Binding {
                                expandedNotes.contains(note.id)
                            } set: { expanded in
                                if expanded {
                                    expandedNotes.insert(note.id)
                                } else {
                                    expandedNotes.remove(note.id)
                                }
                            }) {
                                segments(HighlightBlock(id: note.highlightBlock, plain: note.body))
                            } label: {
                                HStack {
                                    if note.chapter {
                                        Text("Chapter note")
                                    }
                                    Text(verbatim: note.label)
                                }
                            }
                        }
                    }
                    .environment(\.layoutDirection, language.rightToLeft ? .rightToLeft : .leftToRight)
                }
                details
            }
            .readingListColumn()
            .task(id: rulings.id) {
                // Runs again when the ruling reappears (after a topic, or a tab switch). Preparing it once
                // keeps the notes the reader opened and their place, instead of scrolling back to the highlight.
                guard prepared != rulings.id else { return }
                if let found = try? await reader.footnotes(for: rulings.id), !Task.isCancelled {
                    notes = found
                    // Reveal the note a saved highlight points to.
                    expandedNotes = Set(found.filter { $0.highlightBlock == highlight?.block }.map(\.id))
                }
                // Long answers render lazily; bring the saved highlight's segment on screen before it focuses.
                let blocks = [question, answer] + notes.map { HighlightBlock(id: $0.highlightBlock, plain: $0.body) }
                if let block = blocks.first(where: { $0.id == highlight?.block }), let segment = block.segment(for: highlight), segment.id > 0 {
                    await Task.yield()
                    proxy.scrollTo("\(block.id):\(segment.id)", anchor: .top)
                }
                if let found = try? await reader.sections(for: rulings.id), !Task.isCancelled {
                    sections = found
                }
                if !Task.isCancelled {
                    prepared = rulings.id
                }
            }
        }
        .navigationTitle("Rulings")
        .readingBackground()
        .task(id: language.id) {
            translationTarget = await MachineTranslation.supportedTarget(from: Locale.Language(identifier: language.id))
        }
        .toolbar {
            ToolbarItemGroup(placement: .trailingBar) {
                Menu {
                    ReadingSizeMenu(isPresented: $textSizePresented)
                    ArabicDiacriticsToggle()
                } label: {
                    Label("Reading options", systemImage: "textformat")
                }
                .accessibilityIdentifier("reading-options")
                .readingSizePresentation(isPresented: $textSizePresented, compact: sizeClass != .regular)
                BookmarkButton(source: rulings.id.siteID, isHadith: false, excerpt: rulings.preview,
                               reference: authorityName, ruling: rulings.id, failed: $bookmarkFailed)
                    .appTip(.bookmarks)
            }
            .primaryVisibility()
        }
        .alert("Unable to save bookmark", isPresented: $bookmarkFailed) {
            Button("OK", role: .cancel) {}
        } message: { Text("Please try again.") }
        .environment(\.focusedHighlight, highlight)
    }

    private var question: HighlightBlock {
        HighlightBlock(id: "question", plain: rulings.question)
    }

    private var answer: HighlightBlock {
        HighlightBlock(id: "answer", plain: rulings.answer)
    }

    @ViewBuilder private var details: some View {
        LabeledContent("Religious authority", value: authorityName)
        if let source = rulings.source {
            Link(destination: source) { Label("Source", systemImage: "arrow.up.right.square") }
        }
        if !sections.isEmpty {
            Section {
                ForEach(sections) { section in
                    NavigationLink(value: FigureRoute.rulings(.section(authority: rulings.id.authority, language: language.id, id: section.id,
                                                                       title: section.title)))
                    {
                        Label(section.title, systemImage: "tag")
                            .environment(\.layoutDirection, language.rightToLeft ? .rightToLeft : .leftToRight)
                    }
                    .accessibilityIdentifier("rulings-section-\(section.id)")
                }
            }
        }
    }

    private func segments(_ block: HighlightBlock, heading: Int? = nil) -> some View {
        ForEach(block.segments) { segment in
            HighlightText(text: segment.text, source: rulings.id.siteID, block: block.id, reference: authorityName,
                          arabic: language.id == "ar", ruling: rulings.id, heading: heading, blockText: block.text, offset: segment.offset)
                .id("\(block.id):\(segment.id)")
                // Segments of one passage read as continuous text.
                .listRowSeparator(segment.id == 0 ? .automatic : .hidden, edges: .top)
                .listRowSeparator(segment.id == block.segments.count - 1 ? .automatic : .hidden, edges: .bottom)
        }
    }
}

/// A rulings screen opened by route, pushed in a stack or shown in a split view's detail column.
enum RulingsRoute: Hashable, Codable, Sendable {
    case section(authority: String, language: String, id: Int64, title: String)
    case question(Rulings.ID)
    case saved
}

struct RulingsRouteView: View {
    let route: RulingsRoute
    @Environment(\.rulingsAssets) private var assets
    @Environment(\.locale) private var locale
    @State private var loaded: Loaded?
    @State private var failed = false

    /// What the screens need beyond the route, looked up from the pack.
    private struct Loaded {
        let authorityName: String
        let language: RulingsLanguage
        let question: Rulings?
    }

    var body: some View {
        if case .saved = route {
            RulingsSavedView()
        } else if let assets, let loaded {
            switch route {
            case let .section(authority, _, id, title):
                RulingsSectionView(reader: assets.reader, authority: authority, authorityName: loaded.authorityName,
                                   language: loaded.language, section: RulingsSection(id: id, title: title))
            case .question:
                if let question = loaded.question {
                    RulingsDetailView(reader: assets.reader, rulings: question, authorityName: loaded.authorityName, language: loaded.language)
                        .onscreenEntity(RulingEntity.self, id: question.id.key)
                }
            case .saved:
                EmptyView()
            }
        } else if failed {
            ContentUnavailableView("Rulings unavailable", systemImage: "exclamationmark.triangle")
        } else {
            ProgressView().task { await load() }
        }
    }

    private func load() async {
        guard let reader = assets?.reader else { failed = true; return }
        let (authority, languageID): (String, String) = switch route {
        case let .section(authority, language, _, _): (authority, language)
        case let .question(id): (id.authority, id.language)
        case .saved: ("", "")
        }
        do {
            let authorities = try await reader.authorities()
            let languages = try await reader.languages(authority: authority)
            var question: Rulings?
            if case let .question(id) = route {
                question = try await reader.question(id)
            }
            guard let language = languages.first(where: { $0.id == languageID }) else { failed = true; return }
            let name = authorities.first { $0.id == authority }
                .map { locale.language.languageCode?.identifier == "ar" ? $0.arabic : $0.english } ?? authority
            loaded = Loaded(authorityName: name, language: language, question: question)
        } catch {
            failed = true
        }
    }
}

private struct RulingsIntroSection: View {
    var body: some View {
        Section {
            Label("This app is not a source of religious rulings. Refer to official sources.", systemImage: "exclamationmark.triangle")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("rulings-notice")
            AdaptiveLink(route: .rulings(.saved)) { Label("Saved", systemImage: "bookmark") }
                .accessibilityIdentifier("rulings-saved")
        }
    }
}

private struct RulingsSavedView: View {
    @Environment(\.quranUserStore) private var store
    @Environment(\.rulingsAssets) private var assets
    /// Nil until checked, so no highlight is called unavailable before its ruling has been looked at.
    @State private var availableHighlights: Set<String>?

    private var highlights: [ReadingHighlight] {
        store?.highlights.filter { $0.ruling != nil } ?? []
    }

    var body: some View {
        Group {
            if store?.unavailable != false {
                ContentUnavailableView {
                    Label("Saved unavailable", systemImage: "exclamationmark.triangle")
                } description: {
                    Text("Your saved data could not be opened. Please try again.")
                } actions: {
                    Button("Try again") { store?.reopen() }
                }
            } else {
                SavedList(highlights: highlights, bookmarks: store?.bookmarks.filter { $0.kind == .ruling } ?? [],
                          canOpen: { $0.ruling != nil }, available: { availableHighlights?.contains($0.id) ?? true })
                { entry in
                    if let id = entry.ruling {
                        SavedRulingDestination(id: id, highlight: entry.highlight)
                    }
                }
            }
        }
        .navigationTitle("Saved")
        .task(id: "\(assets?.revision ?? 0)|" + highlights.map { $0.id + String($0.modifiedAt.timeIntervalSince1970) }.joined(separator: "|")) {
            guard let assets, assets.state == .ready else { return }
            var available: Set<String> = []
            for (id, values) in Dictionary(grouping: highlights, by: { $0.ruling }) {
                guard let id, let ruling = try? await assets.reader.question(id) else { continue }
                var blocks = ["question": ruling.question, "answer": ruling.answer]
                if values.contains(where: { $0.block?.hasPrefix("note:") == true }) {
                    for note in await (try? assets.reader.footnotes(for: id)) ?? [] {
                        blocks[note.highlightBlock] = note.body
                    }
                }
                available.formUnion(values.filter { $0.isAvailable(in: blocks) }.map(\.id))
            }
            guard !Task.isCancelled else { return }
            availableHighlights = available
        }
    }
}

private struct SavedRulingDestination: View {
    let id: Rulings.ID
    var highlight: ReadingHighlight?
    @Environment(\.rulingsAssets) private var assets
    @Environment(\.locale) private var locale
    @State private var ruling: Rulings?
    @State private var language: RulingsLanguage?
    @State private var authorityName = ""
    @State private var loading = true
    @State private var retry = 0
    /// The pack revision, retry and language the ruling was last loaded for.
    @State private var loadedKey: String?

    var body: some View {
        Group {
            if let assets, assets.state != .ready {
                List { RulingsDownloadSection(assets: assets) }
            } else if let assets, let ruling, let language {
                RulingsDetailView(reader: assets.reader, rulings: ruling, authorityName: authorityName, language: language, highlight: highlight)
            } else if loading {
                ProgressView()
            } else {
                ContentUnavailableView {
                    Label("Saved passage unavailable", systemImage: "exclamationmark.triangle")
                } actions: { Button("Try again") { retry += 1 } }
            }
        }
        .task(id: "\(assets?.revision ?? 0)|\(retry)|\(locale.identifier)") {
            guard let assets, assets.state == .ready else { loading = false; return }
            // Runs again when the reader reappears (after a topic, or a tab switch). Reloading the same
            // ruling would rebuild the reader and lose its open notes, position and translation.
            let key = "\(assets.revision)|\(retry)|\(locale.identifier)"
            guard loadedKey != key else { return }
            loading = true
            do {
                let found = try await assets.reader.question(id)
                let languages = try await assets.reader.languages(authority: id.authority)
                let authorities = try await assets.reader.authorities()
                try Task.checkCancellation()
                ruling = found
                language = languages.first { $0.id == id.language }
                let authority = authorities.first { $0.id == id.authority }
                authorityName = (locale.language.languageCode?.identifier == "ar" ? authority?.arabic : authority?.english) ?? id.authority
                loading = false
                loadedKey = key
            } catch {
                guard !Task.isCancelled else { return }
                ruling = nil
                language = nil
                loading = false
            }
        }
    }
}
