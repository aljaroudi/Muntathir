import CoreGraphics
import Foundation
@testable import Muntathir
import Testing

struct PrayerGuideReaderTests {
    @Test @MainActor func demonstrationsRepeatForward() {
        #expect(GuideLoop<GuideFrame>.position(elapsed: 1, duration: 2) == 1)
        #expect(GuideLoop<GuideFrame>.position(elapsed: 2.4, duration: 2) == 2)
        #expect(GuideLoop<GuideFrame>.position(elapsed: 2.6, duration: 2) == 0)
        #expect(GuideLoop<GuideFrame>.position(elapsed: 3.6, duration: 2) == 1)
    }

    @Test @MainActor func wudhuClipsCoverEveryStep() throws {
        #expect(WudhuStep.allCases == [.face, .rightArm, .leftArm, .head, .rightFoot, .leftFoot])
        #expect(WudhuStep.allCases.map(\.clip) == [0, 1, 1, 2, 3, 3])
        let url = try #require(Bundle.main.url(forResource: "Wudhu", withExtension: "pdf"))
        let pdf = try #require(CGPDFDocument(url as CFURL))
        #expect(pdf.numberOfPages == 4 * 49)
    }

    /// The `prayer-guide` pack's source folder; the simulator can read the checkout.
    private let source = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "AssetPacks/PrayerGuide")

    @Test func installsThePackFolder() async throws {
        let reader = PrayerGuideReader()
        try await reader.install(source)
        let content = try #require(await reader.content)
        #expect(content.lessons["fajr"]?.isEmpty == false)
        #expect(content.clipURL(for: "Bow")?.lastPathComponent == "prayer-ruku.m4a")
        #expect(FileManager.default.fileExists(atPath: content.figureURL.path))
    }

    @Test func rejectsAFolderMissingARecitation() async throws {
        let copy = URL.temporaryDirectory.appending(path: "PrayerGuide-\(UUID().uuidString)")
        try FileManager.default.copyItem(at: source, to: copy)
        defer { try? FileManager.default.removeItem(at: copy) }
        try FileManager.default.removeItem(at: copy.appending(path: "prayer-ruku.m4a"))
        let reader = PrayerGuideReader()
        await #expect(throws: HadithDatabaseError.incompatible) { try await reader.install(copy) }
        #expect(await reader.content == nil)
    }

    @Test func replacesAnInstalledFolder() async throws {
        let root = URL.temporaryDirectory.appending(path: "PrayerGuideSwap-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let destination = root.appending(path: "PrayerGuide")
        let staged = root.appending(path: "staging")
        try FileManager.default.copyItem(at: source, to: destination)
        try FileManager.default.copyItem(at: source, to: staged)
        let reader = PrayerGuideReader()
        try await reader.replace(destination, with: staged)
        #expect(await reader.content?.directory == destination)
        #expect(!FileManager.default.fileExists(atPath: staged.path))
    }
}
