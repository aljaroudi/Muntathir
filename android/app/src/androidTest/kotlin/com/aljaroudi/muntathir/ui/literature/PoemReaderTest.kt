package com.aljaroudi.muntathir.ui.literature

import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsOn
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.isDisplayed
import androidx.compose.ui.test.isPopup
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performFirstLinkClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.unit.Density
import androidx.test.espresso.Espresso
import androidx.test.platform.app.InstrumentationRegistry
import com.aljaroudi.muntathir.R
import com.aljaroudi.muntathir.core.literature.Poem
import com.aljaroudi.muntathir.core.literature.PoemFilters
import com.aljaroudi.muntathir.ui.reader.LocalShowArabicDiacritics
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import java.util.Locale

@OptIn(ExperimentalTestApi::class)
class PoemReaderTest {
    @get:Rule val compose = createComposeRule()

    private val poem by lazy {
        InstrumentationRegistry
            .getInstrumentation()
            .context.assets
            .open("bilingual-poem.json")
            .bufferedReader()
            .use { Json.decodeFromString<Poem>(it.readText()) }
    }

    @Test
    fun selectsMultiplePeopleAndResetsFilters() {
        val app = InstrumentationRegistry.getInstrumentation().targetContext
        var filters by mutableStateOf(PoemFilters())
        compose.setContent { FilterSheet(listOf(poem), null, filters, { filters = it }) {} }
        compose.onNodeWithText(app.getString(R.string.people_mentioned)).performClick()
        compose.onNodeWithText("The traveller").performClick().assertIsOn()
        compose.onNodeWithText(app.getString(R.string.all_of)).assertDoesNotExist()
        compose.onNodeWithText("ali-ibn-abi-talib").performClick()
        compose.onNodeWithText(app.getString(R.string.all_of)).performClick()
        compose.runOnIdle {
            assertEquals(2, filters.count)
            assertEquals(true, filters.allMentions)
            assertEquals(false, filters.allSubjects)
        }
        compose.onNodeWithText(app.getString(R.string.reset)).performClick()
        compose.runOnIdle { assertEquals(PoemFilters(), filters) }
    }

    @Test
    fun opensTheMarkedOccurrenceInWideLayout() {
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) { PoemReader(poem) {} }
        }
        val edition = poem.editions.first()
        compose.onNodeWithText(edition.runs.joinToString("") { it.text }).performFirstLinkClick()
        compose.onNode(isPopup()).assertExists()
        compose.onNodeWithText("ضياء").assertIsDisplayed()
        compose.onNodeWithText("تكرار").assertIsDisplayed()
        compose.onNodeWithText("Word meaning").assertDoesNotExist()
        compose.onNodeWithText("General note").assertDoesNotExist()
    }

    @Test
    fun longExplanationFallsBackToScrollableSheet() {
        val edition = poem.editions.first()
        val notes = edition.notes.toMutableMap()
        notes["word"] = notes.getValue("word").copy(body = "ضياء\n".repeat(100))
        val longPoem = poem.copy(editions = listOf(edition.copy(notes = notes)))
        compose.setContent { PoemReader(longPoem) {} }
        compose.onNodeWithText(edition.runs.joinToString("") { it.text }).performFirstLinkClick()
        compose.waitUntil(5_000) { compose.onAllNodes(hasText("تكرار")).fetchSemanticsNodes().isNotEmpty() }
        compose.waitForIdle()
        compose.onNode(isPopup()).assertDoesNotExist()
        compose.onNodeWithText("تكرار").performScrollTo().assertIsDisplayed()
    }

    @Test
    fun openEditionLinksWithLargeTextAndHiddenMarks() {
        val figures =
            com.aljaroudi.muntathir.core.figures.FigureLibrary(
                com.aljaroudi.muntathir.data.FigureStore
                    .read(InstrumentationRegistry.getInstrumentation().targetContext.assets),
                emptyList(),
            )
        var figure: String? = null
        // The edition picker lives in the screen's app bar; the reader shows whichever edition it's given.
        var language by mutableIntStateOf(0)
        compose.setContent {
            CompositionLocalProvider(
                LocalShowArabicDiacritics provides false,
                LocalDensity provides Density(LocalDensity.current.density, 1.8f),
            ) { PoemReader(poem, figures, language) { figure = it } }
        }
        compose.onNodeWithText("نور\n\nنور علي").performFirstLinkClick()
        compose.waitUntil(5_000) { compose.onAllNodes(hasText("ضياء")).fetchSemanticsNodes().isNotEmpty() }
        compose.onNodeWithText("ضياء").performScrollTo().assertIsDisplayed()
        compose.onNodeWithText("تكرار").performScrollTo().assertIsDisplayed()
        Espresso.pressBack()
        compose.runOnIdle {
            language = poem.editions.indexOfFirst { Locale.forLanguageTag(it.language).language == "en" }
        }
        // The speaker caption before this line also contains profile links.
        val ali = poem.editions[language].runs.indexOfFirst { it.text == "Ali" }
        compose.onNodeWithText("Light for Ali and the traveller", substring = true).performFirstLinkClick {
            (it.item as? LinkAnnotation.Clickable)?.tag == ali.toString()
        }
        compose.waitUntil(5_000) { compose.onNodeWithText("Named in both editions.").isDisplayed() }
        compose
            .onAllNodes(hasText("Imam Ali"))
            .let { it[it.fetchSemanticsNodes().lastIndex] }
            .performScrollTo()
            .performClick()
        compose.runOnIdle { assertEquals("ali-ibn-abi-talib", figure) }
        compose.onNodeWithText("The traveller").performScrollTo().assertIsDisplayed()
    }
}
