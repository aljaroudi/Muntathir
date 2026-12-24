import AVFoundation

/// Movement and recitation share one clock. Empty audio ranges give the figure
/// time to arrive at a posture before the recitation begins.
struct PrayerTimeline {
    struct Segment {
        let start: Double
        let step: PrayerGuideStep
        let hold: Double

        func pose(at time: Double, reduceMotion: Bool) -> Double {
            let posture = step.speakAt ?? step.to
            let elapsed = max(0, time - start)
            let arrival = posture - step.from
            if reduceMotion {
                return elapsed <= arrival + hold ? posture : step.to
            }
            if elapsed < arrival { return step.from + elapsed }
            return min(step.to, posture + max(0, elapsed - arrival - hold))
        }
    }

    let segments: [Segment]
    let audio: AVComposition
    let duration: Double

    func index(at time: Double) -> Int {
        segments.lastIndex { $0.start <= time } ?? 0
    }

    init(steps: [PrayerGuideStep], content: PrayerGuideContent) async throws {
        let composition = AVMutableComposition()
        guard let track = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw HadithDatabaseError.incompatible
        }
        // Tracks hold weak references to their assets. Keep each source alive through insertion.
        var clips: [URL: AVURLAsset] = [:]
        var segments: [Segment] = []
        var cursor = CMTime.zero
        for step in steps {
            try Task.checkCancellation()
            let start = cursor.seconds
            let posture = step.speakAt ?? step.to
            cursor = cursor + CMTime(seconds: posture - step.from, preferredTimescale: 600)
            let hold: CMTime
            if step.phrases.isEmpty {
                hold = step.from == step.to ? CMTime(value: 1, timescale: 1) : .zero
            } else {
                guard let url = content.clipURL(for: step.label) else { throw HadithDatabaseError.incompatible }
                let asset = clips[url] ?? AVURLAsset(url: url)
                clips[url] = asset
                guard let source = try await asset.loadTracks(withMediaType: .audio).first else {
                    throw HadithDatabaseError.incompatible
                }
                let range = try await source.load(.timeRange)
                try withExtendedLifetime(asset) {
                    try track.insertTimeRange(range, of: source, at: cursor)
                }
                hold = range.duration
            }
            segments.append(Segment(start: start, step: step, hold: hold.seconds))
            cursor = cursor + hold + CMTime(seconds: step.to - posture, preferredTimescale: 600)
        }
        self.segments = segments
        duration = cursor.seconds
        audio = composition
    }
}
