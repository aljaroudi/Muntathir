package com.aljaroudi.muntathir.ui.literature

import android.icu.text.ListFormatter
import android.view.View
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Check
import androidx.compose.material.icons.outlined.Translate
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ListItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.derivedStateOf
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
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.platform.testTag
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
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntRect
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Popup
import androidx.compose.ui.window.PopupPositionProvider
import androidx.compose.ui.window.PopupProperties
import androidx.core.text.layoutDirection
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.aljaroudi.muntathir.R
import com.aljaroudi.muntathir.core.figures.FigureLibrary
import com.aljaroudi.muntathir.core.literature.Kashida
import com.aljaroudi.muntathir.core.literature.Poem
import com.aljaroudi.muntathir.core.text.QuranSearchText
import com.aljaroudi.muntathir.core.text.SearchMatch
import com.aljaroudi.muntathir.data.library
import com.aljaroudi.muntathir.ui.components.ScreenScaffold
import com.aljaroudi.muntathir.ui.components.SearchField
import com.aljaroudi.muntathir.ui.components.currentLocale
import com.aljaroudi.muntathir.ui.figures.FigureLibraryViewModel
import com.aljaroudi.muntathir.ui.navigation.FigureProfileRoute
import com.aljaroudi.muntathir.ui.navigation.PoemRoute
import com.aljaroudi.muntathir.ui.navigation.Route
import com.aljaroudi.muntathir.ui.reader.readingDisplay
import com.aljaroudi.muntathir.ui.reader.toAnnotatedString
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
    edition: Int = 0,
) {
    val browser: LiteratureViewModel = hiltViewModel()
    val subject by browser.subject.collectAsStateWithLifecycle()
    val category by browser.category.collectAsStateWithLifecycle()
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
    var language by rememberSaveable(poem?.id, edition) {
        mutableIntStateOf(edition.takeIf { poem != null && it in poem.editions.indices } ?: 0)
    }
    ScreenScaffold(
        poem?.title ?: stringResource(R.string.literature),
        onBack = onBack,
        actions = {
            if (id == null && !poems.isNullOrEmpty()) {
                val store: FigureLibraryViewModel = hiltViewModel()
                val state by store.library.collectAsStateWithLifecycle()
                AboutMenu(
                    poems.filter { it.category == category },
                    state.library,
                    subject,
                ) { browser.subject.value = it }
            }
            if (poem != null && poem.editions.size > 1) PoemLanguageMenu(poem, language) { language = it }
        },
    ) { padding ->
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
                        PoemReader(poem, state.library, language) { open(FigureProfileRoute(it)) }
                    }
                }

                poems.isEmpty() -> {
                    Text(stringResource(R.string.no_poems_yet))
                }

                else -> {
                    val locale = currentLocale()
                    val query by browser.query.collectAsStateWithLifecycle()
                    val unknown = stringResource(R.string.unknown_poet)
                    val terms = remember(query) { QuranSearchText.queryTerms(query) }
                    // Found once per search; a poem shows when its title, poets or any of its lines match.
                    val titles =
                        remember(poems, terms) { poems.filter { it.titleMatches(terms) }.mapTo(HashSet()) { it.id } }
                    val lines =
                        remember(poems, terms) {
                            poems.associate { it.id to it.lineMatches(terms) }.filterValues { it.isNotEmpty() }
                        }
                    val shown =
                        remember(poems, terms, category, subject) {
                            poems.filter {
                                it.category == category && it.isAbout(subject) &&
                                    (terms.isEmpty() || it.id in titles || it.id in lines)
                            }
                        }
                    Column {
                        CategoryTabs(category) { next ->
                            if (poems.none { it.category == next && it.isAbout(subject) }) browser.subject.value = null
                            browser.category.value = next
                        }
                        SearchField(
                            query = query,
                            onQuery = { browser.query.value = it },
                            onSubmit = {},
                            placeholder = stringResource(R.string.search_literature),
                        )
                        LazyColumn(Modifier.weight(1f)) {
                            if (shown.isEmpty()) {
                                item { Text(stringResource(R.string.no_results), Modifier.padding(16.dp)) }
                            }
                            shown.forEach { entry ->
                                if (terms.isEmpty() || entry.id in titles) {
                                    item(key = entry.id) {
                                        ListItem(
                                            headlineContent = { Text(entry.title) },
                                            supportingContent = {
                                                Text(
                                                    byline(entry.authors, locale).ifEmpty { unknown },
                                                )
                                            },
                                            modifier = Modifier.clickable { open(PoemRoute(entry.id)) },
                                        )
                                    }
                                }
                                items(
                                    lines[entry.id].orEmpty(),
                                    key = { "${entry.id}/${it.edition}/${it.line}" },
                                ) { match ->
                                    val language =
                                        Locale
                                            .forLanguageTag(
                                                entry.editions[match.edition].language,
                                            ).displayName
                                    ListItem(
                                        headlineContent = { Text(entry.title + " · " + language) },
                                        supportingContent = {
                                            Text(
                                                SearchMatch
                                                    .preview(SearchMatch.text(match.text, query), compact = true)
                                                    .toAnnotatedString(),
                                            )
                                        },
                                        modifier = Modifier.clickable { open(PoemRoute(entry.id, match.edition)) },
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

/** The poem's editions, by language, under a Translations button. */
@Composable
private fun PoemLanguageMenu(
    poem: Poem,
    selected: Int,
    onSelect: (Int) -> Unit,
) {
    var open by remember { mutableStateOf(false) }
    Box {
        IconButton(onClick = { open = true }, Modifier.testTag("poem-language")) {
            Icon(Icons.Outlined.Translate, stringResource(R.string.translations))
        }
        DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            poem.editions.forEachIndexed { index, item ->
                DropdownMenuItem(
                    text = { Text(Locale.forLanguageTag(item.language).displayName) },
                    leadingIcon = {
                        if (index == selected) Icon(Icons.Outlined.Check, null) else Spacer(Modifier.size(24.dp))
                    },
                    onClick = {
                        open = false
                        onSelect(index)
                    },
                    modifier = Modifier.testTag("poem-language-$index"),
                )
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun PoemReader(
    poem: Poem,
    figures: FigureLibrary? = null,
    language: Int = 0,
    profile: (String) -> Unit,
) {
    var selected by remember(language, poem.id) { mutableStateOf<Int?>(null) }
    val edition = poem.editions.getOrElse(language) { poem.editions.first() }
    Column(
        Modifier
            .widthIn(max = 560.dp)
            .fillMaxWidth()
            .verticalScroll(rememberScrollState())
            .padding(vertical = 20.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        val unknownPoet = stringResource(R.string.unknown_poet)
        Text(
            byline(poem.authors, currentLocale()).ifEmpty { unknownPoet },
            style = MaterialTheme.typography.titleMedium,
        )
        edition.description?.let {
            Text(
                it,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                style = MaterialTheme.typography.bodyMedium.copy(textDirection = TextDirection.Content),
            )
        }
        BoxWithConstraints(Modifier.fillMaxWidth()) {
            var layout by remember { mutableStateOf<TextLayoutResult?>(null) }
            val arabic = Locale.forLanguageTag(edition.language).language == "ar"
            // «لسان حال …» above each part spoken in someone's voice, «… مخاطبًا …» when it addresses someone.
            // The templates carry markers where the names go, so each name can link to its Figure.
            val names =
                poem.people.associate { person ->
                    val name = person.figureID?.let { figures?.byID?.get(it)?.title(currentLocale()) ?: it }
                    person.id to (name ?: person.name ?: person.id)
                }
            val voiceCaption = stringResource(R.string.in_the_voice_of, SPEAKER_MARK)
            val addressCaption = stringResource(R.string.in_the_voice_of_x_addressing_x, SPEAKER_MARK, ADDRESSEE_MARK)
            val inks = poem.people.associate { it.id to speakerInk(it) }
            val style =
                MaterialTheme.typography.titleLarge.copy(
                    // The reader's Arabic font (Scheherazade New), like iOS; the system font otherwise.
                    fontFamily = if (arabic) HadithFont else ReaderBodyFont,
                    fontWeight = FontWeight.Normal,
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
                        val addressee = run.addresseeID.takeIf { speaker != null }
                        val previous = edition.runs.getOrNull(index - 1)
                        if (speaker != null &&
                            (speaker != previous?.speakerID || addressee != previous.addresseeID)
                        ) {
                            val caption = SpanStyle(color = inks[speaker] ?: Color.Unspecified, fontSize = 13.sp)

                            // A name links to its Figure; the words around it link to the speaker's.
                            fun appendCaption(
                                text: String,
                                id: String,
                                role: String,
                            ) {
                                if (text.isEmpty()) return
                                val figure = poem.person(id)?.figureID
                                if (figure == null) {
                                    withStyle(caption) { append(text) }
                                } else {
                                    val link =
                                        LinkAnnotation.Clickable("$role-$index-$figure", TextLinkStyles(caption)) {
                                            profile(figure)
                                        }
                                    withLink(link) { append(text) }
                                }
                            }
                            withStyle(ParagraphStyle(lineHeight = 22.sp)) {
                                val template = if (addressee == null) voiceCaption else addressCaption
                                val (beforeAddressee, afterAddressee) =
                                    template.split(ADDRESSEE_MARK).let { it.first() to it.getOrElse(1) { "" } }
                                val speakerName = names[speaker].orEmpty()
                                appendCaption(beforeAddressee.replace(SPEAKER_MARK, speakerName), speaker, "speaker")
                                if (addressee != null) {
                                    appendCaption(names[addressee].orEmpty(), addressee, "addressee")
                                    appendCaption(afterAddressee.replace(SPEAKER_MARK, speakerName), speaker, "speaker")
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
                        edition.notesFor(run).forEach { note ->
                            if (note.body.isNotEmpty()) Text(note.body)
                            poem.peopleIn(note).forEach { person ->
                                PersonLabel(person, figures) {
                                    dismiss()
                                    profile(it)
                                }
                            }
                        }
                    }
                }
                // Rebuilding caption links changes the layout object even when the phrase hasn't moved.
                val anchor by remember(index, verse.text) {
                    derivedStateOf {
                        val result = layout ?: return@derivedStateOf null
                        val text = result.layoutInput.text
                        if (text.text != verse.text) return@derivedStateOf null
                        val link =
                            text.getLinkAnnotations(0, text.length).firstOrNull {
                                (it.item as? LinkAnnotation.Clickable)?.tag == index.toString()
                            } ?: return@derivedStateOf null
                        val bounds = result.getPathForRange(link.start, link.end).getBounds()
                        IntRect(bounds.left.toInt(), bounds.top.toInt(), bounds.right.toInt(), bounds.bottom.toInt())
                    }
                }
                val phrase = anchor
                val gap = with(density) { 12.dp.roundToPx() }
                var needsSheet by remember(index, phrase, density) { mutableStateOf(false) }
                if (phrase == null || needsSheet) {
                    ModalBottomSheet(
                        onDismissRequest = dismiss,
                        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
                    ) {
                        Column(Modifier.verticalScroll(rememberScrollState())) { notes() }
                    }
                } else {
                    val position = remember(index, phrase, gap) { NotePosition(phrase, gap) { needsSheet = true } }
                    Popup(position, dismiss, properties = PopupProperties(focusable = true)) {
                        Surface(
                            modifier = Modifier.widthIn(max = minOf(340.dp, maxWidth)),
                            shape = MaterialTheme.shapes.medium,
                            tonalElevation = 4.dp,
                            shadowElevation = 6.dp,
                        ) {
                            Column(Modifier.verticalScroll(rememberScrollState())) { notes() }
                        }
                    }
                }
            }
        }
        if (poem.mentions.isNotEmpty()) {
            HorizontalDivider()
            Text(stringResource(R.string.people_mentioned), style = MaterialTheme.typography.titleMedium)
            poem.mentions.forEach { PersonLabel(it, figures, profile) }
        }
        if (poem.subjects.isNotEmpty()) {
            HorizontalDivider()
            Text(stringResource(R.string.about), style = MaterialTheme.typography.titleMedium)
            poem.subjects.forEach { PersonLabel(it, figures, profile) }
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

// Text layout already gives physical coordinates, including for RTL and justified lines.
private class NotePosition(
    val phrase: IntRect,
    val gap: Int,
    val onOverflow: () -> Unit,
) : PopupPositionProvider {
    override fun calculatePosition(
        anchorBounds: IntRect,
        windowSize: IntSize,
        layoutDirection: LayoutDirection,
        popupContentSize: IntSize,
    ): IntOffset {
        val bounds = phrase.translate(anchorBounds.topLeft)
        val x = bounds.center.x - popupContentSize.width / 2
        val below = bounds.bottom + gap
        val above = bounds.top - gap - popupContentSize.height
        val y =
            when {
                below >= gap && below + popupContentSize.height <= windowSize.height - gap -> {
                    below
                }

                above >= gap && bounds.top <= windowSize.height -> {
                    above
                }

                else -> {
                    onOverflow()
                    return IntOffset.Zero
                }
            }
        return IntOffset(x.coerceIn(0, (windowSize.width - popupContentSize.width).coerceAtLeast(0)), y)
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

// Where the speaker's and addressee's names go in a caption template.
private const val SPEAKER_MARK = "\u0001"
private const val ADDRESSEE_MARK = "\u0002"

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
): Color = inkFor(if ("husayn-ibn-ali" in poem.figureIDs(note)) "husayn" else note.kind)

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
