import Foundation

struct SolarPosition: Sendable {
    /// Degrees above the astronomical horizon, before atmospheric refraction.
    let elevation: Double
    /// Degrees above the horizon, including NOAA's standard atmospheric refraction.
    let apparentElevation: Double
    /// Degrees clockwise from true north.
    let azimuth: Double
    let isRising: Bool

    /// Sunrise = 0, solar noon = 0.5, sunset = 1; nil while the sun is below the horizon.
    let daylightProgress: Double?

    struct Arc: Sendable {
        let base: Double
        let amplitude: Double
        let halfDayAngle: Double

        func elevation(at progress: Double) -> Double {
            let hourAngle = (min(1, max(0, progress)) * 2 - 1) * halfDayAngle
            return asin(min(1, max(-1, base + amplitude * cos(hourAngle)))) * 180 / .pi
        }
    }

    var arc: Arc?

    static func calculate(at date: Date, latitude: Double, longitude: Double) -> Self? {
        guard let sun = solarPosition(seconds: date.timeIntervalSince1970, latitude: latitude, longitude: longitude) else { return nil }
        let arc = sun.halfDay.map { Arc(base: sun.base, amplitude: sun.amplitude, halfDayAngle: $0) }
        return Self(elevation: sun.elevation, apparentElevation: sun.apparent, azimuth: sun.azimuth, isRising: sun.rising, daylightProgress: sun.progress, arc: arc)
    }
}
