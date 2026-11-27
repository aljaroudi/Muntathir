package com.aljaroudi.muntathir.core.literature

import com.aljaroudi.muntathir.core.Fixtures
import kotlinx.serialization.json.Json
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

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
        assertEquals("ali", translation.notesFor(translation.runs[2]).single().personID)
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
