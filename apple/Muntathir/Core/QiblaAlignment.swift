import Foundation

struct QiblaAlignment: Equatable {
    enum Feedback: Equatable {
        case none, gentle, medium, strong, aligned

        var pulse: (intensity: Double, interval: Double)? {
            switch self {
            case .gentle: (0.25, 1)
            case .medium: (0.55, 0.65)
            case .strong: (0.85, 0.35)
            case .none, .aligned: nil
            }
        }
    }

    let error: Double

    init?(bearing: Double, heading: Double) {
        guard bearing.isFinite, heading.isFinite,
              (0 ..< 360).contains(bearing), (0 ..< 360).contains(heading)
        else { return nil }
        error = (bearing - heading + 540).truncatingRemainder(dividingBy: 360) - 180
    }

    func isAligned(previously: Bool) -> Bool {
        // Hysteresis prevents sensor jitter from repeating the success haptic.
        abs(error) <= (previously ? 8 : 5)
    }

    /// Like alignment, a band is left a little past its edge (`previously` is the band before), so compass jitter
    /// at an edge doesn't switch bands back and forth.
    func feedback(aligned: Bool, previously: Feedback = .none) -> Feedback {
        if aligned {
            return .aligned
        }
        for (band, edge) in [(Feedback.strong, 10.0), (.medium, 30), (.gentle, 60)]
            where abs(error) <= edge + (band == previously ? 2 : 0)
        {
            return band
        }
        return .none
    }
}
