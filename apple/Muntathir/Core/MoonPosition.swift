import Foundation

/// Approximate lunar ephemeris for the decorative sky.
/// Orbital elements and perturbations: https://www.stjarnhimlen.se/comp/ppcomp.html
/// Angles exposed here are degrees; elevation is topocentric, geometric (no refraction).
struct MoonPosition: Sendable {
    let elevation: Double
    let azimuth: Double
    let illuminatedFraction: Double
    let isWaxing: Bool
    /// Schematic rise → transit → set progress using the current declination, not a rise/set forecast.
    let visibleProgress: Double?
    /// Screen angle of lunar (≈ celestial) north as seen by the observer, clockwise from the zenith.
    let parallacticAngle: Double

    static func calculate(at date: Date, latitude: Double, longitude: Double) -> Self? {
        guard let moon = lunarPosition(seconds: date.timeIntervalSince1970, latitude: latitude, longitude: longitude) else { return nil }
        return Self(elevation: moon.elevation, azimuth: moon.azimuth, illuminatedFraction: moon.fraction, isWaxing: moon.waxing, visibleProgress: moon.progress, parallacticAngle: moon.parallactic)
    }

    /// Screen angle of the lit limb, clockwise from the zenith: the bearing from the Moon to the Sun across the sky.
    /// Looking at the Moon, larger azimuths lie to the right whichever way the observer faces.
    func brightLimbAngle(toward sun: SolarPosition) -> Double {
        let radians = Double.pi / 180
        let moonAltitude = elevation * radians
        let sunAltitude = sun.elevation * radians
        let separation = (sun.azimuth - azimuth) * radians
        return atan2(cos(sunAltitude) * sin(separation),
                     cos(moonAltitude) * sin(sunAltitude) - sin(moonAltitude) * cos(sunAltitude) * cos(separation)) / radians
    }
}
