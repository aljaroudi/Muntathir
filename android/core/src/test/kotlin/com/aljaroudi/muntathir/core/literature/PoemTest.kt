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
        assertEquals("ali", translation.notesFor(translation.runs[1]).single().personID)
        assertEquals(listOf("First poet", "Second poet"), poem.authors)
        assertEquals(listOf("ali", "traveller"), poem.mentions.map { it.id })
        assertEquals("ali-ibn-abi-talib", poem.mentions.first().figureID)
        assertNull(poem.mentions.last().figureID)
    }
}
