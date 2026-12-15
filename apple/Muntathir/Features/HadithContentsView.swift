import SwiftUI

struct HadithContentsView: View {
    let book: HadithCollection
    let reader: HadithReader
    var restoredState: HadithSessionState?

    var body: some View {
        HadithView(reader: reader, initialRequest: HadithRequest(collectionID: book.id), restoredState: restoredState)
    }
}

/// Loads a book a route opened by ID, like the book selected in the Hadith split's sidebar.
struct HadithBookDestination: View {
    let id: String
    let reader: HadithReader
    @Environment(\.hadithSession) private var session
    @State private var book: HadithCollection?
    @State private var failed = false

    var body: some View {
        Group {
            if let book {
                // The session's own book reopens the chapter and narration that were open.
                HadithContentsView(book: book, reader: reader,
                                   restoredState: session?.state.request.collectionID == id ? session?.state : nil)
            } else if failed {
                HadithLoadError { Task { await load() } }
            } else {
                ProgressView()
            }
        }
        .task(id: id) { await load() }
    }

    private func load() async {
        failed = false
        do {
            book = try await reader.catalog().first { $0.id == id }
            failed = book == nil
        } catch {
            if !Task.isCancelled {
                failed = true
            }
        }
    }
}
