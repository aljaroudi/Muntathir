import SwiftUI

struct HadithView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.hadithAssets) private var assets
    @Environment(\.hadithSession) private var session
    @Environment(\.splitState) private var splitState
    /// Inherited by chapters pushed on the list column's stack, which open narrations in the detail too.
    @Environment(\.adaptiveSplitActive) private var splitActive
    @Environment(\.splitListKeepsSidebarToggle) private var keepsSidebarToggle
    @State private var restored = false
    @State private var scrollTracking = HadithScrollTracking()
    @State private var restoredRow: String?
    @State private var restoringList = true
    @Environment(\.locale) private var locale
    @FocusState private var searchFocused: Bool
    /// Search stays presented while results or a scope apply, so Cancel is always the visible way back.
    @State private var searchPresented = false
    let reader: HadithReader
    var initialRequest: HadithRequest?
    var restoredState: HadithSessionState?
    /// The split's library selection, when this is the library in its sidebar: books open in the middle column, and the library has no search of its own.
    var librarySelection: Binding<FigureRoute?>?
    /// Lists Saved and the books when nothing is searched; off for the split's All Books, which sits beside the library.
    var showsLibrary = true
    @State private var collection: HadithCollection?
    @State private var collectionRestoration: HadithSessionState?
    @State private var catalog: [HadithCollection] = []
    @State private var introductions: [HadithIntroduction] = []
    @State private var chapters: [HadithChapter] = []
    @State private var request = HadithRequest()
    @State private var searchText = ""
    @State private var completedRequest: HadithRequest?
    @State private var page = HadithPage(rows: [], hasMore: false)
    @State private var history: [HadithCursor] = []
    @State private var loading = true
    @State private var failed = false
    @State private var retry = 0
    @State private var selected: Hadith?
    @State private var route: SearchRoute?
    @State private var matchingBooks: [HadithCollection] = []
    @State private var groupedBooks: [HadithBookGroup: [HadithCollection]] = [:]
    @State private var matchingChapters: [HadithChapter] = []

    private struct SearchRoute: Identifiable, Hashable {
        let id = UUID()
        let request: HadithRequest
        var restoresChapter = false
    }

    @State private var submitted = ""

    private struct LoadRequest: Equatable {
        let online: Bool
        let search: HadithRequest
        let retry: Int
    }

    private var query: String {
        request.query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var showsNarrations: Bool {
        HadithSearch.chapter(query) == nil && (!query.isEmpty || request.chapterID != nil)
    }

    /// Inputs to title filtering; it reruns once per debounced query, never per keystroke or render.
    private struct TitleInputs: Equatable {
        let query: String
        let collectionID: String?
        let chapterID: Int?
        let group: HadithBookGroup?
        let books: Int
        let chapters: Int
        let locale: Locale
    }

    private var titleInputs: TitleInputs {
        TitleInputs(query: query, collectionID: request.collectionID, chapterID: request.chapterID, group: request.group, books: catalog.count, chapters: chapters.count, locale: locale)
    }

    private func refreshTitleMatches() {
        let terms = QuranSearchText.queryTerms(query)
        if request.collectionID == nil, HadithSearch.number(query) == nil, HadithSearch.chapter(query) == nil {
            matchingBooks = catalog.filter { (request.group == nil || $0.group == request.group) && (query.isEmpty || $0.matches(terms: terms)) }
        } else {
            matchingBooks = []
        }
        groupedBooks = Dictionary(grouping: matchingBooks, by: \.group).mapValues { books in
            books.sorted {
                $0.title(locale: locale).compare($1.title(locale: locale), options: .numeric, locale: locale) == .orderedAscending
            }
        }
        if HadithSearch.number(query) != nil {
            matchingChapters = []
        } else if let number = HadithSearch.chapter(query) {
            matchingChapters = chapters.filter { $0.index == number - 1 && (request.chapterID == nil || $0.id == request.chapterID) }
        } else if query.isEmpty, request.collectionID == nil || request.chapterID != nil {
            matchingChapters = []
        } else {
            matchingChapters = chapters.filter {
                (request.chapterID == nil || $0.id == request.chapterID)
                    && (request.collectionID != nil || request.group == nil || HadithBookGroup(collectionID: $0.collectionID) == request.group)
                    && (query.isEmpty || $0.matches(terms: terms))
            }
        }
    }

    /// The library in the split's sidebar.
    private var isLibrarySidebar: Bool {
        librarySelection != nil && splitState != nil
    }

    private var selectedBook: HadithCollection? {
        catalog.first { $0.id == request.collectionID }
    }

    private var navigationTitle: String {
        if let chapter = chapters.first(where: { $0.id == request.chapterID }) {
            let title = chapter.chapterTitle(locale: locale)
            if !title.isEmpty {
                return title
            }
        }
        return selectedBook?.title(locale: locale) ?? String(localized: "Hadith")
    }

    var body: some View {
        ScrollViewReader { proxy in
            AdaptiveList(selection: librarySelection ?? splitSelection) {
                if showsLibrary, query.isEmpty, request.collectionID == nil, request.chapterID == nil, request.group == nil {
                    Section {
                        Group {
                            if splitActive {
                                Label("Saved", systemImage: "bookmark").tag(FigureRoute.hadithSaved)
                            } else {
                                NavigationLink { HadithSavedView(reader: reader) } label: { Label("Saved", systemImage: "bookmark") }
                            }
                        }
                        .accessibilityIdentifier("hadith-saved")
                        if isLibrarySidebar {
                            // Like Mail's All Inboxes: search across every book, beside the library.
                            Label("All Books", systemImage: "magnifyingglass")
                                .tag(allBooksRoute)
                                .accessibilityIdentifier("hadith-all-books")
                        }
                    }
                }
                if !showsLibrary, query.isEmpty {
                    ContentUnavailableView("Search All Books", systemImage: "magnifyingglass",
                                           description: Text("Find narrations and chapters in every book."))
                }
                if showsLibrary || !query.isEmpty, !matchingBooks.isEmpty {
                    ForEach(HadithBookGroup.allCases) { group in
                        let books = groupedBooks[group] ?? []
                        if !books.isEmpty {
                            Section(group.title) {
                                ForEach(books) { book in
                                    Group {
                                        if isLibrarySidebar {
                                            bookLabel(book)
                                        } else {
                                            Button { opening(); openBook(book) } label: {
                                                bookLabel(book)
                                                    .foregroundStyle(.primary)
                                                    .frame(maxWidth: .infinity, alignment: .leading)
                                                    .contentShape(.rect)
                                            }
                                            .tint(.primary)
                                        }
                                    }
                                    .accessibilityIdentifier("hadith-book-\(book.id)")
                                    .modifier(HadithListAnchor(id: "book:" + book.id, tracking: scrollTracking, settled: saveVisibleRow))
                                    .id("book:" + book.id)
                                    // Outermost, since `id` would hide it from the list; the sidebar highlights the book open beside it.
                                    .tag(FigureRoute.hadithBook(book.id))
                                }
                            }
                        }
                    }
                }
                if query.isEmpty, !introductions.isEmpty {
                    Section {
                        ForEach(introductions) { introduction in
                            HadithIntroductionRow(introduction: introduction, reader: reader)
                                .modifier(HadithListAnchor(id: "introduction:\(introduction.id)", tracking: scrollTracking, settled: saveVisibleRow))
                                .id("introduction:\(introduction.id)")
                                .tag(FigureRoute.hadithIntroduction(id: introduction.id))
                        }
                    }
                }
                chapterResults
                if showsNarrations, !page.rows.isEmpty {
                    narrationResults(page.rows, orderedFallback: page.usedOrderedFallback)
                }
                // Earlier results stay visible while a new query loads; the spinner row only fills an empty list.
                if loading, page.rows.isEmpty {
                    ProgressView("Loading Hadith…").frame(maxWidth: .infinity)
                } else if failed {
                    HadithLoadError { Task { await assets?.refresh(); retry += 1 } }
                } else if loading {
                    EmptyView()
                } else if !query.isEmpty, completedRequest == request, HadithSearch.number(query) == nil, HadithSearch.chapter(query) == nil {
                    Group {
                        if page.rows.isEmpty, matchingBooks.isEmpty, matchingChapters.isEmpty {
                            ContentUnavailableView.search(text: query).accessibilityIdentifier("hadith-empty-results")
                        }
                        if request.collectionID != nil || request.group != nil {
                            Button("Search all books") {
                                searchFocused = false
                                if request.collectionID == nil {
                                    update { $0.group = nil }
                                } else if splitActive, let splitState {
                                    // Like picking All Books in the library beside it.
                                    splitState.selectContent(.hadithSearch(query: request.query))
                                } else {
                                    route = SearchRoute(request: HadithRequest(query: request.query))
                                }
                            }
                            .accessibilityIdentifier("hadith-search-all")
                        }
                    }
                } else if !query.isEmpty, completedRequest == request, page.rows.isEmpty, matchingBooks.isEmpty, matchingChapters.isEmpty {
                    ContentUnavailableView.search(text: query)
                        .accessibilityIdentifier("hadith-empty-results")
                }
            }
            // A new request starts at the top; earlier rows stay visible until its results arrive.
            .id(request)
            .overlay(alignment: .top) {
                if loading, !page.rows.isEmpty {
                    ProgressView()
                        .padding(8)
                        .background(.regularMaterial, in: .circle)
                        .padding(.top, 8)
                        .accessibilityLabel("Loading Hadith…")
                }
            }
            .coordinateSpace(name: "hadith-list")
            .onScrollGeometryChange(for: Double.self) { max(0, $0.contentOffset.y + $0.contentInsets.top) } action: { _, offset in
                if !loading {
                    scrollTracking.offset = offset
                }
            }
            .onScrollPhaseChange { _, phase in
                if phase == .idle, !loading, restored, collection == nil, route == nil {
                    session?.state.listOffset = scrollTracking.offset
                    saveVisibleRow()
                }
            }
            .task(id: loading) {
                restoringList = true
                guard !loading else { return }
                if let row = restoredRow {
                    await Task.yield()
                    guard !Task.isCancelled else { return }
                    proxy.scrollTo(row, anchor: .top)
                    await Task.yield()
                }
                guard !Task.isCancelled else { return }
                restoringList = false
            }
        }

        .bottomControls(isPresented: showsPaging) {
            previousPageButton
            nextPageButton
        }
        .readingBackground()
        .navigationTitle(navigationTitle)
        .navigationBarTitleDisplayMode(.inline)
        // Beside a split, the middle column searches, like Mail's message list; the library only picks.
        .modifier(HadithSearchField(enabled: !isLibrarySidebar, text: $searchText, presented: $searchPresented,
                                    scopes: request.collectionID == nil, group: groupScope))
        .onChange(of: searchText) { _, value in
            // Searches run on submit; clearing the field resets right away.
            guard value.isEmpty else { return }
            submitted = ""
            guard request.query != value else { return }
            update { $0.query = value; $0.number = nil }
        }
        .onChange(of: searchPresented) { _, presented in
            // Cancel ends the whole search, scope included; the system already clears the text.
            if !presented, request.group != nil {
                update { $0.group = nil }
            }
        }
        .onChange(of: titleInputs, initial: true) { refreshTitleMatches() }
        .searchFocused($searchFocused)
        .onSubmit(of: .search) {
            if searchText.trimmingCharacters(in: .whitespacesAndNewlines) != query {
                update { $0.query = searchText; $0.number = nil }
            }
            submitted = request.query
            searchFocused = false
        }
        .scrollDismissesKeyboard(.interactively)
        .autocorrectionDisabled()
        .toolbar {
            // The narration beside the list has the same picker in its own menu, and the library leaves it to the column it affects.
            if splitState?.detailHasReadingOptions != true, !isLibrarySidebar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu { TranslationPicker() } label: {
                        Label("Reading options", systemImage: "textformat")
                    }
                    .accessibilityIdentifier("hadith-library-menu")
                    .appTip(.translations)
                }
            }
        }
        .navigationDestination(item: $collection) { book in
            HadithContentsView(book: book, reader: reader, restoredState: collectionRestoration)
                .splitListColumn(splitActive, sidebarToggle: keepsSidebarToggle)
        }
        .onChange(of: collection) { old, value in
            if old != nil, value == nil {
                Task { await saveSession(request) }
            }
        }
        .navigationDestination(item: $route) { destination in
            HadithView(reader: reader, initialRequest: destination.request,
                       restoredState: destination.restoresChapter ? restoredState : nil)
                .environment(\.hadithSession, destination.request.collectionID == nil ? nil : session)
                .splitListColumn(splitActive, sidebarToggle: keepsSidebarToggle)
        }
        .onChange(of: route) { old, value in
            if old != nil, value == nil {
                Task { await saveSession(request) }
            }
        }
        .navigationDestination(item: $selected) { narration in
            HadithDetailView(initialID: narration.id, reader: reader, query: request.query, orderedFallback: page.usedOrderedFallback)
        }
        .task(id: retry) { await restoreSession() }
        .task(id: LoadRequest(online: !submitted.isEmpty && submitted == request.query, search: request, retry: retry)) {
            if restored {
                await load()
            }
        }
        .onChange(of: selected) { old, value in
            if value == nil, old != nil {
                session?.state.selection = nil; session?.state.detailOffset = 0
            }
        }
        .onAppear { scrollTracking.isActive = true }
        .onDisappear {
            scrollTracking.stop()
            if restored, !loading, collection == nil, route == nil {
                saveVisibleRow()
                session?.state.listOffset = scrollTracking.offset
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active, restored, !loading, collection == nil, route == nil {
                saveVisibleRow()
                session?.state.listOffset = scrollTracking.offset
            }
        }
    }

    private var showsPaging: Bool {
        showsNarrations && !searchFocused && (!history.isEmpty || page.hasMore)
    }

    private var previousPageButton: some View {
        Button("Previous", systemImage: "chevron.backward") {
            guard let previous = history.popLast() else { return }
            scrollTracking.offset = 0
            restoredRow = nil
            scrollTracking.visibleRows = [:]
            session?.state.listRow = nil
            session?.state.listOffset = 0
            request.cursor = previous
        }
        .disabled(history.isEmpty || loading)
        .accessibilityIdentifier("hadith-previous-page")
    }

    private var nextPageButton: some View {
        Button("Next", systemImage: "chevron.forward") {
            guard let next = page.nextCursor else { return }
            history.append(request.cursor)
            scrollTracking.offset = 0
            restoredRow = nil
            scrollTracking.visibleRows = [:]
            session?.state.listRow = nil
            session?.state.listOffset = 0
            request.cursor = next
        }
        .disabled(!page.hasMore || loading)
        .accessibilityIdentifier("hadith-next-page")
    }

    @ViewBuilder private var chapterResults: some View {
        let groups = HadithContentsGroup.groups(matchingChapters)
        let showBookTitles = request.collectionID == nil || Set(chapters.map(\.bookID)).count > 1
        ForEach(groups) { group in
            Section {
                ForEach(group.chapters) { chapter in
                    Button {
                        SearchHistory.shared.record(searchText, in: .hadith)
                        saveVisibleRow()
                        searchFocused = false
                        if request.chapterID == chapter.id {
                            searchText = ""
                        } else {
                            if request.collectionID != nil {
                                session?.state.contentsQuery = request.query
                                session?.state.contentsOffset = scrollTracking.offset
                                session?.state.contentsRow = restoredRow
                            }
                            session?.state.selection = nil
                            session?.state.detailOffset = 0
                            route = SearchRoute(request: HadithRequest(collectionID: chapter.collectionID, chapterID: chapter.id))
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(chapter.chapterTitle(locale: locale).isEmpty ? chapter.bookTitle(locale: locale) : chapter.chapterTitle(locale: locale))
                            Text("\(chapter.count, format: .number) narrations")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(.rect)
                        .foregroundStyle(.primary)
                    }
                    .tint(.primary)
                    .accessibilityIdentifier("hadith-chapter-\(chapter.id)")
                    .modifier(HadithListAnchor(id: "chapter:\(chapter.bookID):\(chapter.index)", tracking: scrollTracking, settled: saveVisibleRow))
                    .id("chapter:\(chapter.bookID):\(chapter.index)")
                }
            } header: {
                if showBookTitles, let first = group.chapters.first {
                    Text(first.bookTitle(locale: locale)).font(.headline)
                }
            }
        }
    }

    private func saveVisibleRow() {
        guard !loading, !restoringList, restored, collection == nil, route == nil, selected == nil else { return }
        session?.state.listOffset = scrollTracking.offset
        guard let row = scrollTracking.firstVisibleRow, row != restoredRow else { return }
        restoredRow = row
        session?.state.listRow = row
    }

    /// Writes through `update` so a scope change resets paging like a new query.
    private var groupScope: Binding<HadithBookGroup?> {
        Binding { request.group } set: { value in
            guard request.group != value else { return }
            update { $0.group = value }
        }
    }

    private func update(_ change: (inout HadithRequest) -> Void) {
        scrollTracking.offset = 0
        restoredRow = nil
        scrollTracking.visibleRows = [:]
        session?.state.listRow = nil
        session?.state.listOffset = 0
        change(&request)
        request.cursor = HadithCursor()
        history = []
    }

    private func restoreSession() async {
        guard !restored else { return }
        if let initialRequest {
            request = initialRequest
            submitted = initialRequest.query
        }
        if initialRequest == nil, let saved = session?.state, let id = saved.request.collectionID {
            do {
                catalog = try await reader.catalog()
                try Task.checkCancellation()
                if let book = catalog.first(where: { $0.id == id }) {
                    collectionRestoration = saved
                    collection = book
                }
            } catch is CancellationError { return }
            catch {
                failed = true
                loading = false
                return
            }
            restored = true
            retry += 1
            return
        }
        var savedState = restoredState ?? (initialRequest == nil ? session?.state : nil)
        if let saved = savedState, initialRequest?.collectionID != nil, initialRequest?.chapterID == nil {
            if saved.request.chapterID != nil {
                request.query = saved.contentsQuery ?? ""
                scrollTracking.offset = saved.contentsOffset ?? 0
                restoredRow = saved.contentsRow
                route = SearchRoute(request: saved.request, restoresChapter: true)
                savedState = nil
            } else if saved.screen == "contents", saved.request.query.isEmpty {
                request.query = saved.contentsQuery ?? ""
                scrollTracking.offset = saved.contentsOffset ?? 0
                restoredRow = saved.contentsRow
                savedState = nil
            }
        }
        if let saved = savedState {
            scrollTracking.offset = saved.listOffset
            restoredRow = saved.listRow
            var restoredRequest = saved.request
            if let number = restoredRequest.number {
                restoredRequest.query = String(number)
                restoredRequest.number = nil
            }
            var restoredHistory = saved.history
            do {
                if let chapter = saved.chapter {
                    restoredRequest.chapterID = try await reader.chapterID(for: chapter)
                }
                let cursors = saved.history + [saved.request.cursor]
                if saved.cursorSources.count == cursors.count {
                    var resolved: [HadithCursor] = []
                    for (cursor, source) in zip(cursors, saved.cursorSources) {
                        if cursor.afterID == 0 {
                            resolved.append(cursor)
                        } else if let source, let id = try await reader.resolve(source) {
                            resolved.append(HadithCursor(phase: cursor.phase, afterID: id))
                        } else {
                            resolved = []; break
                        }
                    }
                    restoredRequest.cursor = resolved.last ?? HadithCursor()
                    restoredHistory = Array(resolved.dropLast())
                } else {
                    restoredRequest.cursor = HadithCursor(); restoredHistory = []
                }
                let books = try await reader.catalog()
                try Task.checkCancellation()
                catalog = books
                if let id = restoredRequest.collectionID, !books.contains(where: { $0.id == id }) {
                    restoredRequest = HadithRequest()
                    restoredHistory = []
                    session?.state.listOffset = 0
                }
                request = restoredRequest
                history = restoredHistory
                if let source = saved.selection, let id = try await reader.resolve(source) {
                    try await open(reader.detail(id: id, query: query).narration)
                } else if saved.selection != nil {
                    session?.state.selection = nil
                    session?.state.detailOffset = 0
                }
            } catch is CancellationError {
                return
            } catch {
                // Keep persisted state for a later retry if the asset is temporarily unavailable.
                request.collectionID = saved.request.collectionID
            }
        }
        searchText = request.query
        searchPresented = !query.isEmpty || request.group != nil
        restored = true
        retry += 1
    }

    private func saveSession(_ current: HadithRequest) async {
        guard let session, collection == nil, route == nil else { return }
        do {
            var sources: [HadithSource?] = []
            for cursor in history + [current.cursor] {
                try await sources.append(cursor.afterID == 0 ? nil : reader.source(id: cursor.afterID))
            }
            let chapter = try await reader.chapterSource(id: current.chapterID)
            guard !Task.isCancelled, current == request, collection == nil, route == nil else { return }
            var state = session.state
            state.screen = "results"
            state.listOffset = scrollTracking.offset
            state.request = current
            state.listRow = restoredRow
            if current.collectionID != nil, current.chapterID == nil {
                state.contentsQuery = current.query
                state.contentsOffset = scrollTracking.offset
                state.contentsRow = restoredRow
            }
            state.history = history
            state.cursorSources = sources
            state.chapter = chapter
            session.state = state
        } catch { /* Keep the previous complete session if a query fails. */ }
    }

    private func narrationResults(_ narrations: [Hadith], orderedFallback: Bool = false) -> some View {
        Section {
            if orderedFallback, !narrations.isEmpty {
                Text("No exact phrase found.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("hadith-ordered-fallback")
            }
            ForEach(narrations) { narration in
                Group {
                    if splitActive {
                        HadithPreviewRow(narration: narration, searching: !query.isEmpty)
                    } else {
                        Button { opening(); open(narration) } label: {
                            HadithPreviewRow(narration: narration, searching: !query.isEmpty)
                                .foregroundStyle(.primary)
                        }
                        .tint(.primary)
                    }
                }
                .contextMenu {
                    Button("Open", systemImage: "arrow.up.forward") {
                        opening()
                        open(narration)
                    }
                } preview: {
                    HadithPeekView(id: narration.id, reader: reader)
                }
                .accessibilityIdentifier("hadith-result-\(narration.id)")
                .modifier(HadithListAnchor(id: "hadith:" + (narration.source?.key ?? String(narration.id)), tracking: scrollTracking, settled: saveVisibleRow))
                .id("hadith:" + (narration.source?.key ?? String(narration.id)))
                // Outermost, since `id` would hide it from the list; a split highlights the narration open beside it.
                .tag(route(narration, orderedFallback: orderedFallback))
            }
        } header: {
            Text("Hadith")
        }
    }

    /// Opens a narration beside the list in a split view, or pushes it.
    private func open(_ narration: Hadith) {
        if splitActive, let splitState {
            splitState.select(route(narration, orderedFallback: page.usedOrderedFallback))
        } else {
            selected = narration
        }
    }

    private func route(_ narration: Hadith, orderedFallback: Bool) -> FigureRoute {
        .hadithNarration(id: narration.id, query: request.query, orderedFallback: orderedFallback)
    }

    /// Records the search that led to a narration and keeps the list's place before it opens.
    private func opening() {
        SearchHistory.shared.record(searchText, in: .hadith)
        saveVisibleRow()
        searchFocused = false
    }

    private func bookLabel(_ book: HadithCollection) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(book.title(locale: locale)).font(.headline)
            if locale.language.languageCode?.identifier != "ar" {
                Text(book.arabic).environment(\.layoutDirection, .rightToLeft)
            }
            Text("\(book.count, format: .number) narrations").font(.caption).foregroundStyle(.secondary)
        }
    }

    /// What the list highlights: the open book in the split's sidebar, otherwise what the detail shows.
    /// Picking a row records it like a tap would.
    private var splitSelection: Binding<FigureRoute?> {
        Binding {
            splitState?.selection
        } set: { route in
            guard let route, let splitState else { return }
            if case .hadithNarration = route {
                opening()
            }
            splitState.select(route)
        }
    }

    /// The All Books row's route, carrying the search it has open so the row stays highlighted.
    private var allBooksRoute: FigureRoute {
        if case let .hadithSearch(query)? = splitState?.content {
            return .hadithSearch(query: query)
        }
        return .hadithSearch(query: "")
    }

    /// Opens a book in the split's middle column, or pushes it.
    private func openBook(_ book: HadithCollection) {
        if splitActive, let splitState {
            splitState.selectContent(.hadithBook(book.id))
        } else {
            collectionRestoration = nil
            collection = book
        }
    }

    private func searchPage(_ search: HadithRequest) async throws -> HadithPage {
        let query = search.query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !submitted.isEmpty, submitted == search.query, !query.isEmpty, search.cursor == HadithCursor(), HadithSearch.chapter(query) == nil {
            do {
                guard let client = SemanticSearchClient.configured else { throw URLError(.unsupportedURL) }
                let scope = try await reader.meaningSearchScope(search)
                let matches = try await client.search(query, kind: "hadith", sources: scope.sources, chapter: scope.chapter)
                let references = matches.compactMap { match -> (book: String, chapter: String, number: Int)? in
                    guard case let .hadith(book, chapter, number) = match.reference,
                          scope.sources?.contains(book) != false, scope.chapter == nil || chapter == scope.chapter else { return nil }
                    return (book, chapter, number)
                }
                try Task.checkCancellation()
                let rows = try await reader.searchPreviews(references, query: query)
                if matches.isEmpty || !rows.isEmpty {
                    return HadithPage(rows: rows, hasMore: false)
                }
            } catch {
                try Task.checkCancellation()
            }
        }
        return try await reader.page(search)
    }

    private func load() async {
        let current = request
        loading = completedRequest != current
        failed = false
        do {
            if catalog.isEmpty {
                let books = try await reader.catalog()
                try Task.checkCancellation()
                guard current == request else { return }
                catalog = books
            }
            if current.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, let collectionID = current.collectionID {
                introductions = try await reader.introductions(collectionID: collectionID, chapterID: current.chapterID)
            } else {
                introductions = []
            }
            if chapters.isEmpty, current.collectionID != nil || !query.isEmpty {
                let values = try await reader.chapters(collectionID: current.collectionID)
                try Task.checkCancellation()
                guard current == request else { return }
                chapters = values
            }
            if showsNarrations {
                var search = current
                if let number = HadithSearch.number(current.query) {
                    search.number = number
                    search.query = ""
                }
                let result = try await searchPage(search)
                try Task.checkCancellation()
                guard current == request else { return }
                page = result
                // Like other split lists, an empty detail shows the first item rather than a placeholder.
                if splitActive, let splitState, splitState.route == nil, let first = result.rows.first {
                    splitState.selectAutomatically(.hadithNarration(id: first.id, query: current.query, orderedFallback: result.usedOrderedFallback))
                }
            } else {
                page = HadithPage(rows: [], hasMore: false)
            }
            try Task.checkCancellation()
            guard current == request else { return }
            completedRequest = current
            loading = false
            // Persisting the session needs extra lookups; results are already visible.
            await saveSession(current)
        } catch is CancellationError {
            // The replacement request owns the UI state.
        } catch {
            guard !Task.isCancelled, current == request else { return }
            assets?.invalidateValidation()
            page = HadithPage(rows: [], hasMore: false)
            failed = true
            loading = false
        }
    }
}

struct HadithLoadError: View {
    var supplications = false
    let retry: () -> Void
    var body: some View {
        ContentUnavailableView {
            Label {
                if supplications {
                    Text("Unable to load supplications")
                } else {
                    Text("Unable to load Hadith")
                }
            } icon: {
                Image(systemName: "exclamationmark.triangle")
            }
        } description: {
            Text("Please try again.")
        } actions: {
            Button("Try again", action: retry)
        }
    }
}

struct HadithSavedView: View {
    @Environment(\.hadithAssets) private var assets
    let reader: HadithReader
    var supplications = false
    @Environment(\.quranUserStore) private var store
    @State private var rows: [String: Int] = [:]
    @State private var bookmarkPreviews: [String: String] = [:]
    @State private var introductions: [String: HadithIntroduction] = [:]
    @State private var availableHighlights: Set<String> = []
    @State private var loading = true
    @State private var failed = false
    @State private var retry = 0
    /// What the shown rows were resolved for: the saved items (not their notes or colors) and the retry.
    @State private var loadedKey: String?

    private struct Resolved: Sendable {
        var rows: [String: Int] = [:]
        var previews: [String: String] = [:]
        var introductions: [String: HadithIntroduction] = [:]
        var available: Set<String> = []
    }

    private var highlights: [ReadingHighlight] {
        store?.highlights.filter {
            guard $0.isHadith, !$0.source.hasPrefix("sermon/") else { return false }
            // Introductions belong to the hadith library, never to supplications.
            if $0.source.hasPrefix(HadithIntroduction.highlightPrefix) {
                return !supplications
            }
            return (Hadith.supplicationCollectionIDs.contains(HadithSource(key: $0.source)?.book ?? "")) == supplications
        } ?? []
    }

    private var bookmarks: [ReadingBookmark] {
        store?.bookmarks.filter {
            $0.isHadith && (Hadith.supplicationCollectionIDs.contains(HadithSource(key: $0.source)?.book ?? "")) == supplications
        } ?? []
    }

    private var keys: [String] {
        Array(Set(highlights.map(\.source) + bookmarks.map(\.source))).sorted()
    }

    var body: some View {
        let key = highlights.map(\.id).joined(separator: "|") + ":" + bookmarks.map(\.id).joined(separator: "|") + "-\(retry)"
        SavedList(bookmarkPreviews: bookmarkPreviews, highlights: highlights, bookmarks: bookmarks, canOpen: { rows[$0.source] != nil || introductions[$0.source] != nil },
                  available: { availableHighlights.contains($0.id) })
        { entry in
            if let introduction = introductions[entry.source] {
                HadithIntroductionView(introduction: introduction, reader: reader, highlight: entry.highlight)
            } else if let id = rows[entry.source] {
                HadithDetailView(initialID: id, reader: reader, query: "", orderedFallback: false,
                                 highlight: entry.highlight, supplication: supplications)
            }
        }
        .accessibilityHidden(store?.unavailable != false || loading || failed)
        .allowsHitTesting(store?.unavailable == false && !loading && !failed)
        .overlay {
            if store?.unavailable != false || loading || failed {
                ZStack {
                    Color.groupedBackground.ignoresSafeArea()
                    Group {
                        if store?.unavailable != false {
                            ContentUnavailableView {
                                Label("Saved unavailable", systemImage: "exclamationmark.triangle")
                            } actions: { Button("Try again") { store?.reopen() } }
                        } else if loading {
                            ProgressView()
                        } else if failed {
                            HadithLoadError(supplications: supplications) { Task { await assets?.refresh(); retry += 1 } }
                        }
                    }
                }
            }
        }
        .readingBackground()
        .navigationTitle("Saved")
        .task(id: key) {
            guard failed || loadedKey != key else { return }
            // After the first load, refresh in place, so the list and VoiceOver's place in it stay put.
            if loadedKey == nil {
                loading = true
            }
            failed = false
            do {
                let resolved = try await Self.resolve(keys, highlights: highlights, reader: reader)
                try Task.checkCancellation()
                rows = resolved.rows
                bookmarkPreviews = resolved.previews
                introductions = resolved.introductions
                availableHighlights = resolved.available
                loading = false
                loadedKey = key
            } catch is CancellationError {
            } catch {
                if !Task.isCancelled {
                    assets?.invalidateValidation()
                    loading = false; failed = true
                }
            }
        }
    }

    /// Finds where each saved item opens and which highlights still match their text. Parsing
    /// book-length introductions and narrations is too slow for the main actor.
    @concurrent private nonisolated static func resolve(_ keys: [String], highlights: [ReadingHighlight], reader: HadithReader) async throws -> Resolved {
        var resolved = Resolved()
        for key in keys {
            try Task.checkCancellation()
            if key.hasPrefix(HadithIntroduction.highlightPrefix) {
                guard let introduction = try await reader.introduction(book: String(key.dropFirst(HadithIntroduction.highlightPrefix.count))) else { continue }
                resolved.introductions[key] = introduction
                let blocks = introduction.highlightBlocks
                for highlight in highlights where highlight.source == key && highlight.isAvailable(in: blocks) {
                    resolved.available.insert(highlight.id)
                }
                continue
            }
            guard let source = HadithSource(key: key), let id = try await reader.resolve(source) else { continue }
            let narration = try await reader.detail(id: id).narration
            resolved.rows[key] = id
            var blocks = narration.highlightBlocks
            if let start = narration.layout?.matn, let arabic = blocks["arabic"] {
                resolved.previews[key] = String((arabic as NSString).substring(from: start).prefix(260))
            }
            if narration.isSupplication {
                for translation in try await reader.translations(id: id) {
                    blocks[translation.block] = HighlightTextContent.canonical(HadithText.markdown(translation.text))
                }
            }
            for highlight in highlights where highlight.source == key && highlight.isAvailable(in: blocks) {
                resolved.available.insert(highlight.id)
            }
        }
        return resolved
    }
}

extension Hadith {
    var highlightBlocks: [String: String] {
        var blocks = ["arabic": HighlightTextContent.canonical(arabicDisplay),
                      "english": HighlightTextContent.canonical(englishDisplay),
                      "englishNarrator": HighlightTextContent.canonical(narratorDisplay)]
        if let translation {
            blocks[translation.block] = HighlightTextContent.canonical(HadithText.markdown(translation.text))
        }
        return blocks
    }
}

/// Native search scope bar for the library; a single book has nothing to scope.
private struct HadithSearchField: ViewModifier {
    let enabled: Bool
    @Binding var text: String
    @Binding var presented: Bool
    let scopes: Bool
    @Binding var group: HadithBookGroup?

    func body(content: Content) -> some View {
        if enabled {
            content
                .searchable(text: $text, isPresented: $presented, placement: .alwaysVisible, prompt: "Search Hadith")
                .searchHistory($text, area: .hadith)
                .modifier(HadithGroupScopes(enabled: scopes, group: $group))
        } else {
            content
        }
    }
}

private struct HadithGroupScopes: ViewModifier {
    let enabled: Bool
    @Binding var group: HadithBookGroup?

    func body(content: Content) -> some View {
        if enabled {
            content.searchScopes($group, activation: .onSearchPresentation) {
                Text("All").tag(HadithBookGroup?.none)
                ForEach(HadithBookGroup.allCases) { group in
                    Text(group.title).tag(Optional(group))
                }
            }
        } else {
            content
        }
    }
}
