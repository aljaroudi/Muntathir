package com.aljaroudi.muntathir.ui.components

import androidx.activity.compose.BackHandler
import androidx.annotation.StringRes
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.calculateEndPadding
import androidx.compose.foundation.layout.calculateStartPadding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.material3.adaptive.currentWindowAdaptiveInfo
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.window.core.layout.WindowSizeClass
import com.aljaroudi.muntathir.R
import com.aljaroudi.muntathir.core.app.AppError
import com.aljaroudi.muntathir.core.calendar.CalendarException

/**
 * A screen with a top app bar. [onBack] adds an Up button; pass `null` on tab roots and in a list-detail pane.
 * While [search] is set the bar is a search field instead: Up and Back close the search.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ScreenScaffold(
    title: String,
    modifier: Modifier = Modifier,
    onBack: (() -> Unit)? = null,
    actions: @Composable RowScope.() -> Unit = {},
    snackbar: SnackbarHostState = remember { SnackbarHostState() },
    search: TopBarSearch? = null,
    artworkBehindBar: Boolean = false,
    content: @Composable (PaddingValues) -> Unit,
) {
    val scroll = TopAppBarDefaults.pinnedScrollBehavior()
    BackHandler(enabled = search != null) { search?.onClose() }
    Scaffold(
        modifier = modifier.nestedScroll(scroll.nestedScrollConnection),
        snackbarHost = { SnackbarHost(snackbar) },
        topBar = {
            val surface = MaterialTheme.colorScheme.surface
            TopAppBar(
                modifier =
                    if (artworkBehindBar) {
                        Modifier.background(
                            Brush.verticalGradient(listOf(surface, surface.copy(alpha = 0.7f), Color.Transparent)),
                        )
                    } else {
                        Modifier
                    },
                colors =
                    if (artworkBehindBar) {
                        TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent)
                    } else {
                        TopAppBarDefaults.topAppBarColors()
                    },
                title = {
                    if (search != null) {
                        TopBarSearchField(search)
                    } else {
                        Text(title, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                },
                navigationIcon = {
                    val up = search?.onClose ?: onBack
                    if (up != null) {
                        IconButton(onClick = up, Modifier.testTag(if (search != null) "close-search" else "up")) {
                            Icon(
                                Icons.AutoMirrored.Filled.ArrowBack,
                                contentDescription =
                                    stringResource(if (search != null) R.string.close_search else R.string.back),
                            )
                        }
                    }
                },
                actions = { if (search != null) TopBarSearchActions(search) else actions() },
                scrollBehavior = scroll,
            )
        },
        content = content,
    )
}

@Composable
fun ScreenScaffold(
    @StringRes title: Int,
    modifier: Modifier = Modifier,
    onBack: (() -> Unit)? = null,
    actions: @Composable RowScope.() -> Unit = {},
    content: @Composable (PaddingValues) -> Unit,
) = ScreenScaffold(stringResource(title), modifier, onBack, actions, content = content)

/** Scaffold insets plus the content's own padding. */
@Composable
operator fun PaddingValues.plus(other: PaddingValues): PaddingValues {
    val direction = LocalLayoutDirection.current
    return PaddingValues(
        start = calculateStartPadding(direction) + other.calculateStartPadding(direction),
        top = calculateTopPadding() + other.calculateTopPadding(),
        end = calculateEndPadding(direction) + other.calculateEndPadding(direction),
        bottom = calculateBottomPadding() + other.calculateBottomPadding(),
    )
}

/** Whether list-detail scenes show two panes; detail screens then hide their Up button. */
@Composable
fun isTwoPane(): Boolean =
    currentWindowAdaptiveInfo().windowSizeClass.isWidthAtLeastBreakpoint(WindowSizeClass.WIDTH_DP_EXPANDED_LOWER_BOUND)

@StringRes
fun AppError.message(): Int =
    when (this) {
        AppError.InvalidPreferences -> {
            R.string.invalid_preferences
        }

        AppError.NotificationsDisabled -> {
            R.string.notifications_are_disabled_enable_them_in_system
        }

        is AppError.Calendar -> {
            when (kind) {
                CalendarException.Kind.ConflictingMonths -> R.string.month_starts_must_preserve_29_or_30_day_months
                CalendarException.Kind.InvalidDate -> R.string.invalid_calendar_date
            }
        }
    }
