package com.aljaroudi.muntathir.ui.figures

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.aljaroudi.muntathir.R
import com.aljaroudi.muntathir.core.figures.Figure
import com.aljaroudi.muntathir.core.figures.FigureClaimStatus
import com.aljaroudi.muntathir.core.figures.FigureLibrary
import com.aljaroudi.muntathir.core.figures.FigureParentage
import com.aljaroudi.muntathir.ui.components.ScreenScaffold
import com.aljaroudi.muntathir.ui.components.currentLocale
import com.aljaroudi.muntathir.ui.navigation.FigureProfileRoute
import com.aljaroudi.muntathir.ui.navigation.FigureTreeRoute
import com.aljaroudi.muntathir.ui.navigation.Route

@Composable
fun FigureTreeScreen(
    route: FigureTreeRoute,
    open: (Route) -> Unit,
    onBack: (() -> Unit)?,
    viewModel: FigureLibraryViewModel = hiltViewModel(),
) {
    val load by viewModel.library.collectAsStateWithLifecycle()
    val locale = currentLocale()
    var focus by rememberSaveable(route.id) { mutableStateOf(route.id) }
    var choices by rememberSaveable(route.id) { mutableStateOf(hashMapOf<String, String>()) }
    ScreenScaffold(R.string.family_tree, onBack = onBack) { padding ->
        FigureGate(load, padding) { library ->
            val person = library.byID[focus]
            if (person == null) {
                FiguresUnavailable(padding)
                return@FigureGate
            }
            val reports = library.parents[focus].orEmpty().filter { it.isDefault }
            val account = reports.singleOrNull() ?: reports.firstOrNull { it.id == choices[focus] }
            Column(Modifier.padding(padding).fillMaxSize().padding(horizontal = 16.dp)) {
                key(focus) {
                    Column(
                        Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()),
                        horizontalAlignment = Alignment.CenterHorizontally,
                    ) {
                        Column(Modifier.widthIn(max = 660.dp).fillMaxWidth().padding(vertical = 12.dp)) {
                            if (reports.size > 1) {
                                var expanded by remember { mutableStateOf(false) }
                                Column {
                                    TextButton(
                                        onClick = { expanded = true },
                                    ) { Text(stringResource(R.string.choose_a_parentage_report)) }
                                    DropdownMenu(expanded, onDismissRequest = { expanded = false }) {
                                        reports.forEach { report ->
                                            DropdownMenuItem(text = {
                                                Text(
                                                    report.parentIDs
                                                        .mapNotNull {
                                                            library.byID[it]?.title(
                                                                locale,
                                                            )
                                                        }.joinToString(" / "),
                                                )
                                            }, onClick = {
                                                choices = HashMap(choices).apply { put(focus, report.id) }
                                                expanded = false
                                            })
                                        }
                                    }
                                }
                            }

                            Generations(library, person, account, choices) { focus = it }
                        }
                    }
                }
                TextButton(
                    onClick = { open(FigureProfileRoute(focus)) },
                    modifier = Modifier.testTag("tree-view-profile"),
                ) {
                    Text(stringResource(R.string.view_profile))
                }
                if (focus != route.id) {
                    TextButton(
                        onClick = { focus = route.id },
                    ) { Text(stringResource(R.string.back_to_original_figure)) }
                }
            }
        }
    }
}

@Composable
private fun TreeBranch(
    top: Boolean,
    bottom: Boolean,
    content: @Composable () -> Unit,
) {
    val color = MaterialTheme.colorScheme.outlineVariant
    Column(
        Modifier
            .fillMaxWidth()
            .drawBehind {
                val sign = if (layoutDirection == LayoutDirection.Ltr) 1 else -1
                val x = if (sign == 1) 16.dp.toPx() else size.width - 16.dp.toPx()
                val middle = Offset(x, size.height / 2)
                if (top) drawLine(color, Offset(x, 0f), middle, 1.dp.toPx())
                if (bottom) drawLine(color, middle, Offset(x, size.height), 1.dp.toPx())
                drawLine(color, middle, Offset(x + sign * 16.dp.toPx(), middle.y), 1.dp.toPx())
            }.padding(start = 40.dp),
    ) { content() }
}

@Composable
private fun GenerationConnector(pair: Boolean) {
    val color = MaterialTheme.colorScheme.outline
    Canvas(Modifier.fillMaxWidth().height(if (pair) 26.dp else 14.dp)) {
        val width = size.width
        val y = if (pair) size.height / 2 else 0f
        if (pair) {
            drawLine(color, Offset(width / 4, 0f), Offset(width / 4, y), 1.dp.toPx())
            drawLine(color, Offset(width / 4, y), Offset(width * .75f, y), 1.dp.toPx())
            drawLine(color, Offset(width * .75f, 0f), Offset(width * .75f, y), 1.dp.toPx())
        }
        drawLine(color, Offset(width / 2, y), Offset(width / 2, size.height), 1.dp.toPx())
    }
}

@Composable
private fun ChildPair(
    last: Boolean,
    content: @Composable RowScope.() -> Unit,
) {
    val color = MaterialTheme.colorScheme.outline
    Row(
        Modifier
            .fillMaxWidth()
            .drawBehind {
                val x = size.width / 2
                val y = size.height / 2
                drawLine(color, Offset(x, 0f), Offset(x, if (last) y else size.height), 1.dp.toPx())
                drawLine(color, Offset(x - 12.dp.toPx(), y), Offset(x + 12.dp.toPx(), y), 1.dp.toPx())
            }.padding(vertical = 5.dp),
        horizontalArrangement = Arrangement.spacedBy(24.dp),
        verticalAlignment = Alignment.CenterVertically,
        content = content,
    )
}

@Composable
private fun Generations(
    library: FigureLibrary,
    person: Figure,
    account: FigureParentage?,
    choices: Map<String, String>,
    onFocus: (String) -> Unit,
) {
    val locale = currentLocale()
    val focus = person.id

    @Composable fun relative(
        id: String,
        subtitle: String? = null,
        card: Boolean = false,
    ) {
        val name = library.byID[id]?.title(locale) ?: return
        val surface =
            if (card) {
                Modifier.background(MaterialTheme.colorScheme.surfaceContainer, MaterialTheme.shapes.medium)
            } else {
                Modifier
            }
        Column(
            Modifier
                .fillMaxWidth()
                .then(surface)
                .clickable {
                    onFocus(id)
                }.testTag("family-node-$id")
                .padding(horizontal = if (card) 12.dp else 0.dp, vertical = 10.dp),
        ) {
            Text(name, style = MaterialTheme.typography.titleMedium)
            if (subtitle != null) {
                Text(
                    subtitle,
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }
    }
    val stacked = LocalDensity.current.fontScale >= 1.5f
    account?.let { report ->
        @Composable fun parent(id: String) {
            relative(id, stringResource(if (id == report.fatherId) R.string.father else R.string.mother), card = true)
        }
        if (stacked) {
            report.parentIDs.forEachIndexed { index, id ->
                TreeBranch(top = index > 0, bottom = true) { parent(id) }
            }
        } else if (report.parentIDs.isNotEmpty()) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.Bottom) {
                report.parentIDs.forEach { id ->
                    Box(Modifier.weight(1f).padding(horizontal = 5.dp)) { parent(id) }
                }
            }
            GenerationConnector(pair = report.parentIDs.size == 2)
        }
    }
    Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
        Text(
            person.title(
                locale,
            ),
            Modifier
                .background(
                    MaterialTheme.colorScheme.primaryContainer,
                    MaterialTheme.shapes.large,
                ).padding(horizontal = 20.dp, vertical = 14.dp)
                .semantics {
                    heading()
                },
            color = MaterialTheme.colorScheme.onPrimaryContainer,
            style = MaterialTheme.typography.headlineMedium,
            textAlign = TextAlign.Center,
        )
    }
    val children = library.childGroups(focus, choices).flatten()

    @Composable fun child(claim: FigureParentage) {
        val mother = claim.motherId?.let { library.byID[it]?.title(locale) }
        relative(claim.childId, mother?.let { stringResource(R.string.mother_name, it) }, card = true)
    }
    if (children.isNotEmpty()) {
        GenerationConnector(pair = false)
        Text(
            stringResource(R.string.children),
            Modifier.fillMaxWidth().semantics {
                heading()
            },
            textAlign = TextAlign.Center,
            style = MaterialTheme.typography.titleSmall,
        )
    }
    if (stacked) {
        children.forEachIndexed { index, claim ->
            TreeBranch(top = true, bottom = index < children.lastIndex) { child(claim) }
        }
    } else {
        children.chunked(2).forEach { pair ->
            if (pair.size == 2) {
                ChildPair(last = pair.last() == children.last()) {
                    pair.forEach { claim -> Box(Modifier.weight(1f)) { child(claim) } }
                }
            } else {
                GenerationConnector(pair = false)
                Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
                    Box(Modifier.widthIn(max = 300.dp)) { child(pair.first()) }
                }
            }
        }
    }
    library.siblings(focus, account).forEach { (degree, siblings) ->
        Text(
            stringResource(degree.label),
            Modifier.padding(top = 20.dp).semantics {
                heading()
            },
            style = MaterialTheme.typography.titleMedium,
        )
        siblings.forEach { relative(it.id) }
    }
    val partners =
        library.partners[focus].orEmpty().filter {
            it.status ==
                FigureClaimStatus.Accepted
        }
    if (partners.isNotEmpty()) {
        Text(
            stringResource(R.string.spouses),
            Modifier.padding(top = 20.dp).semantics {
                heading()
            },
            style = MaterialTheme.typography.titleMedium,
        )
        partners.forEach { union ->
            union.partnerIds.firstOrNull { it != focus }?.let { relative(it) }
        }
    }
}
