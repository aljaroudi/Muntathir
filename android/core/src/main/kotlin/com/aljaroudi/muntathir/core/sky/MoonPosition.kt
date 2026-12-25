package com.aljaroudi.muntathir.core.sky

import java.time.Instant

/**
 * Approximate lunar ephemeris for the decorative sky.
 * Orbital elements and perturbations: https://www.stjarnhimlen.se/comp/ppcomp.html
 * Angles are degrees; elevation is topocentric and geometric (no refraction).
 */
data class MoonPosition(
    val elevation: Double,
    val azimuth: Double,
    val illuminatedFraction: Double,
    val isWaxing: Boolean,
    /** Schematic rise → transit → set progress using the current declination, not a rise/set forecast. */
    val visibleProgress: Double?,
) {
    companion object {
        fun calculate(
            instant: Instant,
            latitude: Double,
            longitude: Double,
        ): MoonPosition? {
            val moon = uniffi.muntathir_core.lunarPosition(instant.unixSeconds, latitude, longitude) ?: return null
            return MoonPosition(moon.elevation, moon.azimuth, moon.fraction, moon.waxing, moon.progress)
        }
    }
}
