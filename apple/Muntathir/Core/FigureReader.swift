import Foundation

/// Reads `figures.json` from the essential `figures` asset pack. Installing parses the whole library, so a pack
/// this app version can't read is rejected before it replaces a working copy.
actor FigureReader: LibraryPackReader {
    private(set) var library: FigureLibrary?

    func install(_ url: URL?) throws {
        library = try url.map(load)
    }

    private func load(_ url: URL) throws -> FigureLibrary {
        let data = try Data(contentsOf: url)
        do {
            return try FigureLibrary(data: data, events: FigureLibrary.bundledEvents)
        } catch {
            // Malformed or unreadable data (`FigureLibrary.Failure`, `DecodingError`) needs a newer pack or app.
            throw HadithDatabaseError.incompatible
        }
    }

    func replace(_ destination: URL, with staged: URL) throws {
        let candidate = try load(staged)
        guard rename(staged.path, destination.path) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        library = candidate
    }
}
