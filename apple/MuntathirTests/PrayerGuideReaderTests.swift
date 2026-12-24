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

    @Test @MainActor func everyLessonLabelHasALocalization() throws {
        let content = try #require(PrayerGuideContent.bundled)
        for steps in content.lessons.values {
            for step in steps {
                #expect(step.localizedLabel?.key == step.label)
            }
        }
    }

    @Test @MainActor func bundlesEveryPrayer() throws {
        let content = try #require(PrayerGuideContent.bundled)
        for prayer in PrayerName.allCases.filter(\.isPrayer) {
            #expect(content.lessons[prayer.rawValue]?.isEmpty == false)
        }
        #expect(content.clipURL(for: "Bow")?.lastPathComponent == "prayer-ruku.m4a")
        #expect(Bundle.main.url(forResource: "PrayerPostures", withExtension: "pdf") != nil)
    }

    @Test func playbackCoversEveryPrayer() async throws {
        let content = try #require(PrayerGuideContent.bundled)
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
}
