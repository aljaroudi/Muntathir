package com.aljaroudi.muntathir.core.calendar

import com.aljaroudi.muntathir.core.prayer.WidgetPrayerSettings
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.util.Locale

@Serializable
data class IslamicEvent(
    val id: String,
    val month: Int,
    val day: Int,
    val title: Map<String, String>,
    /** Optional Hijri year (AH). Negative values are before the Hijra. */
    val year: Int? = null,
    @SerialName("figure_ids") private val linkedFigureIDs: List<String>? = null,
) {
    val figureIDs: List<String> get() = linkedFigureIDs.orEmpty()

    fun title(locale: Locale): String {
        val language =
            when (val code = locale.language) {
                "" -> "en"

                "in" -> "id"

                // Legacy ISO code still returned on older Android releases.
                else -> code
            }
        val key = if (language == "zh") "zh-${chineseScript(locale)}" else language
        return title[key] ?: title["en"] ?: id
    }

    private fun chineseScript(locale: Locale): String =
        locale.script.ifEmpty {
            if (locale.country in setOf("TW", "HK", "MO")) "Hant" else "Hans"
        }
}

sealed interface EventTiming {
    data object Today : EventTiming

    data object Tonight : EventTiming

    data class Countdown(
        val duration: Duration,
    ) : EventTiming
}

data class UpcomingEvent(
    val events: List<IslamicEvent>,
    val timing: EventTiming,
)

/** Islamic events from `shared/generated/events.json`. Port of the event half of Swift `ContentLibrary`. */
class EventLibrary(
    val events: List<IslamicEvent>,
) {
    fun events(day: ResolvedDay): List<IslamicEvent> =
        events.filter { it.month == day.month.month && it.day == day.day }

    fun nextEventDate(
        onOrAfter: LocalDate,
        engine: CalendarEngine,
    ): LocalDate? {
        if (events.isEmpty()) return null
        val month = engine.resolve(onOrAfter).month
        return (0..12)
            .asSequence()
            .mapNotNull { offset ->
                engine
                    .days(
                        month.advanced(offset),
                    ).firstOrNull { it >= onOrAfter && events(engine.resolve(it)).isNotEmpty() }
            }.firstOrNull()
    }

    /** Lazy so a widget can stop at its last complete row, even across a Hijri year boundary. */
    fun upcomingEvents(
        onOrAfter: LocalDate,
        engine: CalendarEngine,
    ): Sequence<Pair<LocalDate, IslamicEvent>> =
        generateSequence({ nextEventDate(onOrAfter, engine) }) { nextEventDate(it.plusDays(1), engine) }
            .flatMap { date -> events(engine.resolve(date)).map { date to it } }

    fun upcomingEvent(
        instant: Instant,
        engine: CalendarEngine,
        prayers: WidgetPrayerSettings,
    ): UpcomingEvent? {
        val today = engine.localDate(instant)
        val times = prayers.eventTimes(today, engine.zone)
        val current = times.eventDate(today, instant)
        val eventDate = nextEventDate(current, engine) ?: return null
        val timing =
            if (eventDate == current) {
                if (times.tonight(instant)) EventTiming.Tonight else EventTiming.Today
            } else {
                val opening = prayers.eventTimes(eventDate.minusDays(1), engine.zone).maghrib
                EventTiming.Countdown(Duration.between(instant, opening))
            }
        return UpcomingEvent(events(engine.resolve(eventDate)), timing)
    }

    companion object {
        private val json = Json { ignoreUnknownKeys = true }

        fun decode(text: String) = EventLibrary(json.decodeFromString<List<IslamicEvent>>(text))

        /** Events bundled as a classpath resource. */
        fun bundled(): EventLibrary =
            decode(
                checkNotNull(EventLibrary::class.java.getResourceAsStream("/events.json")) { "Missing events.json" }
                    .use { it.readBytes().decodeToString() },
            )

        /** Events of one Hijri month in day order, keeping source order within a day. Swift `EventsView.events`. */
        fun inMonth(
            month: Int,
            events: List<IslamicEvent>,
        ): List<IslamicEvent> = events.filter { it.month == month }.sortedBy { it.day }
    }
}
