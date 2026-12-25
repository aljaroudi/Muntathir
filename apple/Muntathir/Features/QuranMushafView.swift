import SwiftUI

struct QuranMushafView: View {
    @Environment(\.locale) private var locale
    @Environment(\.isSearching) private var isSearching
    @State private var readingViewport: CGSize?
    let surah: QuranSurah
    var initialVerse = 1
    let reader: QuranReader
    var highlight: ReadingHighlight?
    var positionChanged: (Int, Int) -> Void = { _, _ in }
    @State private var translationStore = QuranTranslationStore.shared
    @State private var surahs: [QuranSurah] = []
    @State private var initializationFailed = false
    @State private var initializationRetry = 0
    @State private var initialized = false
    @State private var current: Int?
    @State private var visiblePage: QuranPage?
    @State private var reportedInitialPage = false
    /// The page holding `initialVerse`.
    @State private var initialPage: Int?

    var body: some View {
        Group {
            if initialized {
                GeometryReader { viewport in
                    let height = isSearching ? (readingViewport?.height ?? viewport.size.height) : viewport.size.height
                    // Landscape windows and an unfolded iPhone Duo show facing pages, like a printed mushaf,
                    // when each page is wide enough and tall enough for its 15 lines to stay readable without scrolling.
                    let spreads = (TodayPageGeometry.read(viewport).division.width > 0 || viewport.size.width > viewport.size.height)
                        && viewport.size.width >= minimumPageWidth * 2
                        && (height - Self.pageChrome) / QuranPageLayout.lines >= minimumLineHeight
                    let shown = spreads ? current.map(Self.spreadStart) : current
                    ScrollView(.horizontal) {
                        LazyHStack(spacing: 0) {
                            // Reverse page order without reversing the scroll position's coordinate system.
                            if spreads {
                                ForEach(Self.spreadStarts, id: \.self) { number in
                                    spread(number, shown: shown)
                                        .frame(width: viewport.size.width, height: height)
                                        .id(number)
                                }
                            } else {
                                ForEach((1 ... QuranPage.count).reversed(), id: \.self) { number in
                                    page(number, active: number == shown, shown: shown, inSpread: false)
                                        .frame(width: viewport.size.width, height: height)
                                        .id(number)
                                }
                            }
                        }
                        .scrollTargetLayout()
                    }
                    .scrollTargetBehavior(.viewAligned(limitBehavior: .alwaysByOne))
                    // Spreads scroll by their first page, so the place is kept when the window changes shape.
                    .scrollPosition(id: Binding { shown } set: { page in
                        if page != shown {
                            initialPage = nil
                        }
                        current = page
                    }, anchor: .center)
                    .scrollIndicators(.hidden)
                    // Observe drags on the pager so a child gesture cannot consume the page turn.
                    .trackReading(.quranReading, enabled: visiblePage != nil && !isSearching)
                    .environment(\.layoutDirection, .leftToRight)
                }
                .onGeometryChange(for: CGSize.self) { $0.size } action: { size in
                    // Search moves native toolbar space; retain the reading layout while typing.
                    if !isSearching || readingViewport?.width != size.width {
                        readingViewport = size
                    }
                }
            } else if initializationFailed {
                ContentUnavailableView {
                    Label("Unable to load Quran", systemImage: "exclamationmark.triangle")
                } actions: {
                    Button("Try again") { initializationRetry += 1 }
                }
            } else {
                ProgressView("Loading Quran…").frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .readingBackground()
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    QuranReadingModePicker()
                    QuranTranslationPicker()
                } label: {
                    Label("Reading options", systemImage: "textformat")
                }.accessibilityIdentifier("quran-reading-options")
                    .appTip(.translations)
                    .appTip(.reading)
            }
        }
        .task(id: initializationRetry) {
            guard !initialized else { return }
            if let block = highlight?.block, block != "arabic", translationStore.activeID != block {
                translationStore.select(block)
            }
            surahs = (try? QuranSurah.load()) ?? []
            initializationFailed = false
            do {
                guard let page = try await reader.page(surah: surah.id, verse: initialVerse) else {
                    initializationFailed = true
                    return
                }
                try Task.checkCancellation()
                current = page
                initialPage = page
                initialized = true
            } catch {
                guard !Task.isCancelled else { return }
                initializationFailed = true
                return
            }
        }
    }

    /// Below this, facing pages are too narrow to read, so the window shows one page at a time.
    private let minimumPageWidth: CGFloat = 320
    @ScaledMetric(relativeTo: .body) private var minimumLineHeight = QuranPageLayout.minimumLineHeight
    /// The page's footer and vertical padding around its lines.
    private static let pageChrome: CGFloat = 56

    private static let spreadStarts = Array(stride(from: 1, through: QuranPage.count, by: 2).reversed())

    /// The odd page on the right of the spread that holds `page`.
    private static func spreadStart(_ page: Int) -> Int {
        page - 1 + page % 2
    }

    /// Odd pages sit on the right, facing the next page on the left.
    @ViewBuilder private func spread(_ number: Int, shown: Int?) -> some View {
        let left = page(number + 1, active: false, shown: shown, inSpread: true)
        let right = page(number, active: number == shown, shown: shown, inSpread: true)
        if #available(iOS 27.1, *) {
            // A split arrangement keeps both pages clear of the fold and evens them out as the device folds.
            ArrangementView {
                left.splitArrangementLayoutRatio(0.5)
            } secondary: {
                right
            }
            .arrangementViewStyle(.split.axes(.horizontal))
        } else {
            HStack(spacing: 0) {
                left
                right
            }
        }
    }

    private func page(_ number: Int, active: Bool, shown: Int?, inSpread: Bool) -> some View {
        QuranPageView(number: number, reader: reader, revision: translationStore.revision, surahs: surahs, highlight: highlight, active: active) { page in
            if number == shown {
                visiblePage = page
                reportPosition(page, inSpread: inSpread)
            } else if inSpread, number - 1 == shown, number == initialPage {
                // The verse that opened the reader is on the facing page.
                reportPosition(page, inSpread: inSpread)
            }
        } select: { positionChanged($0.surah, $0.number) }
            .environment(\.layoutDirection, .rightToLeft)
    }

    private func reportPosition(_ page: QuranPage, inSpread: Bool) {
        // Until the person turns the page, the facing page reports the verse that opened the reader.
        if inSpread, page.number == Self.spreadStart(page.number), initialPage == page.number + 1 {
            return
        }
        if !reportedInitialPage {
            reportedInitialPage = true
            if let verse = page.verses.values.first(where: { $0.surah == surah.id && $0.number == initialVerse }) {
                positionChanged(verse.surah, verse.number)
                return
            }
        }
        if let verse = page.verses.min(by: { $0.key < $1.key })?.value {
            positionChanged(verse.surah, verse.number)
        }
    }

    private var title: String {
        guard let page = visiblePage else { return surah.title(locale: locale) }
        let name = surahs.first { $0.id == page.surah }?.title(locale: locale) ?? surah.title(locale: locale)
        return "\(name) · " + String(localized: "Juz \(page.juz)")
    }
}

private struct QuranPageView: View {
    @Environment(\.locale) private var locale
    let number: Int
    let reader: QuranReader
    let revision: Int
    let surahs: [QuranSurah]
    let highlight: ReadingHighlight?
    let active: Bool
    let loaded: (QuranPage) -> Void
    let select: (Ayah) -> Void
    @State private var page: QuranPage?
    @State private var failed = false
    @State private var retry = 0
    /// Counts finished loads, so each one is reported with the current `loaded`.
    @State private var loads = 0

    var body: some View {
        Group {
            if let page {
                VStack(spacing: 0) {
                    QuranPageReader(page: page, surahs: surahs, highlight: highlight, select: select)
                    footer(page)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            } else if failed {
                ContentUnavailableView {
                    Label("Unable to load Quran", systemImage: "exclamationmark.triangle")
                } actions: {
                    Button("Try again") { retry += 1 }
                }
            } else {
                ProgressView()
            }
        }
        .task(id: "\(number)-\(revision)-\(retry)") {
            failed = false
            do {
                let loaded = try await reader.page(number)
                try Task.checkCancellation()
                page = loaded
                loads += 1
            } catch is CancellationError {
            } catch {
                guard !Task.isCancelled else { return }
                page = nil
                failed = true
            }
        }
        .onChange(of: active) { _, active in
            if active, let page {
                loaded(page)
            }
        }
        // Not from the task: its `loaded` is the one from when it started, which doesn't know the page
        // became current while it loaded, so the title and saved position would stay on the previous page.
        .onChange(of: loads) {
            if let page {
                loaded(page)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("quran-page-\(number)")
    }

    private func footer(_ page: QuranPage) -> some View {
        HStack {
            Text("Juz \(page.juz)")
            Spacer()
            if !page.sajdas.isEmpty {
                Image(systemName: "arrow.down.to.line").accessibilityLabel(Text("Prostration"))
            }
            Text(page.number, format: .number).monospacedDigit()
            Spacer()
            Text("Hizb \((page.hizbQuarter + 3) / 4)")
        }
        .font(.caption)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .foregroundStyle(.secondary)
        .frame(height: 40)
    }
}
