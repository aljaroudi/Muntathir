package com.aljaroudi.muntathir.ui.calendar

import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.test.assertHasNoClickAction
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsNotSelected
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.test.platform.app.InstrumentationRegistry
import com.aljaroudi.muntathir.core.calendar.CalendarEngine
import com.aljaroudi.muntathir.core.calendar.CalendarTargets
import com.aljaroudi.muntathir.core.calendar.EventLibrary
import com.aljaroudi.muntathir.core.calendar.IslamicEvent
import com.aljaroudi.muntathir.core.figures.FigureLibrary
import com.aljaroudi.muntathir.data.FigureStore
import com.aljaroudi.muntathir.ui.navigation.FigurePickerRoute
import com.aljaroudi.muntathir.ui.navigation.FigureProfileRoute
import com.aljaroudi.muntathir.ui.navigation.Route
import com.aljaroudi.muntathir.ui.theme.MuntathirTheme
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import java.time.LocalDate
import java.time.ZoneId

class CalendarTest {
    @get:Rule val compose = createComposeRule()

    private val engine = CalendarEngine(ZoneId.of("Asia/Riyadh"))
    private val now = engine.startOfDay(LocalDate.of(2026, 11, 17)).plusSeconds(36_000)
    private val library = EventLibrary.bundled()

    @Test
    fun sameDayEventsOpenOnlyTheirOwnDestination() {
        val assets = InstrumentationRegistry.getInstrumentation().targetContext.assets
        val figures = FigureLibrary(FigureStore.read(assets), emptyList())
        val ids = figures.byID.keys.take(2)
        val day = engine.resolve(now)

        fun event(
            id: String,
            links: List<String>,
        ) = IslamicEvent(id, day.month.month, day.day, mapOf("en" to id), linkedFigureIDs = links)

        val events = EventLibrary(listOf(event("one", ids.take(1)), event("both", ids), event("plain", emptyList())))
        val opened = mutableListOf<Route>()
        compose.setContent {
            MuntathirTheme {
                CalendarContent(
                    CalendarUi(now, engine, emptyList(), events, figures),
                    onBack = null,
                    open = { opened.add(it) },
                )
            }
        }
        compose.onNodeWithTag(CalendarTargets.dayID(day.month, day.day)).assertHasNoClickAction()
        compose.onNodeWithTag("observance-plain").assertHasNoClickAction()
        compose.onNodeWithTag("observance-one").performClick()
        compose.runOnIdle { assertEquals(listOf(FigureProfileRoute(ids.first())), opened) }
        compose.onNodeWithTag("observance-both").performClick()
        compose.runOnIdle { assertEquals(listOf(FigureProfileRoute(ids.first()), FigurePickerRoute(ids)), opened) }
    }

    @Test
    fun highlightMovesAtMaghribAndChangesLabelOnlyAtFajr() {
        val clock = mutableStateOf(now)
        val empty = EventLibrary(emptyList())
        compose.setContent {
            MuntathirTheme {
                CalendarContent(CalendarUi(clock.value, engine, emptyList(), empty), onBack = null)
            }
        }

        fun check(
            hours: Long,
            offset: Long,
            label: String,
        ) {
            compose.runOnIdle { clock.value = now.plusSeconds(hours * 3600) }
            val day = engine.resolve(engine.localDate(now).plusDays(offset))
            compose.onNodeWithTag(CalendarTargets.dayID(day.month, day.day)).assertIsDisplayed()
            compose.onNodeWithTag("calendar-today-badge").assertTextEquals(label)
        }
        check(0, 0, "Today")
        check(8, 1, "Tonight")
        check(14, 1, "Tonight")
        check(19, 1, "Today")
    }

    @Test
    fun opensOnCurrentDayAndJumpsToPickedDay() {
        compose.setContent {
            MuntathirTheme {
                CalendarContent(
                    CalendarUi(now, engine, emptyList(), library),
                    onBack = null,
                )
            }
        }
        val next = engine.resolve(library.nextEventDate(engine.localDate(now), engine)!!)
        compose.onNodeWithTag(CalendarTargets.dayID(next.month, next.day)).assertIsDisplayed()
        compose.onNodeWithTag("calendar-countdown").assertIsDisplayed()

        // Jump to the first day of Ramadan: the list scrolls to its first event day on or after it.
        compose.onNodeWithTag("calendar-jump").performClick()
        val ramadan = next.month.copy(month = 9)
        repeat(ramadan.index - next.month.index) {
            compose.onNodeWithTag("calendar-month-title").assertIsDisplayed()
            compose
                .onNode(
                    androidx.compose.ui.test
                        .hasContentDescriptionExactly("Next month"),
                ).performClick()
        }
        compose.onNodeWithTag("calendar-day-${ramadan.year}-9-1").performScrollTo().performClick()
        val days = library.events.filter { it.month == 9 }.map { it.day }
        val target = CalendarTargets.jumpTarget(engine.resolve(engine.start(ramadan)), days, engine)
        compose.waitUntil(5_000) {
            compose
                .onAllNodes(
                    androidx.compose.ui.test
                        .hasTestTag(target),
                ).fetchSemanticsNodes()
                .isNotEmpty()
        }
        compose.onNodeWithTag(target).assertIsDisplayed()
        compose.onNodeWithTag("calendar-jump").performClick()
        compose.onNodeWithTag("calendar-day-${ramadan.year}-9-1").assertIsSelected()
        androidx.test.espresso.Espresso
            .pressBack()
        compose.onNodeWithTag("calendar-today").performClick()
        compose.onNodeWithTag("calendar-jump").performClick()
        val today = engine.resolve(now)
        compose
            .onNodeWithTag(
                "calendar-day-${today.month.year}-${today.month.month}-${today.day}",
            ).assertIsNotSelected()
    }
}
