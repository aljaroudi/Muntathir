package com.aljaroudi.muntathir.ui.literature

import android.icu.text.ListFormatter
import android.view.View
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.ListItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.ParagraphStyle
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextLinkStyles
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.text.withLink
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.DpOffset
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.text.layoutDirection
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.aljaroudi.muntathir.R
import com.aljaroudi.muntathir.core.figures.FigureLibrary
import com.aljaroudi.muntathir.core.literature.Kashida
import com.aljaroudi.muntathir.core.literature.Poem
import com.aljaroudi.muntathir.data.library
import com.aljaroudi.muntathir.ui.components.ScreenScaffold
import com.aljaroudi.muntathir.ui.components.SectionHeader
import com.aljaroudi.muntathir.ui.components.currentLocale
import com.aljaroudi.muntathir.ui.figures.FigureLibraryViewModel
import com.aljaroudi.muntathir.ui.navigation.FigureProfileRoute
import com.aljaroudi.muntathir.ui.navigation.PoemRoute
import com.aljaroudi.muntathir.ui.navigation.Route
import com.aljaroudi.muntathir.ui.reader.readingDisplay
import com.aljaroudi.muntathir.ui.theme.HadithFont
import com.aljaroudi.muntathir.ui.theme.ReaderBodyFont
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import java.util.Locale

@Composable
fun LiteratureScreen(
    id: String?,
    onBack: (() -> Unit)?,
    open: (Route) -> Unit,
) {
    val assets = LocalContext.current.assets
    val collection by produceState<Result<List<Poem>>?>(null, assets) {
        value =
            withContext(Dispatchers.IO) {
                runCatching {
                    assets
                        .list("")
                        .orEmpty()
                        .filter { it.endsWith(".poem.json") }
                        .map { file ->
                            assets
                                .open(file)
                                .bufferedReader()
                                .use { Json.decodeFromString<Poem>(it.readText()) }
                                .also { require(it.editions.isNotEmpty()) }
                        }.sortedBy { it.title }
                }
            }
    }
    val poems = collection?.getOrNull()
    val poem = poems?.firstOrNull { it.id == id }
    ScreenScaffold(poem?.title ?: stringResource(R.string.literature), onBack = onBack) { padding ->
        Box(Modifier.padding(padding).padding(horizontal = 16.dp)) {
            when {
                collection == null -> {
                    CircularProgressIndicator()
                }

                poems == null || (id != null && poem == null) -> {
                    Text(stringResource(R.string.literature_unavailable))
                }

                poem != null -> {
                    Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.TopCenter) {
                        val store: FigureLibraryViewModel = hiltViewModel()
                        val state by store.library.collectAsStateWithLifecycle()
                        PoemReader(poem, state.library) { open(FigureProfileRoute(it)) }
                    }
                }

                poems.isEmpty() -> {
                    Text(stringResource(R.string.no_poems_yet))
                }

                else -> {
                    val locale = currentLocale()
                    val groups = remember(poems, locale) { Poem.byAuthor(poems) { byline(it, locale) } }
                    LazyColumn {
                        groups.forEach { (byline, group) ->
                            item(key = "author-$byline") { SectionHeader(byline) }
                            items(group, key = { it.id }) { item ->
                                ListItem(
                                    headlineContent = { Text(item.title) },
                                    modifier = Modifier.clickable { open(PoemRoute(item.id)) },
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun PoemReader(
    poem: Poem,
    figures: FigureLibrary? = null,
    profile: (String) -> Unit,
) {
    var language by rememberSaveable(poem.id) { mutableIntStateOf(0) }
    var languagesOpen by remember { mutableStateOf(false) }
    var selected by remember(language, poem.id) { mutableStateOf<Int?>(null) }
    val edition = poem.editions[language]
    Column(
        Modifier
            .widthIn(max = 560.dp)
            .fillMaxWidth()
            .verticalScroll(rememberScrollState())
            .padding(vertical = 20.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Text(byline(poem.authors, currentLocale()), style = MaterialTheme.typography.titleMedium)
        edition.description?.let {
            Text(
                it,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                style = MaterialTheme.typography.bodyMedium.copy(textDirection = TextDirection.Content),
            )
        }
        if (poem.editions.size > 1) {
            Box {
                TextButton(onClick = { languagesOpen = true }) {
                    Text(Locale.forLanguageTag(edition.language).displayName)
                }
                DropdownMenu(expanded = languagesOpen, onDismissRequest = { languagesOpen = false }) {
                    poem.editions.forEachIndexed { index, item ->
                        DropdownMenuItem(text = { Text(Locale.forLanguageTag(item.language).displayName) }, onClick = {
                            language = index
                            languagesOpen = false
                        })
                    }
                }
            }
        }
        BoxWithConstraints(Modifier.fillMaxWidth()) {
            var layout by remember { mutableStateOf<TextLayoutResult?>(null) }
            val arabic = Locale.forLanguageTag(edition.language).language == "ar"
            // «بلسان حال …» above each part spoken in someone's voice.
            val captions =
                poem.people.associate { person ->
                    val name = person.figureID?.let { figures?.byID?.get(it)?.title(currentLocale()) ?: it }
                    person.id to stringResource(R.string.in_the_voice_of, name ?: person.name ?: person.id)
                }
            val inks = poem.people.associate { it.id to speakerInk(it) }
            val style =
                MaterialTheme.typography.titleLarge.copy(
                    // The reader's Arabic font (Lateef Light), like iOS; the system font otherwise.
                    fontFamily = if (arabic) HadithFont else ReaderBodyFont,
                    fontWeight = if (arabic) FontWeight.Light else FontWeight.Normal,
                    fontSize = if (arabic) 28.sp else 17.sp,
                    lineHeight = if (arabic) 49.sp else 30.sp,
                    textDirection = TextDirection.Content,
                    textAlign =
                        if (Locale.forLanguageTag(edition.language).layoutDirection ==
                            View.LAYOUT_DIRECTION_RTL
                        ) {
                            TextAlign.Right
                        } else {
                            TextAlign.Left
                        },
                )
            val texts = edition.runs.map { it.text.readingDisplay() }
            val measurer = rememberTextMeasurer()
            val density = LocalDensity.current
            val width = constraints.maxWidth
            // Tatweels that stretch each Arabic line to the poem's shared edges; captions don't take part.
            val kashida =
                remember(texts, width, style, density, arabic) {
                    if (!arabic || width == Constraints.Infinity) return@remember emptyList()
                    val measure = { line: String ->
                        measurer
                            .measure(line, style, softWrap = false, maxLines = 1)
                            .size.width
                            .toFloat()
                    }
                    val plain = texts.joinToString("")
                    // A pixel of slack, so rounding never pushes a stretched line onto a second row.
                    val tiers = Kashida.tiers(plain.split('\n').map { Kashida.Line(it) }, width - 1f, measure)
                    Kashida.justify(plain, tiers, measure = measure)
                }
            val verse =
                buildAnnotatedString {
                    var start = 0
                    edition.runs.forEachIndexed { index, run ->
                        val speaker = run.speakerID
                        if (speaker != null && speaker != edition.runs.getOrNull(index - 1)?.speakerID) {
                            val caption = SpanStyle(color = inks[speaker] ?: Color.Unspecified, fontSize = 13.sp)
                            withStyle(ParagraphStyle(lineHeight = 22.sp)) {
                                val figure = poem.people.firstOrNull { it.id == speaker }?.figureID
                                if (figure == null) {
                                    withStyle(caption) { append(captions[speaker].orEmpty()) }
                                } else {
                                    val link =
                                        LinkAnnotation.Clickable("speaker-$figure", TextLinkStyles(caption)) {
                                            profile(figure)
                                        }
                                    withLink(link) { append(captions[speaker].orEmpty()) }
                                }
                            }
                        }
                        val plain = texts[index]
                        // A tatweel belongs to the run of the letter before it, so note links span the stretched word.
                        val text =
                            Kashida.apply(
                                kashida
                                    .filter { it.offset > start && it.offset <= start + plain.length }
                                    .map { Kashida.Insertion(it.offset - start, it.count) },
                                plain,
                            )
                        start += plain.length
                        val first = edition.notesFor(run).firstOrNull()
                        if (first == null) {
                            append(text)
                        } else {
                            val color = noteInk(poem, first)
                            val span = SpanStyle(color = color, textDecoration = TextDecoration.Underline)
                            val style = TextLinkStyles(span)
                            val link = LinkAnnotation.Clickable(index.toString(), style) { selected = index }
                            withLink(link) { append(text) }
                        }
                    }
                }
            Text(
                verse,
                modifier = Modifier.fillMaxWidth(),
                onTextLayout = { layout = it },
                style = style,
            )
            selected?.let { index ->
                val run = edition.runs[index]
                val dismiss = { selected = null }
                val notes: @Composable () -> Unit = {
                    Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text(run.text.readingDisplay(), style = MaterialTheme.typography.titleMedium)
                        edition.notesFor(run).forEach { note ->
                            Text(
                                stringResource(
                                    when (note.kind) {
                                        "person" -> R.string.person
                                        "meaning" -> R.string.word_meaning
                                        else -> R.string.general_note
                                    },
                                ),
                                style = MaterialTheme.typography.labelLarge,
                            )
                            if (note.body.isNotEmpty()) Text(note.body)
                            poem.people.firstOrNull { it.id == note.personID }?.let { person ->
                                PersonLabel(person, figures) {
                                    dismiss()
                                    profile(it)
                                }
                            }
                        }
                    }
                }
                if (maxWidth < 480.dp || LocalDensity.current.fontScale >= 1.8f) {
                    ModalBottomSheet(
                        onDismissRequest = dismiss,
                        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
                    ) {
                        Column(Modifier.verticalScroll(rememberScrollState())) { notes() }
                    }
                } else {
                    val start =
                        verse
                            .getLinkAnnotations(0, verse.length)
                            .firstOrNull {
                                (it.item as? LinkAnnotation.Clickable)?.tag == index.toString()
                            }?.start
                    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
                    val textLayout = layout
                    val offset =
                        with(LocalDensity.current) {
                            if (start != null && textLayout != null && start < textLayout.layoutInput.text.length) {
                                val bounds = textLayout.getBoundingBox(start)
                                val inset = if (rtl) textLayout.size.width - bounds.right else bounds.left
                                DpOffset(inset.toDp(), (bounds.bottom - textLayout.size.height).toDp())
                            } else {
                                DpOffset.Zero
                            }
                        }
                    DropdownMenu(true, dismiss, modifier = Modifier.widthIn(max = 340.dp), offset = offset) { notes() }
                }
            }
        }
        if (poem.mentions.isNotEmpty()) {
            HorizontalDivider()
            Text(stringResource(R.string.people_mentioned), style = MaterialTheme.typography.titleMedium)
            poem.mentions.forEach { PersonLabel(it, figures, profile) }
        }
        if (poem.reciters.isNotEmpty()) {
            HorizontalDivider()
            Text(stringResource(R.string.reciters), style = MaterialTheme.typography.titleMedium)
            val uriHandler = LocalUriHandler.current
            poem.reciters.forEach { reciter ->
                val url = reciter.url
                if (url == null) {
                    Text(reciter.name)
                } else {
                    TextButton(onClick = { uriHandler.openUri(url) }) { Text(reciter.name) }
                }
            }
        }
        if (edition.translator.isNotBlank() || edition.source.isNotBlank()) {
            HorizontalDivider()
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                for (credit in listOf(edition.translator, edition.source).filter(String::isNotBlank)) {
                    Text(
                        credit,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        style = MaterialTheme.typography.bodySmall,
                    )
                }
            }
        }
    }
}

@Composable
private fun PersonLabel(
    person: Poem.Person,
    figures: FigureLibrary?,
    profile: (String) -> Unit,
) {
    val id = person.figureID
    if (id ==
        null
    ) {
        Text(person.name ?: person.id)
    } else {
        TextButton(onClick = { profile(id) }) {
            Text(figures?.byID?.get(id)?.title(currentLocale()) ?: id)
        }
    }
}

/** Speaker captions use the person note ink, red for Imam al-Husayn. */
@Composable
private fun speakerInk(person: Poem.Person): Color =
    inkFor(if (person.figureID == "husayn-ibn-ali") "husayn" else "person")

/**
 * Note text colors: low-chroma inks close to the text color, so a noted phrase never reads as a
 * highlight. Notes about Imam al-Husayn are red. iOS and the literature editor use the same values.
 */
@Composable
private fun noteInk(
    poem: Poem,
    note: Poem.Note,
): Color = inkFor(if (poem.figureID(note) == "husayn-ibn-ali") "husayn" else note.kind)

@Composable
private fun inkFor(ink: String): Color {
    val dark = MaterialTheme.colorScheme.surface.luminance() < 0.5f
    val (light, night) =
        when (ink) {
            "husayn" -> 0xFFB3261E to 0xFFF28B82
            "person" -> 0xFF1F4E79 to 0xFFA9C8EA
            "meaning" -> 0xFF6B4E16 to 0xFFE6CC94
            else -> 0xFF4B5563 to 0xFFBAC2CC
        }
    return Color(if (dark) night else light)
}

/** The authors as one credit, joined the way [locale] lists names. */
private fun byline(
    authors: List<String>,
    locale: Locale,
): String = ListFormatter.getInstance(locale).format(authors)
