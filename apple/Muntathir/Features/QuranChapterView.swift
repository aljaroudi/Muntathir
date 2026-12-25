import SwiftUI

struct QuranChapterView: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.isSearching) private var isSearching
    @State private var textSizePresented = false
    let surah: QuranSurah
    var initialVerse = 1
    let reader: QuranReader
    var highlight: ReadingHighlight?
    var positionChanged: (Int, Int) -> Void = { _, _ in }
    @State private var visibleVerses: Set<Int> = []
    @Environment(\.locale) private var locale
    @State private var translationStore = QuranTranslationStore.shared
    @State private var verses: [Ayah] = []
    /// The translation `verses` were read with, so rows keep showing it until a replacement loads.
    @State private var versesTranslationID = ""
    /// Counts completed loads, so each one restores the reading position.
    @State private var loads = 0
    @State private var loading = true
    @State private var failed = false
    @State private var retry = 0
    @State private var activatedHighlight = false
    @State private var focusReady = false

    var body: some View {
        ScrollViewReader { proxy in
            List {
                // A reload (such as a new translation) keeps the verses on screen until it finishes.
                if loading, verses.isEmpty {
                    ProgressView("Loading Quran…").frame(maxWidth: .infinity)
                } else if failed {
                    ContentUnavailableView {
                        Label("Unable to load Quran", systemImage: "exclamationmark.triangle")
                    } description: {
                        Text("Please try again.")
                    } actions: {
                        Button("Try again") { retry += 1 }
                    }
                } else {
                    Section {
                        ForEach(verses) { ayah in
                            QuranVerseRow(ayah: ayah, translation: QuranTranslation.catalog.first { $0.id == versesTranslationID })
                                .onGeometryChange(for: Bool.self) { geometry in
                                    let frame = geometry.frame(in: .scrollView)
                                    return frame.maxY > 0 && frame.minY < (geometry.bounds(of: .scrollView)?.height ?? 0)
                                } action: { visible in
                                    if visible {
                                        visibleVerses.insert(ayah.number)
                                    } else {
                                        visibleVerses.remove(ayah.number)
                                    }
                                    if let first = visibleVerses.min() {
                                        positionChanged(surah.id, first)
                                    }
                                }
                                .id(ayah.number)
                                .accessibilityIdentifier("quran-verse-\(ayah.id)")
                        }
                    }
                }
            }
            // `initialVerse` follows the reading position, so this also restores it after a reload.
            .task(id: loads) {
                guard !verses.isEmpty else { return }
                await Task.yield()
                guard !Task.isCancelled else { return }
                if initialVerse != 1 || loads > 1 {
                    proxy.scrollTo(initialVerse, anchor: .top)
                }
                await Task.yield()
                focusReady = true
            }
        }
        .environment(\.focusedHighlight, focusReady ? highlight : nil)
        .readingBackground()
        .trackReading(.quranReading, enabled: !loading && !failed && !verses.isEmpty && !isSearching && !textSizePresented)
        .navigationTitle(surah.title(locale: locale))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    QuranReadingModePicker()
                    QuranTranslationPicker()
                    ReadingSizeMenu(isPresented: $textSizePresented)
                    ArabicDiacriticsToggle()
                } label: {
                    Label("Reading options", systemImage: "textformat")
                }.accessibilityIdentifier("quran-reading-options")
                    .appTip(.translations)
                    .appTip(.reading)
                    .readingSizePresentation(isPresented: $textSizePresented, compact: sizeClass != .regular)
            }
        }
        .task(id: "\(retry)-\(translationStore.revision)") {
            if !activatedHighlight {
                activatedHighlight = true
                if let block = highlight?.block, block != "arabic", translationStore.activeID != block {
                    translationStore.select(block)
                }
            }
            loading = true
            failed = false
            let translationID = translationStore.activeID
            do {
                let loaded = try await reader.verses(surah: surah.id)
                try Task.checkCancellation()
                verses = loaded
                versesTranslationID = translationID
                failed = loaded.isEmpty
                loading = false
                loads += 1
            } catch is CancellationError {
            } catch {
                guard !Task.isCancelled else { return }
                failed = true
                loading = false
            }
        }
    }
}
