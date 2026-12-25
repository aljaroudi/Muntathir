package com.aljaroudi.muntathir.ui.today

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.aljaroudi.muntathir.core.app.AppModel
import com.aljaroudi.muntathir.core.app.AppState
import com.aljaroudi.muntathir.core.calendar.CalendarEngine
import com.aljaroudi.muntathir.core.calendar.EventLibrary
import com.aljaroudi.muntathir.core.calendar.ResolvedDay
import com.aljaroudi.muntathir.core.calendar.UpcomingEvent
import com.aljaroudi.muntathir.core.location.SavedLocation
import com.aljaroudi.muntathir.core.prayer.PrayerCalculator
import com.aljaroudi.muntathir.core.prayer.PrayerMethod
import com.aljaroudi.muntathir.core.prayer.PrayerMoment
import com.aljaroudi.muntathir.core.prayer.PrayerName
import com.aljaroudi.muntathir.core.prayer.WidgetPrayerSettings
import com.aljaroudi.muntathir.core.quran.Ayah
import com.aljaroudi.muntathir.core.quran.DailyAyah
import com.aljaroudi.muntathir.core.sky.MoonPosition
import com.aljaroudi.muntathir.core.sky.SolarArcMarker
import com.aljaroudi.muntathir.core.sky.SolarPosition
import com.aljaroudi.muntathir.data.QuranDatabase
import com.aljaroudi.muntathir.data.QuranTranslations
import com.aljaroudi.muntathir.data.minutes
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import java.time.Clock
import java.time.Instant
import javax.inject.Inject

/** Everything the Today screen shows at one instant. Swift `TodayView`'s per-tick values. */
data class TodayUi(
    val now: Instant,
    val engine: CalendarEngine,
    val day: ResolvedDay,
    val location: SavedLocation?,
    /** Visible times for today, in order. */
    val prayers: List<PrayerMoment>,
    /** The next visible prayer (never Imsak, Sunrise…), today or tomorrow. */
    val next: PrayerMoment?,
    val enabledPrayers: Set<PrayerName>,
    val sun: SolarPosition?,
    val moon: MoonPosition?,
    val markers: List<SolarArcMarker>,
    val event: UpcomingEvent?,
    val ayah: Ayah?,
    val surahNames: Map<Int, String> = emptyMap(),
    /** Prayer times as a sideways-scrolling row of cards (Swift `horizontalPrayerTimes`). */
    val horizontalPrayerTimes: Boolean = true,
    val method: PrayerMethod = PrayerMethod.Jafari,
    val mourning: MourningTheme = MourningTheme.None,
) {
    companion object {
        fun make(
            app: AppState,
            now: Instant,
            library: EventLibrary,
            daily: DailyAyah,
            surahNames: Map<Int, String>,
        ): TodayUi {
            val preferences = app.preferences
            val location = app.location
            val engine = app.engine
            val visible =
                WidgetPrayerSettings(
                    location,
                    preferences.prayerMethod,
                    preferences.hiddenPrayers,
                    preferences.imsakMinutes,
                )
            // Use the full prayer schedule for verse and event boundaries.
            val schedule =
                WidgetPrayerSettings(location, preferences.prayerMethod, emptySet(), preferences.imsakMinutes)
            val prayers =
                location
                    ?.let { place ->
                        PrayerCalculator
                            .times(place.localDate(now), place, preferences.prayerMethod, preferences.imsakMinutes)
                            .filter { preferences.isVisible(it.name) }
                    }.orEmpty()
            val verseDay = DailyAyah.verseDay(now, engine, schedule)
            return TodayUi(
                now = now,
                method = preferences.prayerMethod,
                engine = engine,
                day = engine.resolve(now),
                mourning = MourningTheme.resolve(verseDay.month.month, verseDay.day),
                location = location,
                prayers = prayers,
                next = visible.nextPrayer(now),
                enabledPrayers = preferences.enabledPrayers,
                sun = location?.let { SolarPosition.calculate(now, it.latitude, it.longitude) },
                moon = location?.let { MoonPosition.calculate(now, it.latitude, it.longitude) },
                markers = location?.let { SolarArcMarker.make(prayers, now, it) }.orEmpty(),
                event = library.upcomingEvent(now, engine, schedule),
                ayah = daily.verse(verseDay),
                surahNames = surahNames,
                horizontalPrayerTimes = preferences.horizontalPrayerTimes,
            )
        }
    }
}

private fun SavedLocation.localDate(instant: Instant) = instant.atZone(zone).toLocalDate()

@HiltViewModel
class TodayViewModel
    @Inject
    constructor(
        private val model: AppModel,
        library: EventLibrary,
        quran: QuranDatabase,
        translations: QuranTranslations,
        clock: Clock,
    ) : ViewModel() {
        private val daily = MutableStateFlow(DailyAyah(emptyList()))
        private val names = MutableStateFlow(emptyMap<Int, String>())

        init {
            viewModelScope.launch { names.value = quran.surahNames() }
            // Swift: the selected installed translation also controls the daily ayah.
            viewModelScope.launch {
                translations.state
                    .map { it.activeID to it.revision }
                    .distinctUntilChanged()
                    .collectLatest { (translation, _) -> daily.value = quran.dailyAyah(translation) }
            }
        }

        val state: StateFlow<TodayUi> =
            combine(model.state, clock.minutes(), daily, names) { app, now, daily, names ->
                TodayUi.make(app, now, library, daily, names)
            }.stateIn(
                viewModelScope,
                SharingStarted.WhileSubscribed(5_000),
                TodayUi.make(model.state.value, clock.instant(), library, daily.value, names.value),
            )

        private val visible = MutableStateFlow(false)
        private val selection = MutableStateFlow<YearSelection?>(null)

        internal fun showPreview() {
            visible.value = true
        }

        internal fun selectYear(value: YearSelection?) {
            selection.value = value
        }

        internal val graph =
            combine(state, visible, selection) { today, ready, selected ->
                val place = today.location
                if (!ready || place == null) return@combine null
                val date = today.engine.localDate(today.now)
                YearRequest(place, today.method, today.engine, date, selected)
            }.yearGraphs().stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), null)

        /** Swift `setPrayer`: the screen asks for notification permission before enabling. */
        fun setAlert(
            prayer: PrayerName,
            enabled: Boolean,
            allowed: Boolean,
        ) = viewModelScope.launch { model.setPrayer(prayer, enabled, allowed) }

        fun toggleLayout() =
            viewModelScope.launch {
                model.update { it.copy(horizontalPrayerTimes = !it.horizontalPrayerTimes) }
            }

        fun hide(prayer: PrayerName) =
            viewModelScope.launch {
                model.update {
                    it.copy(
                        hiddenPrayers =
                            it.hiddenPrayers + prayer,
                    )
                }
            }
    }
