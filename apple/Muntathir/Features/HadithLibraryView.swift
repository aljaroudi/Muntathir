import SwiftUI

struct HadithLibraryView: View {
    @Bindable var assets: HadithAssetStore
    var supplications = false
    private var libraryTitle: LocalizedStringKey {
        supplications ? "Supplications" : "Hadith"
    }

    @Environment(\.hadithSession) private var session
    @Environment(\.splitState) private var splitState
    @State private var operation: Task<Void, Never>?
    /// The session the split last showed, so a replaced one, like a narration opened from Siri, reopens in it.
    @State private var shownGeneration: Int?

    /// The session's book, or a search across all books.
    private var sessionContent: FigureRoute {
        guard let state = session?.state else { return .hadithSearch(query: "") }
        return state.request.collectionID.map { .hadithBook($0) } ?? .hadithSearch(query: state.request.query)
    }

    /// Shows a replaced session in the split; its book's contents reopen their own narration.
    private func openSession() async {
        guard let splitState, let session else { return }
        if let shownGeneration, shownGeneration != session.generation {
            splitState.clear()
            splitState.selectContent(sessionContent)
        }
        shownGeneration = session.generation
        let state = session.state
        guard state.request.collectionID == nil, splitState.selection == nil, let source = state.selection,
              let id = try? await assets.reader.resolve(source) else { return }
        splitState.select(.hadithNarration(id: id, query: state.request.query, orderedFallback: false))
    }

    var body: some View {
        if assets.state == .ready {
            if supplications {
                SupplicationsView(reader: assets.reader)
                    .id([assets.revision, session?.generation ?? 0])
            } else {
                // Books in the sidebar, the selected book's chapters and narrations beside them, and the narration in the detail.
                // The session restores what was open, so the split doesn't restore its own selection.
                AdaptiveSplit(restorationKey: "hadith", listPushes: true, restoresSelection: false,
                              placeholder: ("Hadith", "books.vertical"), threeColumn: true, defaultContent: sessionContent)
                { selection in
                    // Beside a split, the library only picks; the middle column keeps the session.
                    HadithView(reader: assets.reader, librarySelection: splitState == nil ? nil : selection)
                        .environment(\.hadithSession, splitState == nil ? session : nil)
                        .id([assets.revision, session?.generation ?? 0])
                }
                // Narrations are opened by row ID, which a new download can change.
                .onChange(of: assets.revision) {
                    splitState?.clear()
                    splitState?.selectContent(sessionContent)
                }
                .task(id: session?.generation) { await openSession() }
            }
        } else {
            ContentUnavailableView {
                Label(libraryTitle, systemImage: "books.vertical")
            } description: {
                switch assets.state {
                case .checking:
                    if supplications {
                        Text("Checking supplications download…")
                    } else {
                        Text("Checking Hadith download…")
                    }
                case .downloading, .installing:
                    EmptyView()
                case .failed:
                    if supplications {
                        Text("Unable to download supplications. Check your connection and try again.")
                    } else {
                        Text("Unable to download Hadith. Check your connection and try again.")
                    }
                case .incompatible:
                    Text("This download needs an update.")
                default:
                    if supplications {
                        Text("Read and search supplications offline.")
                    } else {
                        Text("Read and search Hadith offline.")
                    }
                }
            } actions: {
                if assets.isDownloading {
                    AssetDownloadProgress(progress: assets.downloadProgress, installing: assets.state == .installing,
                                          preparing: assets.preparingDownload, remaining: assets.estimatedRemaining)
                        .frame(maxWidth: 300)
                } else if assets.state == .checking {
                    ProgressView()
                } else {
                    AssetDownloadButton(pack: assets.packID, retry: assets.state != .missing) {
                        operation = Task { await assets.download() }
                    }
                    .disabled(assets.busy)
                    .accessibilityIdentifier(supplications ? "supplications-download" : "hadith-download")
                }
            }
            .navigationTitle(libraryTitle)
            .alert("Unable to finish storage cleanup", isPresented: $assets.storageError) {
                Button("OK", role: .cancel) {}
            } message: { Text(assets.storageErrorMessage) }
            .splitFallbackStack()
        }
    }
}
