import AVFoundation
import Foundation
@testable import Muntathir
import SwiftUI
import Testing

struct PrayerGuideReaderTests {
    @Test @MainActor func demonstrationsRepeatForward() {
        #expect(GuideLoop<GuideFrame>.position(elapsed: 1, duration: 2) == 1)
        #expect(GuideLoop<GuideFrame>.position(elapsed: 2.4, duration: 2) == 2)
        #expect(GuideLoop<GuideFrame>.position(elapsed: 2.6, duration: 2) == 0)
        #expect(GuideLoop<GuideFrame>.position(elapsed: 3.6, duration: 2) == 1)
    }

    @Test @MainActor func wudhuIllustrationsCoverEveryStep() {
        #expect(WudhuStep.allCases == [.face, .rightArm, .leftArm, .head, .rightFoot, .leftFoot])
        #expect(WudhuStep.allCases.map(\.artwork) == [
            .wudhuFace, .wudhuArm, .wudhuArm, .wudhuHead, .wudhuFoot, .wudhuFoot,
        ])
        #expect(WudhuStep.allCases.filter(\.mirrored) == [.leftArm, .leftFoot])
        for step in WudhuStep.allCases {
            #expect((step.coverage != nil) == (step != .head))
            #expect(step.stroke.end.y > step.stroke.start.y)
        }
    }

    /// The `prayer-guide` pack's source folder; the simulator can read the checkout.
    private let source = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "AssetPacks/PrayerGuide")

    @Test @MainActor func everyLessonLabelHasALocalization() throws {
        let content = try PrayerGuideContent(directory: source)
        for steps in content.lessons.values {
            for step in steps {
                #expect(step.localizedLabel?.key == step.label)
            }
        }
    }

    @Test func installsThePackFolder() async throws {
        let reader = PrayerGuideReader()
        try await reader.install(source)
        let content = try #require(await reader.content)
        #expect(content.lessons["fajr"]?.isEmpty == false)
        #expect(content.clipURL(for: "Bow")?.lastPathComponent == "prayer-ruku.m4a")
        #expect(Bundle.main.url(forResource: "PrayerPostures", withExtension: "pdf") != nil)
    }

    @Test func playbackCoversEveryPrayer() async throws {
        let content = try PrayerGuideContent(directory: source)
        for steps in content.lessons.values {
            let timeline = try await PrayerTimeline(steps: steps, content: content)
            let duration = try await timeline.audio.load(.duration)
            #expect(abs(duration.seconds - timeline.duration) < 0.01)
            #expect(timeline.segments.count == steps.count)
            #expect(timeline.index(at: 0) == 0)
            #expect(timeline.index(at: timeline.duration) == steps.count - 1)
            let opening = timeline.segments[1]
            #expect(opening.start == 1)
            #expect(opening.hold > 0)
            #expect(opening.pose(at: 1.5, reduceMotion: false) == 21.5)
            #expect(opening.pose(at: 1.5, reduceMotion: true) == 22)
            #expect(opening.pose(at: 2 + opening.hold / 2, reduceMotion: false) == 22)
            #expect(abs(opening.pose(at: 2.5 + opening.hold, reduceMotion: false) - 22.5) < 0.001)
            #expect(timeline.index(at: timeline.segments[2].start) == 2)
        }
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
