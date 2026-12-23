package com.aljaroudi.muntathir.ui.figures

import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTextClearance
import androidx.compose.ui.test.performTextInput
import com.aljaroudi.muntathir.FakeLocator
import com.aljaroudi.muntathir.MainActivity
import com.aljaroudi.muntathir.MemoryStorage
import com.aljaroudi.muntathir.core.app.AppStorage
import com.aljaroudi.muntathir.core.app.DeviceState
import com.aljaroudi.muntathir.data.StorageModule
import com.aljaroudi.muntathir.location.DeviceLocator
import com.aljaroudi.muntathir.location.LocationModule
import dagger.hilt.android.testing.BindValue
import dagger.hilt.android.testing.HiltAndroidRule
import dagger.hilt.android.testing.HiltAndroidTest
import dagger.hilt.android.testing.UninstallModules
import org.junit.Rule
import org.junit.Test
import org.junit.rules.RuleChain

/** Swift `FiguresUITests`: browse, search, profile, relatives, ancestors, and observance links. */
@HiltAndroidTest
@UninstallModules(StorageModule::class, LocationModule::class)
class FiguresTest {
    private val hilt = HiltAndroidRule(this)
    private val compose = createAndroidComposeRule<MainActivity>()

    @get:Rule
    val rules: RuleChain = RuleChain.outerRule(hilt).around(compose)

    @BindValue @JvmField
    val storage: AppStorage =
        MemoryStorage(device = DeviceState(onboardingCompleted = true, liveLocation = FakeLocator.MECCA))

    @BindValue @JvmField
    val locator: DeviceLocator = FakeLocator()

    private fun waitFor(matcher: SemanticsMatcher) =
        compose.waitUntil(10_000) { compose.onAllNodes(matcher).fetchSemanticsNodes().isNotEmpty() }

    private fun waitFor(tag: String) = waitFor(hasTestTag(tag))

    @Test
    fun browseSearchProfileAndRelative() {
        compose.onNodeWithTag("tab-tools").performClick()
        compose.onNodeWithTag("figures").performClick()
        waitFor("figure-prophet-muhammad")

        fun waitForCard() =
            compose.waitUntil(10_000) {
                compose
                    .onAllNodes(hasTestTag("figure-card-prophet-muhammad"), useUnmergedTree = true)
                    .fetchSemanticsNodes()
                    .isNotEmpty()
            }

        val search = compose.onNodeWithTag("search-field")
        waitForCard()
        search.performTextInput("Hasan")
        waitFor("figure-hasan-ibn-ali")
        search.performTextClearance()
        compose.onNodeWithTag("figures-list").performScrollToNode(hasTestTag("figure-prophet-muhammad"))
        waitForCard()
        search.performTextInput("Hasan")
        waitFor("figure-hasan-ibn-ali")
        compose.waitUntil(10_000) {
            compose
                .onAllNodes(
                    hasTestTag("figure-thumbnail-hasan-ibn-ali"),
                    useUnmergedTree = true,
                ).fetchSemanticsNodes()
                .isNotEmpty()
        }
        compose.onNodeWithTag("figure-thumbnail-hasan-ibn-ali", useUnmergedTree = true).assertIsDisplayed()
        compose.onNodeWithTag("figure-hasan-ibn-ali").performClick()

        // Profile → the father among the relatives.
        waitFor("figure-profile-hasan-ibn-ali")
        waitFor("figure-artwork")
        compose.onNodeWithTag("figure-artwork").assertIsDisplayed()
        val profile = compose.onNodeWithTag("figure-profile-hasan-ibn-ali")
        profile.performScrollToNode(hasTestTag("figure-age"))
        profile.performScrollToNode(hasTestTag("figure-relative-ali-ibn-abi-talib"))
        compose.onNodeWithTag("figure-relative-ali-ibn-abi-talib").performClick()
        waitFor("figure-profile-ali-ibn-abi-talib")
        compose.onNodeWithTag("figure-profile-ali-ibn-abi-talib").performScrollToNode(hasTestTag("figure-ancestors"))
        compose.onNodeWithTag("figure-ancestors").performClick()
        compose.onNodeWithTag("ancestor-abu-talib").performClick()
        waitFor("figure-profile-abu-talib")
    }

    @Test
    fun observanceOpensItsFigures() {
        compose.onNodeWithTag("tab-tools").performClick()
        compose.onNodeWithTag("events").performClick()
        waitFor("events-list")
        compose.onNodeWithTag("events-list").performScrollToNode(hasTestTag("observance-prophet-khadija-marriage"))
        // Rows link once the figures have loaded.
        waitFor(hasTestTag("observance-prophet-khadija-marriage") and hasClickAction())
        // The row can end up under the sticky month header, so activate it like TalkBack rather than tapping.
        compose.onNodeWithTag("observance-prophet-khadija-marriage").performSemanticsAction(SemanticsActions.OnClick)
        waitFor("figure-khadija-bint-khuwaylid")
        compose.onNodeWithTag("figure-prophet-muhammad").assertExists()
        compose.onNodeWithTag("figure-khadija-bint-khuwaylid").performClick()
        waitFor("figure-profile-khadija-bint-khuwaylid")
    }
}
