package com.aljaroudi.muntathir.core.sky

import java.time.Instant
import kotlin.math.PI
import kotlin.math.asin
import kotlin.math.cos

internal val Instant.unixSeconds: Double get() = epochSecond + nano / 1e9

data class SolarPosition(
    /** Degrees above the astronomical horizon, before atmospheric refraction. */
    val elevation: Double,
    /** Degrees above the horizon, including NOAA's standard atmospheric refraction. */
    val apparentElevation: Double,
    /** Degrees clockwise from true north. */
    val azimuth: Double,
    val isRising: Boolean,
    /** Sunrise = 0, solar noon = 0.5, sunset = 1; `null` while the sun is below the horizon. */
    val daylightProgress: Double?,
    val arc: Arc?,
) {
    /** The day's elevation curve, so the drawn path passes through the sun. */
    data class Arc(
        val base: Double,
        val amplitude: Double,
        val halfDayAngle: Double,
    ) {
        fun elevation(progress: Double): Double {
            val hourAngle = (progress.coerceIn(0.0, 1.0) * 2 - 1) * halfDayAngle
            return asin((base + amplitude * cos(hourAngle)).coerceIn(-1.0, 1.0)) * 180 / PI
        }
    }

    companion object {
        /** NOAA/Meeus: https://gml.noaa.gov/grad/solcalc/calcdetails.html. `null` for invalid input. */
        fun calculate(
            instant: Instant,
            latitude: Double,
            longitude: Double,
        ): SolarPosition? {
            val sun = uniffi.muntathir_core.solarPosition(instant.unixSeconds, latitude, longitude) ?: return null
            val arc = sun.halfDay?.let { Arc(sun.base, sun.amplitude, it) }
            return SolarPosition(sun.elevation, sun.apparent, sun.azimuth, sun.rising, sun.progress, arc)
        }
    }
}
