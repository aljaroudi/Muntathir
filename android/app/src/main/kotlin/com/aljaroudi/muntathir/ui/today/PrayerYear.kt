package com.aljaroudi.muntathir.ui.today

import com.aljaroudi.muntathir.core.calendar.CalendarEngine
import com.aljaroudi.muntathir.core.calendar.HijriMonth
import com.aljaroudi.muntathir.core.location.SavedLocation
import com.aljaroudi.muntathir.core.prayer.PrayerCalculator
import com.aljaroudi.muntathir.core.prayer.PrayerMethod
import com.aljaroudi.muntathir.core.prayer.PrayerName
import com.aljaroudi.muntathir.core.sky.SolarPosition
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.withContext
import java.time.Instant
import java.time.LocalDate

internal data class PrayerYear(
    val months: List<LocalDate>,
    val times: List<Map<PrayerName, Instant>>,
    val sky: IntArray,
) {
    val start get() = months.first()

    companion object {
        const val ROWS = 144

        suspend fun calculate(
            engine: CalendarEngine,
            place: SavedLocation,
            method: PrayerMethod,
            date: LocalDate,
            hijri: Boolean,
        ): PrayerYear {
            val first = HijriMonth(engine.resolve(date).month.year, 1)
            val months =
                (0..12).map {
                    if (hijri) engine.start(first.advanced(it)) else date.withDayOfYear(1).plusMonths(it.toLong())
                }
            val count = engine.distance(months.first(), months.last())
            val sky = IntArray(count * ROWS)
            val times =
                List(count) { index ->
                    currentCoroutineContext().ensureActive()
                    val day = months.first().plusDays(index.toLong())
                    // Sample local clock times even on daylight-saving transition days.
                    repeat(ROWS) { row ->
                        val instant =
                            day
                                .atStartOfDay()
                                .plusSeconds(row * 600L + 300)
                                .atZone(place.zone)
                                .toInstant()
                        val sun = SolarPosition.calculate(instant, place.latitude, place.longitude)
                        sky[row * count + index] = sun?.skyColor() ?: NIGHT
                    }
                    PrayerCalculator
                        .times(day, place, method)
                        .filter { it.name.isRequired }
                        .associate { it.name to it.time }
                }
            return PrayerYear(months, times, sky)
        }
    }
}

private val NIGHT = 0xff0b122b.toInt()

private fun SolarPosition.skyColor(): Int {
    val twilight = 0xff524e92.toInt()
    val horizon = if (isRising) 0xffee8e87.toInt() else 0xfff9844a.toInt()
    val blue = 0xff5ba4d4.toInt()

    fun blend(
        a: Int,
        b: Int,
        fraction: Double,
    ): Int {
        fun channel(shift: Int): Int {
            val start = (a shr shift) and 255
            val end = (b shr shift) and 255
            return (start + (end - start) * fraction).toInt() shl shift
        }
        return 0xff000000.toInt() or channel(16) or channel(8) or channel(0)
    }
    return when {
        elevation < -18 -> NIGHT
        elevation < -6 -> blend(NIGHT, twilight, (elevation + 18) / 12)
        elevation < 0 -> blend(twilight, horizon, (elevation + 6) / 6)
        elevation < 10 -> blend(horizon, blue, elevation / 10)
        else -> blend(blue, 0xff1e5da8.toInt(), ((elevation - 10) / 40).coerceAtMost(1.0))
    }
}

internal data class YearSelection(
    val date: LocalDate,
    val hijri: Boolean = false,
)

internal data class YearRequest(
    val place: SavedLocation,
    val method: PrayerMethod,
    val engine: CalendarEngine,
    val today: LocalDate,
    val selection: YearSelection?,
)

internal data class YearGraph(
    val request: YearRequest,
    val preview: PrayerYear,
    val detail: PrayerYear?,
)

// Keep the preview and the last opened year of each calendar while scrubbing.
internal fun Flow<YearRequest?>.yearGraphs(): Flow<YearGraph?> =
    flow {
        var source: YearRequest? = null
        val cache = mutableMapOf<Boolean, PrayerYear>()
        var preview: PrayerYear? = null
        collect { request ->
            val previous = source
            if (previous?.place != request?.place || previous?.method != request?.method ||
                previous?.today != request?.today || previous?.engine?.corrections != request?.engine?.corrections
            ) {
                source = request
                cache.clear()
                preview = null
                emit(null)
            }
            if (request == null) return@collect
            val engine = request.engine

            suspend fun load(selection: YearSelection): PrayerYear {
                val cached = cache[selection.hijri]
                if (cached != null && selection.date >= cached.start &&
                    selection.date < cached.months.last()
                ) {
                    return cached
                }
                return withContext(Dispatchers.Default) {
                    PrayerYear.calculate(engine, request.place, request.method, selection.date, selection.hijri)
                }.also { cache[selection.hijri] = it }
            }
            val initial = preview ?: load(YearSelection(request.today)).also { preview = it }
            val detail = request.selection?.let { load(it) }
            emit(YearGraph(request, initial, detail))
        }
    }
