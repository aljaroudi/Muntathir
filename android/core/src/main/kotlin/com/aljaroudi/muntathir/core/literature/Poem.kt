package com.aljaroudi.muntathir.core.literature

import kotlinx.serialization.Serializable

@Serializable
data class Poem(
    val id: String,
    val title: String,
    val authors: List<String>,
    val people: List<Person>,
    val editions: List<Edition>,
) {
    /** The Figure a person note is about, if it links one. */
    fun figureID(note: Note): String? = note.personID?.let { id -> people.firstOrNull { it.id == id }?.figureID }

    @Serializable
    data class Person(
        val id: String,
        val name: String? = null,
        val figureID: String? = null,
    )

    @Serializable
    data class Note(
        val kind: String,
        val body: String,
        val personID: String? = null,
    )

    @Serializable
    data class Run(
        val text: String,
        val noteIDs: List<String> = emptyList(),
    )

    @Serializable
    data class Edition(
        val language: String,
        val source: String,
        val translator: String,
        val runs: List<Run>,
        val notes: Map<String, Note>,
    ) {
        fun notesFor(run: Run): List<Note> = run.noteIDs.mapNotNull(notes::get)
    }

    val mentions: List<Person>
        get() {
            val byID = people.associateBy(Person::id)
            return editions
                .flatMap { edition ->
                    edition.runs.flatMap(edition::notesFor)
                }.filter { it.kind == "person" }
                .mapNotNull { byID[it.personID] }
                .distinctBy(Person::id)
        }
}
