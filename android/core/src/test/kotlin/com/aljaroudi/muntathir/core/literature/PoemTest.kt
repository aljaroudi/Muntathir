package com.aljaroudi.muntathir.core.literature

import com.aljaroudi.muntathir.core.Fixtures
import com.aljaroudi.muntathir.core.text.QuranSearchText
import kotlinx.serialization.json.Json
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class PoemTest {
    @Test
    fun editionNotesFollowOnlyTheirSelectedOccurrence() {
        val poem = Json.decodeFromString<Poem>(Fixtures.text("bilingual-poem.json"))
        val (original, translation) = poem.editions
        assertEquals(original.runs[1].text + "\n\n", original.runs[0].text)
        assertEquals(emptyList(), original.notesFor(original.runs[0]))
        assertEquals(listOf("meaning", "general"), original.notesFor(original.runs[1]).map { it.kind })
        assertEquals("قصيدة للاختبار.", original.description)
        assertNull(translation.description)
        assertEquals(listOf(null, "ali", "ali", "ali", "ali"), translation.runs.map { it.speakerID })
        assertEquals(
            listOf(null, "traveller", "traveller", "traveller", "traveller"),
            translation.runs.map { it.addresseeID },
        )
        assertTrue(original.runs.all { it.addresseeID == null })
        assertEquals(listOf("ali"), poem.subjectIDs)
        assertEquals(listOf("ali-ibn-abi-talib"), poem.subjects.map { it.figureID })
        assertEquals(listOf("ali"), translation.notesFor(translation.runs[2]).single().personIDs)
        assertEquals(listOf("First poet", "Second poet"), poem.authors)
        assertEquals(
            listOf(Poem.Reciter("First reciter", "https://example.com/recording.mp3"), Poem.Reciter("Second reciter")),
            poem.reciters,
        )
        assertEquals(listOf("ali", "traveller"), poem.mentions.map { it.id })
        assertEquals("ali-ibn-abi-talib", poem.mentions.first().figureID)
        assertNull(poem.mentions.last().figureID)
    }

    @Test
    fun addresseesAndSubjectsAreOptional() {
        val poem =
            Json.decodeFromString<Poem>(
                """
                {"id": "p", "title": "T", "authors": [], "people": [{"id": "a"}, {"id": "b"}],
                 "editions": [{"language": "en", "source": "", "translator": "", "notes": {},
                   "runs": [{"text": "x\n", "speakerID": "a"}, {"text": "y\n", "speakerID": "a", "addresseeID": "b"}]}]}
                """.trimIndent(),
            )
        assertEquals(emptyList(), poem.subjectIDs)
        assertEquals(emptyList(), poem.subjects)
        assertEquals(
            listOf(null, "b"),
            poem.editions
                .single()
                .runs
                .map { it.addresseeID },
        )
        // The addressee counts as a mention, after the speaker who addresses them.
        assertEquals(listOf("a", "b"), poem.mentions.map { it.id })
    }

    @Test
    fun searchMatchesTitlesPoetsAndLines() {
        val poem = Json.decodeFromString<Poem>(Fixtures.text("bilingual-poem.json"))

        fun terms(query: String) = QuranSearchText.queryTerms(query)
        // Runs split at notes join into whole lines; the stanza break leaves no blank line.
        assertEquals(listOf("نُورٌ", "نُورٌ عَلِيّ"), Poem.lines(poem.editions[0]))
        assertEquals(listOf("Light", "Light for Ali and the traveller"), Poem.lines(poem.editions[1]))
        assertTrue(poem.titleMatches(terms("voices")))
        assertTrue(poem.titleMatches(terms("second poet")))
        assertFalse(poem.titleMatches(terms("traveller")))
        assertFalse(poem.titleMatches(emptyList()))
        // Typed without diacritics, the Arabic still matches.
        assertEquals(listOf(0 to 1), poem.lineMatches(terms("علي")).map { it.edition to it.line })
        assertEquals(listOf("Light for Ali and the traveller"), poem.lineMatches(terms("traveller")).map { it.text })
        assertEquals(emptyList(), poem.lineMatches(terms("zzz")))
        assertEquals(emptyList(), poem.lineMatches(emptyList()))
    }

    @Test
    fun sectionsByAuthor() {
        fun poem(
            id: String,
            vararg authors: String,
        ) = Poem(id, id, authors.toList(), people = emptyList(), editions = emptyList())
        val groups =
            Poem.byAuthor(listOf(poem("a", "Zayd"), poem("b", "Amr", "Zayd"), poem("c", "Zayd"), poem("d", "Amr"))) {
                it.joinToString(" and ")
            }
        assertEquals(listOf("Amr", "Amr and Zayd", "Zayd"), groups.map { it.first })
        assertEquals(
            listOf(listOf("d"), listOf("b"), listOf("a", "c")),
            groups.map { (_, poems) ->
                poems.map { it.id }
            },
        )
    }
}
