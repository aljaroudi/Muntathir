package com.aljaroudi.muntathir.ui.literature

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.ExpandLess
import androidx.compose.material.icons.outlined.ExpandMore
import androidx.compose.material.icons.outlined.FilterList
import androidx.compose.material3.Badge
import androidx.compose.material3.BadgedBox
import androidx.compose.material3.Checkbox
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ListItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.PrimaryTabRow
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Tab
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.dp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.aljaroudi.muntathir.R
import com.aljaroudi.muntathir.core.figures.FigureLibrary
import com.aljaroudi.muntathir.core.literature.Poem
import com.aljaroudi.muntathir.core.literature.PoemFilters
import com.aljaroudi.muntathir.core.literature.authorKeys
import com.aljaroudi.muntathir.core.text.QuranSearchText
import com.aljaroudi.muntathir.core.text.SearchMatch
import com.aljaroudi.muntathir.data.library
import com.aljaroudi.muntathir.ui.components.SearchField
import com.aljaroudi.muntathir.ui.components.currentLocale
import com.aljaroudi.muntathir.ui.figures.FigureLibraryViewModel
import com.aljaroudi.muntathir.ui.theme.MuntathirTheme
import dagger.hilt.android.lifecycle.HiltViewModel
import java.text.Collator
import java.util.Locale
import javax.inject.Inject

@HiltViewModel
class LiteratureViewModel
    @Inject
    constructor(
        saved: SavedStateHandle,
    ) : ViewModel() {
        val query = saved.getMutableStateFlow("query", "")
        val category = saved.getMutableStateFlow("category", Poem.Category.Ritha)
        val filters = saved.getMutableStateFlow("filters", PoemFilters())
    }

@Composable
internal fun CategoryTabs(
    category: Poem.Category,
    select: (Poem.Category) -> Unit,
) {
    PrimaryTabRow(selectedTabIndex = category.ordinal) {
        Poem.Category.entries.forEach { item ->
            Tab(
                selected = category == item,
                onClick = { select(item) },
                text = { Text(stringResource(if (item == Poem.Category.Ritha) R.string.elegies else R.string.praise)) },
            )
        }
    }
}

@Composable
internal fun LiteratureFilterButton(
    poems: List<Poem>,
    filters: PoemFilters,
    update: (PoemFilters) -> Unit,
) {
    var open by rememberSaveable { mutableStateOf(false) }
    IconButton(onClick = { open = true }) {
        BadgedBox(badge = { if (filters.count > 0) Badge { Text(filters.count.toString()) } }) {
            Icon(Icons.Outlined.FilterList, stringResource(R.string.filters))
        }
    }
    if (open) {
        val store: FigureLibraryViewModel = hiltViewModel()
        val state by store.library.collectAsStateWithLifecycle()
        FilterSheet(poems, state.library, filters, update) { open = false }
    }
}

private enum class Group(
    val title: Int,
) {
    Mentions(R.string.people_mentioned),
    Subjects(R.string.main_subjects),
    Poets(R.string.poets),
}

private fun options(
    group: Group,
    poems: List<Poem>,
    figures: FigureLibrary?,
    locale: Locale,
    unknown: String,
): List<Pair<String, String>> {
    val values =
        if (group == Group.Poets) {
            poems.flatMap { it.authorKeys }.distinct().map { it to it.ifEmpty { unknown } }
        } else {
            poems
                .flatMap { if (group == Group.Mentions) it.mentions else it.subjects }
                .distinctBy { it.filterKey }
                .map { person ->
                    val name = person.figureID?.let { figures?.byID?.get(it)?.title(locale) }
                    person.filterKey to (name ?: person.name ?: person.filterKey)
                }
        }
    return values.sortedWith(compareBy(Collator.getInstance(locale)) { it.second })
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun FilterSheet(
    poems: List<Poem>,
    figures: FigureLibrary?,
    filters: PoemFilters,
    update: (PoemFilters) -> Unit,
    dismiss: () -> Unit,
) {
    val locale = currentLocale()
    val unknown = stringResource(R.string.unknown_poet)
    var expanded by rememberSaveable { mutableStateOf<Group?>(null) }
    var query by rememberSaveable(expanded) { mutableStateOf("") }
    val choices =
        remember(poems, figures, locale, expanded) {
            expanded?.let { options(it, poems, figures, locale, unknown) }.orEmpty()
        }
    val matches =
        remember(choices, query) {
            val terms = QuranSearchText.queryTerms(query)
            choices.filter { terms.isEmpty() || SearchMatch.ranges(it.second, terms).isNotEmpty() }
        }
    ModalBottomSheet(
        onDismissRequest = dismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
    ) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            TextButton(
                onClick = { update(PoemFilters()) },
                enabled = filters.count > 0,
            ) { Text(stringResource(R.string.reset)) }
            Text(
                stringResource(R.string.filters),
                Modifier.weight(1f),
                style = MaterialTheme.typography.titleLarge,
                textAlign = TextAlign.Center,
            )
            TextButton(onClick = dismiss) { Text(stringResource(R.string.done)) }
        }
        LazyColumn {
            Group.entries.forEach { group ->
                val selected =
                    when (group) {
                        Group.Mentions -> filters.mentions
                        Group.Subjects -> filters.subjects
                        Group.Poets -> filters.authors
                    }
                val open = expanded == group
                stickyHeader(key = group) {
                    ListItem(
                        headlineContent = { Text(stringResource(group.title)) },
                        trailingContent = {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                if (selected.isNotEmpty()) Text(selected.size.toString())
                                Icon(if (open) Icons.Outlined.ExpandLess else Icons.Outlined.ExpandMore, null)
                            }
                        },
                        modifier = Modifier.clickable { expanded = if (open) null else group },
                    )
                }
                if (open) {
                    item(key = "search-$group") {
                        SearchField(query, { query = it }, {}, stringResource(R.string.search))
                    }
                    if (group != Group.Poets && selected.size >= 2) {
                        item(key = "mode-$group") {
                            val mentions = group == Group.Mentions
                            MatchMode(if (mentions) filters.allMentions else filters.allSubjects) { all ->
                                update(
                                    if (mentions) filters.copy(allMentions = all) else filters.copy(allSubjects = all),
                                )
                            }
                        }
                    }
                    if (matches.isEmpty()) {
                        item { Text(stringResource(R.string.no_results), Modifier.padding(16.dp)) }
                    }
                    items(matches, key = { "$group-${it.first}" }) { (key, label) ->
                        val checked = key in selected
                        ListItem(
                            headlineContent = { Text(label) },
                            leadingContent = { Checkbox(checked, onCheckedChange = null) },
                            modifier =
                                Modifier.toggleable(checked, role = Role.Checkbox) {
                                    val next = if (it) selected + key else selected - key
                                    update(
                                        when (group) {
                                            Group.Mentions -> filters.copy(mentions = next)
                                            Group.Subjects -> filters.copy(subjects = next)
                                            Group.Poets -> filters.copy(authors = next)
                                        },
                                    )
                                },
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun MatchMode(
    all: Boolean,
    select: (Boolean) -> Unit,
) {
    SingleChoiceSegmentedButtonRow(Modifier.fillMaxWidth().padding(horizontal = 16.dp)) {
        listOf(false, true).forEachIndexed { index, value ->
            SegmentedButton(
                selected = all == value,
                onClick = { select(value) },
                shape = SegmentedButtonDefaults.itemShape(index, 2),
            ) { Text(stringResource(if (value) R.string.all_of else R.string.any_of)) }
        }
    }
}

@Preview
@Composable
private fun CategoryTabsPreview() {
    MuntathirTheme { CategoryTabs(Poem.Category.Ritha) {} }
}
