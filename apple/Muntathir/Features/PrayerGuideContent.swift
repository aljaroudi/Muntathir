import Foundation

/// The Learn to Pray lessons, recitations and 3D figure from the essential `prayer-guide` asset pack.
struct PrayerGuideContent: Sendable {
    let lessons: [String: [PrayerGuideStep]]
    /// Step label → recitation clip name (`prayer-<name>.m4a`).
    let clips: [String: String]
    let directory: URL

    var figureURL: URL {
        directory.appending(path: "PrayerFigure.usdz")
    }

    func clipURL(for step: String) -> URL? {
        clips[step].map { directory.appending(path: "prayer-\($0).m4a") }
    }

    init(directory: URL) throws {
        let decoder = JSONDecoder()
        do {
            lessons = try decoder.decode([String: [PrayerGuideStep]].self,
                                         from: Data(contentsOf: directory.appending(path: "PrayerLessons.json")))
            clips = try decoder.decode([String: String].self, from: Data(contentsOf: directory.appending(path: "PrayerAudio.json")))
        } catch {
            throw HadithDatabaseError.incompatible
        }
        self.directory = directory
        let fm = FileManager.default
        guard !lessons.isEmpty, fm.fileExists(atPath: figureURL.path),
              clips.keys.allSatisfy({ clipURL(for: $0).map { fm.fileExists(atPath: $0.path) } ?? false })
        else { throw HadithDatabaseError.incompatible }
    }
}

/// Reads the `PrayerGuide` folder of the `prayer-guide` pack; installing checks every file the lessons use.
actor PrayerGuideReader: LibraryPackReader {
    private(set) var content: PrayerGuideContent?

    func install(_ url: URL?) throws {
        content = nil
        guard let url else { return }
        content = try PrayerGuideContent(directory: url)
    }

    func replace(_ destination: URL, with staged: URL) throws {
        content = nil
        let fm = FileManager.default
        // A folder can't be renamed over a non-empty one; swap it in place instead.
        if fm.fileExists(atPath: destination.path) {
            _ = try fm.replaceItemAt(destination, withItemAt: staged)
        } else {
            try fm.moveItem(at: staged, to: destination)
        }
        try install(destination)
    }
}
