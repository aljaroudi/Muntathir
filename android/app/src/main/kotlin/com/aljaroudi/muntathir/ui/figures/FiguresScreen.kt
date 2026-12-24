package com.aljaroudi.muntathir.ui.figures

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.ListItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.aljaroudi.muntathir.R
import com.aljaroudi.muntathir.core.figures.Figure
import com.aljaroudi.muntathir.core.figures.FigureLibrary
import com.aljaroudi.muntathir.data.FigureLoad
import com.aljaroudi.muntathir.ui.components.EmptyState
import com.aljaroudi.muntathir.ui.components.InlineProgress
import com.aljaroudi.muntathir.ui.components.PinnedSearchLayout
import com.aljaroudi.muntathir.ui.components.ScreenScaffold
import com.aljaroudi.muntathir.ui.components.SearchField
import com.aljaroudi.muntathir.ui.components.currentLocale
import com.aljaroudi.muntathir.ui.navigation.FigurePickerRoute
import com.aljaroudi.muntathir.ui.navigation.FigureProfileRoute
import com.aljaroudi.muntathir.ui.navigation.Route
import com.aljaroudi.muntathir.ui.quran.recentSearches
import java.util.Locale

/** Swift `FigureBrowser` (list pane): a section per browser group, with search and recent searches. */
@Composable
fun FiguresScreen(
    open: (Route) -> Unit,
    onBack: (() -> Unit)?,
    viewModel: FiguresViewModel = hiltViewModel(),
) {
    val load by viewModel.library.collectAsStateWithLifecycle()
    val query by viewModel.query.collectAsStateWithLifecycle()
    val remote by viewModel.remote.collectAsStateWithLifecycle()
    val recent by viewModel.recent.collectAsStateWithLifecycle()
    var focused by remember { mutableStateOf(false) }
    val locale = currentLocale()
    ScreenScaffold(R.string.figures, onBack = onBack) { padding ->
        FigureGate(load, padding) { library ->
            val sections = remote ?: remember(library, query, locale) { library.browserSections(query, locale) }
            PinnedSearchLayout(padding, header = {
                SearchField(
                    query = query,
                    onQuery = viewModel::search,
                    onSubmit = viewModel::submit,
                    placeholder = stringResource(R.string.search),
                    onFocusChange = { focused = it },
                )
            }) { insets ->
                LazyColumn(Modifier.fillMaxSize().testTag("figures-list"), contentPadding = insets) {
                    if (focused && query.isBlank()) {
                        recentSearches(recent, {
                            viewModel.search(it)
                            viewModel.submit()
                        }, viewModel::removeRecent, viewModel::clearRecent)
                    }
                    if (sections.isEmpty()) {
                        item(key = "empty") { EmptyState(stringResource(R.string.no_figures_found)) }
                    }
                    sections.forEachIndexed { index, section ->
                        // Swift sections have no titles; a divider separates the groups.
                        if (index > 0) {
                            item(key = "divider-${section.id}") { HorizontalDivider(Modifier.padding(vertical = 8.dp)) }
                        }
                        items(section.figures, key = { "figure-${it.id}" }) { figure ->
                            FigureRow(
                                figure,
                                locale,
                                child = section.childByMother[figure.id],
                                card = section.id == "infallibles" && query.isBlank() && remote == null,
                                modifier =
                                    Modifier
                                        .clickable {
                                            viewModel.record()
                                            open(FigureProfileRoute(figure.id))
                                        }.testTag("figure-${figure.id}"),
                            )
                        }
                    }
                }
            }
        }
    }
}

/** Swift `ObservanceFigurePicker` (detail pane): the figures of one observance. */
@Composable
fun FigurePickerScreen(
    route: FigurePickerRoute,
    open: (Route) -> Unit,
    onBack: (() -> Unit)?,
    viewModel: FigureLibraryViewModel = hiltViewModel(),
) {
    val load by viewModel.library.collectAsStateWithLifecycle()
    val locale = currentLocale()
    ScreenScaffold(R.string.figures, onBack = onBack) { padding ->
        FigureGate(load, padding) { library ->
            LazyColumn(Modifier.fillMaxSize(), contentPadding = padding) {
                items(route.ids.mapNotNull { library.byID[it] }, key = { it.id }) { figure ->
                    FigureRow(
                        figure,
                        locale,
                        modifier =
                            Modifier
                                .clickable { open(FigureProfileRoute(figure.id)) }
                                .testTag("figure-${figure.id}"),
                    )
                }
            }
        }
    }
}

/** A spinner while the library loads, "Figures unavailable" when it can't, else [content]. */
@Composable
internal fun FigureGate(
    load: FigureLoad,
    padding: PaddingValues,
    content: @Composable (FigureLibrary) -> Unit,
) {
    when (load) {
        FigureLoad.Loading -> InlineProgress(Modifier.padding(padding))
        FigureLoad.Failed -> FiguresUnavailable(padding)
        is FigureLoad.Loaded -> content(load.library)
    }
}

@Composable
internal fun FiguresUnavailable(padding: PaddingValues) {
    EmptyState(stringResource(R.string.figures_unavailable), Modifier.padding(padding))
}

@Composable
private fun FigureRow(
    figure: Figure,
    locale: Locale,
    modifier: Modifier,
    card: Boolean = false,
    child: Figure? = null,
) {
    val title = figure.title(locale)
    val subtitle =
        child?.let { stringResource(R.string.mother_of_x, it.title(locale)) }
            ?: (figure.names(Figure.NameKind.Full, locale) + figure.names(Figure.NameKind.Kunya, locale))
                .firstOrNull { it.isNotBlank() && it != title }
    val artwork = rememberFigureArtwork(figure.id, thumbnail = !card)
    if (card) {
        val shadow =
            with(LocalDensity.current) { Shadow(Color.Black.copy(alpha = 0.65f), Offset(0f, 1.dp.toPx()), 2.dp.toPx()) }
        Box(
            Modifier
                .padding(horizontal = 16.dp, vertical = 6.dp)
                .fillMaxWidth()
                .clip(MaterialTheme.shapes.large)
                .background(Color.DarkGray)
                .then(modifier),
        ) {
            Spacer(Modifier.fillMaxWidth().aspectRatio(16f / 9f))
            artwork?.let {
                Image(
                    it,
                    contentDescription = null,
                    contentScale = ContentScale.Crop,
                    modifier = Modifier.matchParentSize().testTag("figure-card-${figure.id}"),
                )
            }
            Column(
                Modifier
                    .align(Alignment.BottomStart)
                    .fillMaxWidth()
                    .background(
                        Brush.verticalGradient(
                            0f to Color.Transparent,
                            0.32f to Color.Black.copy(alpha = 0.18f),
                            1f to Color.Black.copy(alpha = 0.6f),
                        ),
                    ).padding(start = 16.dp, end = 16.dp, top = 44.dp, bottom = 16.dp),
            ) {
                Text(title, color = Color.White, style = MaterialTheme.typography.titleLarge.copy(shadow = shadow))
                subtitle?.let {
                    Text(
                        it,
                        color = Color.White.copy(alpha = 0.9f),
                        style = MaterialTheme.typography.bodyMedium.copy(shadow = shadow),
                    )
                }
            }
        }
        return
    }
    ListItem(
        leadingContent =
            artwork?.let { image ->
                {
                    Image(
                        image,
                        contentDescription = null,
                        contentScale = ContentScale.Crop,
                        modifier =
                            Modifier
                                .size(44.dp)
                                .clip(MaterialTheme.shapes.small)
                                .testTag("figure-thumbnail-${figure.id}"),
                    )
                }
            },
        headlineContent = { Text(title, style = MaterialTheme.typography.titleMedium) },
        supportingContent = subtitle?.let { { Text(it) } },
        modifier = modifier,
    )
}
