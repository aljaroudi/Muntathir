package com.aljaroudi.muntathir.ui.literature

import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performFirstLinkClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.unit.Density
import androidx.test.espresso.Espresso
import androidx.test.platform.app.InstrumentationRegistry
import com.aljaroudi.muntathir.core.literature.Poem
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
    fun opensTheMarkedOccurrenceInWideLayout() {
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) { PoemReader(poem) {} }
        }
        val edition = poem.editions.first()
        compose.onNodeWithText(edition.runs.joinToString("") { it.text }).performFirstLinkClick()
        compose.onNodeWithText("Word meaning").assertIsDisplayed()
        compose.onNodeWithText("General note").assertIsDisplayed()
    }

    @Test
    fun openEditionLinksWithLargeTextAndHiddenMarks() {
        val figures =
            InstrumentationRegistry
                .getInstrumentation()
                .targetContext.assets
                .open("figures/figures.json")
                .bufferedReader()
                .use {
                    com.aljaroudi.muntathir.core.figures
                        .FigureLibrary(it.readText(), emptyList())
                }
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
        compose.waitUntil(5_000) { compose.onAllNodes(hasText("Word meaning")).fetchSemanticsNodes().isNotEmpty() }
        compose.onNodeWithText("Word meaning").performScrollTo().assertIsDisplayed()
        compose.onNodeWithText("General note").performScrollTo().assertIsDisplayed()
        Espresso.pressBack()
        compose.runOnIdle {
            language = poem.editions.indexOfFirst { Locale.forLanguageTag(it.language).language == "en" }
        }
        compose.onNodeWithText("Light\n\nLight for Ali and the traveller").performFirstLinkClick()
        compose.onNodeWithText("Named in both editions.").assertIsDisplayed()
        compose
            .onAllNodes(hasText("Imam Ali"))
            .let { it[it.fetchSemanticsNodes().lastIndex] }
            .performScrollTo()
            .performClick()
        compose.runOnIdle { assertEquals("ali-ibn-abi-talib", figure) }
        compose.onNodeWithText("The traveller").performScrollTo().assertIsDisplayed()
    }
}
