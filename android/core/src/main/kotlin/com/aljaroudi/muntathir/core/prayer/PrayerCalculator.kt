package com.aljaroudi.muntathir.core.prayer

import com.aljaroudi.muntathir.core.location.SavedLocation
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import uniffi.muntathir_core.CalculationMethod
import uniffi.muntathir_core.prayerTimes
import java.time.Instant
import java.time.LocalDate
import uniffi.muntathir_core.qibla as coreBearing

/** Titles are app resources. */
@Serializable
enum class PrayerMethod {
    /** Jafari, Qum (PrayTimes convention). */
    @SerialName("jafari")
    Jafari,

    /** Jafari, Tehran (Institute of Geophysics). */
    @SerialName("tehran")
    Tehran,

    @SerialName("ummAlQura")
    UmmAlQura,
}

/** Display order matches Swift `PrayerName.allCases`. */
@Serializable
enum class PrayerName(
    /** Swift raw value, used in stored settings and notification ids. */
    val id: String,
) {
    @SerialName("imsak")
    Imsak("imsak"),

    @SerialName("fajr")
    Fajr("fajr"),

    @SerialName("sunrise")
    Sunrise("sunrise"),

    @SerialName("dhuhr")
    Dhuhr("dhuhr"),

    @SerialName("asr")
    Asr("asr"),

    @SerialName("sunset")
    Sunset("sunset"),

    @SerialName("maghrib")
    Maghrib("maghrib"),

    @SerialName("isha")
    Isha("isha"),

    @SerialName("midnight")
    Midnight("midnight"),
    ;

    val isRequired: Boolean get() = this == Fajr || this == Dhuhr || this == Maghrib

    val isPrayer: Boolean get() = this == Fajr || this == Dhuhr || this == Asr || this == Maghrib || this == Isha

    fun isVisible(hidden: Set<PrayerName>): Boolean = isRequired || this !in hidden

    companion object {
        val optionalTimes: List<PrayerName> get() = entries.filter { !it.isRequired }
        val notifiable: List<PrayerName> get() = entries.filter { it.isPrayer }
    }
}

data class PrayerMoment(
    val name: PrayerName,
    val time: Instant,
)

object PrayerCalculator {
    /**
     * The nine daily times in [PrayerName] order for [date] at [location] (midnight is omitted when the
     * next day can't be calculated). Empty when the sun doesn't reach the method's angles, never invented.
     */
    fun times(
        date: LocalDate,
        location: SavedLocation,
        method: PrayerMethod,
        imsakMinutes: Int = 10,
    ): List<PrayerMoment> {
        // Display metadata must not suppress astronomical calculations for a valid coordinate.
        if (!location.hasValidCoordinates) return emptyList()
        val calculation =
            when (method) {
                PrayerMethod.Jafari -> CalculationMethod.JAFARI
                PrayerMethod.Tehran -> CalculationMethod.TEHRAN
                PrayerMethod.UmmAlQura -> CalculationMethod.UMM_AL_QURA
            }
        val s =
            prayerTimes(
                Math.toIntExact(date.toEpochDay()),
                location.latitude,
                location.longitude,
                calculation,
                imsakMinutes,
            )
                ?: return emptyList()

        fun moment(
            name: PrayerName,
            seconds: Double,
        ) = PrayerMoment(name, Instant.ofEpochSecond(seconds.toLong()))
        return buildList {
            add(moment(PrayerName.Imsak, s.imsak))
            add(moment(PrayerName.Fajr, s.fajr))
            add(moment(PrayerName.Sunrise, s.sunrise))
            add(moment(PrayerName.Dhuhr, s.dhuhr))
            add(moment(PrayerName.Asr, s.asr))
            add(moment(PrayerName.Sunset, s.sunset))
            add(moment(PrayerName.Maghrib, s.maghrib))
            add(moment(PrayerName.Isha, s.isha))
            s.midnight?.let { add(moment(PrayerName.Midnight, it)) }
        }
    }

    /** Times for the civil day containing [instant] at the location. */
    fun times(
        instant: Instant,
        location: SavedLocation,
        method: PrayerMethod,
        imsakMinutes: Int = 10,
    ) = times(instant.atZone(location.zone).toLocalDate(), location, method, imsakMinutes)

    /** Great-circle bearing to the Kaaba, in degrees from true north. */
    fun qibla(location: SavedLocation): Double = coreBearing(location.latitude, location.longitude) ?: Double.NaN
}
