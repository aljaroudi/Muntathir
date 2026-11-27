package com.aljaroudi.muntathir.core.literature

import kotlinx.serialization.Serializable

@Serializable
data class Poem(
    val id: String,
    val title: String,
    val authors: List<String>,
    val reciters: List<Reciter> = emptyList(),
    val people: List<Person>,
    val editions: List<Edition>,
) {
    /** The Figure a person note is about, if it links one. */
    fun figureID(note: Note): String? = note.personID?.let { id -> people.firstOrNull { it.id == id }?.figureID }

    companion object {
        /**
         * Poems sectioned by [byline], sorted by name; a co-written poem sits under its joint byline, once.
         * The byline is the platform's locale-aware join of the authors.
         */
        fun byAuthor(
            poems: List<Poem>,
            byline: (List<String>) -> String,
        ): List<Pair<String, List<Poem>>> =
            poems
                .groupBy {
                    byline(
                        it.authors,
                    )
                }.toList()
                .sortedWith(compareBy(java.text.Collator.getInstance()) { it.first })
    }

    /** Someone who recited the poem, with an optional link to the recording. */
    @Serializable
    data class Reciter(
        val name: String,
        val url: String? = null,
    )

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
        /** The person whose voice (لسان الحال) this run is in. Speaker parts cover whole lines. */
        val speakerID: String? = null,
    )

    @Serializable
    data class Edition(
        val language: String,
        val source: String,
        val translator: String,
        /** The poem's significance or backstory, in this edition's language. */
        val description: String? = null,
        val runs: List<Run>,
        val notes: Map<String, Note>,
    ) {
        fun notesFor(run: Run): List<Note> = run.noteIDs.mapNotNull(notes::get)
    }

    /** People named in person notes or speaking a part of the poem, in reading order. */
    val mentions: List<Person>
        get() {
            val byID = people.associateBy(Person::id)
            return editions
                .flatMap { edition ->
                    edition.runs.flatMap { run ->
                        listOfNotNull(run.speakerID) +
                            edition.notesFor(run).filter { it.kind == "person" }.mapNotNull { it.personID }
                    }
                }.mapNotNull { byID[it] }
                .distinctBy(Person::id)
        }
}
