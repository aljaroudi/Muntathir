import Foundation

/// Reads `figures.json` from the essential `figures` asset pack. Installing parses the whole library, so a pack
/// this app version can't read is rejected before it replaces a working copy.
actor FigureReader: LibraryPackReader {
    private(set) var library: FigureLibrary?

    func install(_ url: URL?) throws {
        library = nil
        guard let url else { return }
        let data = try Data(contentsOf: url)
        do {
            library = try FigureLibrary(data: data, events: FigureLibrary.bundledEvents)
        } catch {
            // Malformed or unreadable data (`FigureLibrary.Failure`, `DecodingError`) needs a newer pack or app.
            throw HadithDatabaseError.incompatible
        }
    }

    func replace(_ destination: URL, with staged: URL) throws {
        library = nil
        guard rename(staged.path, destination.path) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        try install(destination)
    }
}
