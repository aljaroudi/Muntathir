package com.aljaroudi.muntathir.ui.literature

import androidx.compose.foundation.layout.Box
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.PrimaryTabRow
import androidx.compose.material3.Tab
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import com.aljaroudi.muntathir.R
import com.aljaroudi.muntathir.core.figures.FigureLibrary
import com.aljaroudi.muntathir.core.literature.Poem
import com.aljaroudi.muntathir.ui.components.currentLocale
import dagger.hilt.android.lifecycle.HiltViewModel
import java.text.Collator
import javax.inject.Inject

@HiltViewModel
class LiteratureViewModel
    @Inject
    constructor(
        saved: SavedStateHandle,
    ) : ViewModel() {
        val query = saved.getMutableStateFlow("query", "")
        val category = saved.getMutableStateFlow("category", Poem.Category.Ritha)
        val subject = saved.getMutableStateFlow<String?>("subject", null)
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
internal fun AboutMenu(
    poems: List<Poem>,
    figures: FigureLibrary?,
    subject: String?,
    select: (String?) -> Unit,
) {
    val locale = currentLocale()
    val order = figures?.infallibleIDs.orEmpty()
    val names =
        remember(poems, figures, locale) {
            poems
                .flatMap { it.subjects }
                .distinctBy { it.filterKey }
                .map { person ->
                    val name = person.figureID?.let { figures?.byID?.get(it)?.title(locale) }
                    person.filterKey to (name ?: person.name ?: person.filterKey)
                }.sortedWith(
                    compareBy<Pair<String, String>> {
                        order.indexOf(it.first).takeIf { index -> index >= 0 }
                            ?: Int.MAX_VALUE
                    }.thenBy(Collator.getInstance(locale)) { it.second },
                )
        }
    var open by remember { mutableStateOf(false) }
    Box {
        TextButton(onClick = { open = true }) {
            val about = stringResource(R.string.about)
            val selected = names.firstOrNull { it.first == subject }?.second
            Text(if (selected == null) about else "$about · $selected", maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            DropdownMenuItem(
                text = { Text(stringResource(R.string.all)) },
                onClick = {
                    select(null)
                    open = false
                },
            )
            val firstOther = names.indexOfFirst { it.first !in order }
            names.forEachIndexed { index, (key, name) ->
                if (index > 0 && index == firstOther) HorizontalDivider()
                DropdownMenuItem(
                    text = { Text(name) },
                    onClick = {
                        select(key)
                        open = false
                    },
                )
            }
        }
    }
}
