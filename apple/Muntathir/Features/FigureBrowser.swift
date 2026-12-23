import CoreImage.CIFilterBuiltins
import SwiftUI

enum FigureRoute: Hashable, Codable {
    case tool(AppTool)
    case browser
    case profile(String)
    case ancestors(String)
    case observance(eventID: String, figureIDs: [String])
    case hadith
    case supplications
    case sermon(id: String, title: String, speakerID: String)
    /// `highlight` is the id of a saved highlight to bring into view, for a passage opened from Saved.
    case sermonPassage(id: String, title: String, speakerID: String, segment: String, edition: String?, query: String, highlight: String? = nil)
    case poem(String)
    /// A poem opened from a matching line in search, in that line's edition.
    case poemLine(id: String, edition: Int, line: Int)
    case sermonsSaved
    case quran(QuranSelection)
    case supplication(id: Int, query: String)
    case supplicationsSaved
    case rulings(RulingsRoute)
    case dictionaryRoot(String)
    case hadithNarration(id: Int, query: String, orderedFallback: Bool)
    case hadithSaved
    case hadithIntroduction(id: Int)
    /// A book's contents, selected in the sidebar of the Hadith split.
    case hadithBook(String)
    /// A search across every Hadith book, the split's "All Books".
    case hadithSearch(query: String)
    /// A route opened from search results, which records the search once its screen appears.
    indirect case opened(FigureRoute, search: String, area: SearchHistory.Area)
}

struct FigureBrowser: View {
    @Environment(\.locale) private var locale
    @State private var library: Result<FigureLibrary, any Error>?
    @State private var query = ""

    @State private var submitted = ""
    @State private var remote: [FigureLibrary.BrowserSection]?
    /// Local matches for `submitted`, filtered once per search instead of on every render.
    @State private var local: [FigureLibrary.BrowserSection] = []

    private struct LocalFilter: Equatable {
        let query: String
        let locale: Locale
    }

    private func refreshLocalMatches() {
        guard case let .success(library) = library else { return }
        local = library.browserSections(matching: submitted, locale: locale)
    }

    var body: some View {
        AdaptiveSplit(restorationKey: "figures", defaultSelection: firstFigure) { selection in
            browser(selection: selection)
        }
    }

    private var firstFigure: FigureRoute? {
        (remote ?? local).first?.figures.first.map { .profile($0.id) }
    }

    private func browser(selection: Binding<FigureRoute?>) -> some View {
        Group {
            switch library {
            case let .success(library):
                let sections = remote ?? local
                AdaptiveList(selection: selection) {
                    ForEach(sections) { section in
                        Section {
                            ForEach(section.figures) { person in
                                #if os(iOS)
                                    let card = section.id == "infallibles" && submitted.isEmpty && remote == nil
                                #else
                                    let card = false
                                #endif
                                AdaptiveLink(route: .profile(person.id), search: (submitted, .figures)) {
                                    FigureBrowserLabel(figure: person, card: card, child: section.childByMother[person.id])
                                }
                                #if os(iOS)
                                .navigationLinkIndicatorVisibility(card ? .hidden : .automatic)
                                .listRowInsets(card ? EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0) : nil)
                                .listRowSeparator(card ? .hidden : .automatic)
                                .listRowBackground(card ? Color.clear : nil)
                                #endif
                                .accessibilityIdentifier("figure-\(person.id)")
                            }
                        }
                    }
                }
                .task(id: submitted) {
                    // Reset here rather than in onChange, which can run after a fast search has already finished.
                    remote = nil
                    guard !submitted.isEmpty, let client = SemanticSearchClient.configured else { return }
                    do {
                        let hits = try await client.search(submitted, kind: "figure")
                        let figures = hits.compactMap { hit -> Figure? in
                            guard case let .figure(id) = hit.reference else { return nil }
                            return library.byID[id]
                        }
                        try Task.checkCancellation()
                        if hits.isEmpty {
                            remote = []
                        } else if !figures.isEmpty {
                            remote = [.init(id: "results", figures: figures)]
                        }
                    } catch {
                        if !Task.isCancelled {
                            remote = nil
                        }
                    }
                }
                .overlay {
                    if sections.isEmpty {
                        ContentUnavailableView("No figures found", systemImage: "person.crop.circle.badge.questionmark")
                    }
                }
            case .failure:
                FiguresUnavailable()
            case nil:
                ProgressView()
            }
        }
        .searchable(text: $query, placement: .alwaysVisible)
        .searchHistory($query, area: .figures)
        .submitsSearch($query, submitted: $submitted)
        .intentSearch(.figures) { query = $0; submitted = $0 }
        .onChange(of: LocalFilter(query: submitted, locale: locale), initial: true) { refreshLocalMatches() }
        .navigationTitle("Figures")
        .task(id: AssetPackUpdates.shared.figures.revision) {
            let loaded = await FigureStore.shared.load()
            // A cancelled load reports a failure that isn't one; the task loads again when the list reappears.
            guard !Task.isCancelled else { return }
            library = loaded
            // Matches come from the library, so a pack that just arrived or updated lists its figures.
            refreshLocalMatches()
        }
    }
}

struct FigureDestination: View {
    let id: String
    var showsAncestors = false
    @State private var library: Result<FigureLibrary, any Error>?

    var body: some View {
        Group {
            switch library {
            case let .success(library):
                if let figure = library.byID[id] {
                    if showsAncestors {
                        FigureAncestors(id: id, library: library)
                    } else {
                        FigureProfile(figure: figure, library: library)
                            .id(figure.id)
                    }
                } else {
                    ContentUnavailableView("Figures unavailable", systemImage: "exclamationmark.triangle")
                }
            case .failure:
                FiguresUnavailable()
            case nil:
                ProgressView()
            }
        }
        .task(id: AssetPackUpdates.shared.figures.revision) {
            let loaded = await FigureStore.shared.load()
            // A cancelled load reports a failure that isn't one; the task loads again when the profile reappears.
            guard !Task.isCancelled else { return }
            library = loaded
        }
    }
}

extension View {
    func figureDestinations(hadithAssets: HadithAssetStore? = nil, supplicationAssets: HadithAssetStore? = nil) -> some View {
        navigationDestination(for: FigureRoute.self) { route in
            FigureRouteView(route: route, hadithAssets: hadithAssets, supplicationAssets: supplicationAssets)
        }
    }
}

/// The screen a route opens, pushed on a stack or shown in a split view's detail column.
struct FigureRouteView: View {
    let route: FigureRoute
    var hadithAssets: HadithAssetStore?
    var supplicationAssets: HadithAssetStore?

    var body: some View {
        switch route {
        case let .tool(tool): ToolDestination(tool: tool)
        case .browser: FigureBrowser()
        case let .profile(id): FigureDestination(id: id).onscreenEntity(FigureEntity.self, id: id)
        case let .ancestors(id): FigureDestination(id: id, showsAncestors: true)
        case let .observance(_, figureIDs): ObservanceFigurePicker(figureIDs: figureIDs)
        case let .sermonPassage(id, title, speakerID, segment, edition, query, highlight):
            SermonDestination(id: id, title: title, speakerID: speakerID, segment: segment, edition: edition, query: query)
                .modifier(SavedHighlightFocus(id: highlight))
        case let .poem(id): PoemDestination(id: id)
        case let .poemLine(id, edition, _): PoemDestination(id: id, edition: edition)
        case .sermonsSaved: SermonsSavedView()
        case let .sermon(id, title, speakerID): SermonDestination(id: id, title: title, speakerID: speakerID)
        case let .quran(selection): QuranSelectionDetail(selection: selection)
        case .hadith:
            if let hadithAssets {
                HadithLibraryView(assets: hadithAssets)
            }
        case .supplications:
            if let supplicationAssets {
                HadithLibraryView(assets: supplicationAssets, supplications: true)
                    .environment(\.hadithAssets, supplicationAssets)
                    .environment(\.hadithSession, nil)
            }
        case let .supplication(id, query):
            if let supplicationAssets {
                HadithDetailView(initialID: id, reader: supplicationAssets.reader, query: query, orderedFallback: false, supplication: true)
                    .environment(\.hadithAssets, supplicationAssets)
                    .environment(\.hadithSession, nil)
            }
        case let .rulings(route):
            RulingsRouteView(route: route)
        case let .dictionaryRoot(root):
            DictionaryEntryView(root: root)
        case let .hadithNarration(id, query, orderedFallback):
            if let hadithAssets {
                HadithDetailView(initialID: id, reader: hadithAssets.reader, query: query, orderedFallback: orderedFallback)
            }
        case .hadithSaved:
            if let hadithAssets {
                HadithSavedView(reader: hadithAssets.reader)
            }
        case let .hadithIntroduction(id):
            if let hadithAssets {
                HadithIntroductionDestination(id: id, reader: hadithAssets.reader)
            }
        case let .hadithBook(id):
            if let hadithAssets {
                HadithBookDestination(id: id, reader: hadithAssets.reader)
            }
        case let .hadithSearch(query):
            if let hadithAssets {
                // Searches beside the library, so it leaves the library's books out and doesn't replace its session.
                HadithView(reader: hadithAssets.reader, initialRequest: HadithRequest(query: query), showsLibrary: false)
                    .environment(\.hadithSession, nil)
            }
        case let .opened(route, search, area):
            FigureRouteView(route: route, hadithAssets: hadithAssets, supplicationAssets: supplicationAssets)
                .recordSearchOnOpen(search, area: area)
        case .supplicationsSaved:
            if let supplicationAssets {
                HadithSavedView(reader: supplicationAssets.reader, supplications: true)
                    .environment(\.hadithAssets, supplicationAssets)
                    .environment(\.hadithSession, nil)
            }
        }
    }
}

struct FigureObservanceRow: View {
    @Environment(\.locale) private var locale
    @State private var ids: [String] = []
    let event: IslamicEvent

    var body: some View {
        Group {
            if ids.count == 1, let id = ids.first {
                NavigationLink(value: FigureRoute.profile(id)) { label }
                    .accessibilityIdentifier("observance-\(event.id)")
            } else if ids.count > 1 {
                NavigationLink(value: FigureRoute.observance(eventID: event.id, figureIDs: ids)) { label }
                    .accessibilityIdentifier("observance-\(event.id)")
            } else {
                label
            }
        }
        // Runs again each time the row scrolls back into view. Clearing the link first would make it blink.
        .task(id: event.figureIDs) {
            guard !event.figureIDs.isEmpty else { ids = []; return }
            let loaded = await FigureStore.shared.load()
            guard !Task.isCancelled else { return }
            let found = (try? loaded.get()).map { library in event.figureIDs.filter { library.byID[$0] != nil } } ?? []
            if found != ids {
                ids = found
            }
        }
    }

    private var label: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: event.title(locale: locale)).font(.body)
            if let year = event.yearText(locale: locale) {
                Text(verbatim: year).font(.caption2).foregroundStyle(.secondary)
            }
        }
    }
}

private struct ObservanceFigurePicker: View {
    @Environment(\.locale) private var locale
    @State private var library: Result<FigureLibrary, any Error>?
    let figureIDs: [String]

    var body: some View {
        Group {
            switch library {
            case let .success(library):
                List(figureIDs.compactMap { library.byID[$0] }) { figure in
                    NavigationLink(value: FigureRoute.profile(figure.id)) {
                        FigureBrowserLabel(figure: figure)
                    }
                    .accessibilityIdentifier("figure-\(figure.id)")
                }
            case .failure:
                FiguresUnavailable()
            case nil:
                ProgressView()
            }
        }
        .navigationTitle("Figures")
        .task(id: AssetPackUpdates.shared.figures.revision) {
            library = await FigureStore.shared.load()
        }
    }
}

/// The essential `figures` pack can still be missing after a network dropout, so offer to fetch it.
private struct FiguresUnavailable: View {
    private let assets = AssetPackUpdates.shared.figures

    var body: some View {
        ContentUnavailableView {
            Label("Figures unavailable", systemImage: "exclamationmark.triangle")
        } description: {
            if assets.state == .incompatible {
                Text("This download needs an update.")
            }
        } actions: {
            switch assets.state {
            case .downloading:
                AssetDownloadProgress(progress: assets.progress, preparing: assets.progress == nil)
                    .frame(maxWidth: 300)
            case .missing, .failed, .incompatible:
                AssetDownloadButton(pack: "figures", retry: assets.state != .missing) {
                    Task { await assets.download() }
                }
                .disabled(assets.busy)
            case .checking, .ready:
                EmptyView()
            }
        }
    }
}

private struct FigureBrowserLabel: View {
    @Environment(\.locale) private var locale
    @State private var thumbnail: CGImage?
    let figure: Figure
    var card = false
    var child: Figure?

    var body: some View {
        let title = figure.title(locale)
        let subtitle = child.map { String(localized: "Mother of \($0.title(locale))", locale: locale) }
            ?? (figure.names(.full, locale: locale) + figure.names(.kunya, locale: locale))
            .first { !$0.isEmpty && $0 != title }
        if card {
            FigureCard(figure: figure, title: title, subtitle: subtitle)
        } else {
            HStack(spacing: 12) {
                if let url = FigureArtwork.url(for: figure.id) {
                    ZStack {
                        if let thumbnail {
                            Image(decorative: thumbnail, scale: 1)
                                .resizable()
                                .scaledToFill()
                        }
                    }
                    .frame(width: 44, height: 44)
                    .clipShape(.rect(cornerRadius: 8))
                    .accessibilityHidden(true)
                    .task(id: url) {
                        thumbnail = await FigureArtwork.load(url, thumbnail: true)
                    }
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: title).font(.headline)
                    if let subtitle {
                        Text(verbatim: subtitle).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.vertical, 3)
        }
    }
}

private struct FigureCard: View {
    let figure: Figure
    let title: String
    let subtitle: String?
    @Environment(\.displayScale) private var scale
    @State private var image: CGImage?

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Color.clear.aspectRatio(16 / 9, contentMode: .fit)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: title).font(.title3.bold())
                if let subtitle {
                    Text(verbatim: subtitle).font(.subheadline).foregroundStyle(.white.opacity(0.9))
                }
            }
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.65), radius: 2, y: 1)
            .fixedSize(horizontal: false, vertical: true)
            .padding(16)
            .padding(.top, 28)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                LinearGradient(stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .black.opacity(0.18), location: 0.32),
                    .init(color: .black.opacity(0.6), location: 1),
                ], startPoint: .top, endPoint: .bottom)
            }
        }
        .background {
            GeometryReader { proxy in
                let width = Int((proxy.size.width * scale).rounded(.up))
                Color(white: 0.2)
                    .overlay {
                        if let image {
                            Image(decorative: image, scale: scale).resizable().scaledToFill()
                        }
                    }
                    .task(id: width) {
                        guard width > 0, let url = FigureArtwork.url(for: figure.id) else { return }
                        let result = await FigureCardRenderer.shared.image(url, width: width)
                        if !Task.isCancelled { image = result }
                    }
            }
        }
        .clipShape(.rect(cornerRadius: 18))
    }
}

private actor FigureCardRenderer {
    static let shared = FigureCardRenderer()
    private let context = CIContext()
    private let cache = NSCache<NSString, CGImage>()

    func image(_ url: URL, width: Int) -> CGImage? {
        let key = "\(url.lastPathComponent)-\(width)" as NSString
        if let image = cache.object(forKey: key) { return image }
        guard !Task.isCancelled, let source = CIImage(contentsOf: url) else { return nil }
        let scale = min(1, CGFloat(width) / source.extent.width)
        let input = source.transformed(by: .init(scaleX: scale, y: scale))
        let bounds = input.extent.integral
        // Core Image's origin is at the bottom. White applies the maximum radius.
        let mask = CIFilter.smoothLinearGradient()
        mask.point0 = CGPoint(x: 0, y: bounds.height * 0.48)
        mask.point1 = .zero
        mask.color0 = .black
        mask.color1 = .white
        let blur = CIFilter.maskedVariableBlur()
        blur.inputImage = input.clampedToExtent()
        blur.mask = mask.outputImage?.cropped(to: bounds)
        blur.radius = Float(bounds.height * 0.009)
        guard let image = context.createCGImage(blur.outputImage ?? input, from: bounds) else { return nil }
        cache.setObject(image, forKey: key, cost: image.bytesPerRow * image.height)
        return image
    }
}

/// Brings a saved highlight into view on a screen opened from Saved, as the store has it now.
private struct SavedHighlightFocus: ViewModifier {
    let id: String?
    @Environment(\.quranUserStore) private var store

    func body(content: Content) -> some View {
        content.environment(\.focusedHighlight, id.flatMap { id in store?.highlights.first { $0.id == id } })
    }
}
