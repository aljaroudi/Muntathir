import Foundation

/// The Learn to Pray lessons and recitations bundled with the app.
struct PrayerGuideContent: Sendable {
    static let bundled = Bundle.main.resourceURL.flatMap { try? PrayerGuideContent(directory: $0) }

    let lessons: [String: [PrayerGuideStep]]
    /// Step label → recitation clip name (`prayer-<name>.m4a`).
    let clips: [String: String]
    let directory: URL

    func clipURL(for step: String) -> URL? {
        clips[step].map { directory.appending(path: "prayer-\($0).m4a") }
    }

    private init(directory: URL) throws {
        let decoder = JSONDecoder()
        lessons = try decoder.decode([String: [PrayerGuideStep]].self,
                                     from: Data(contentsOf: directory.appending(path: "PrayerLessons.json")))
        clips = try decoder.decode([String: String].self, from: Data(contentsOf: directory.appending(path: "PrayerAudio.json")))
        self.directory = directory
    }
}
