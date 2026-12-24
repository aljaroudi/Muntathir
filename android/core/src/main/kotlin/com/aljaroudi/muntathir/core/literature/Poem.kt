package com.aljaroudi.muntathir.core.literature

import com.aljaroudi.muntathir.core.text.SearchMatch
import kotlinx.serialization.Serializable

@Serializable
data class Poem(
    val id: String,
    val title: String,
    val authors: List<String>,
    val reciters: List<Reciter> = emptyList(),
    /** Who the poem is about: ids in [people]. */
    val subjectIDs: List<String> = emptyList(),
    val people: List<Person>,
    val editions: List<Edition>,
) {
    /** The people a person note is about, in the note's order. */
    fun peopleIn(note: Note): List<Person> = note.personIDs.mapNotNull { id -> people.firstOrNull { it.id == id } }

    /** The Figures a person note links. */
    fun figureIDs(note: Note): List<String> = peopleIn(note).mapNotNull(Person::figureID)

    /** The people the poem is about, in [subjectIDs] order. */
    val subjects: List<Person>
        get() = subjectIDs.mapNotNull(::person)

    /** The person with [id], if the poem lists them. */
    fun person(id: String): Person? = people.firstOrNull { it.id == id }

    /** Whether the title or the poets match the search. */
    fun titleMatches(terms: List<String>): Boolean =
        terms.isNotEmpty() && (listOf(title) + authors).any { SearchMatch.ranges(it, terms).isNotEmpty() }

    /** Each line, in every edition, that matches the search. */
    fun lineMatches(terms: List<String>): List<LineMatch> {
        if (terms.isEmpty()) return emptyList()
        return editions.flatMapIndexed { edition, poemEdition ->
            lines(poemEdition).mapIndexedNotNull { line, text ->
                LineMatch(edition, line, text).takeIf { SearchMatch.ranges(text, terms).isNotEmpty() }
            }
        }
    }

    /** A line of verse matching a search, in one edition. */
    data class LineMatch(
        val edition: Int,
        val line: Int,
        val text: String,
    )

    companion object {
        /** The edition's lines of verse, with runs joined so a line split at a note reads whole; blank lines left out. */
        fun lines(edition: Edition): List<String> =
            edition.runs
                .joinToString("") { it.text }
                .split("\n")
                .map(String::trim)
                .filter { it.isNotEmpty() }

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
        /** Who a person note is about: ids in [people]. */
        val personIDs: List<String> = emptyList(),
    )

    @Serializable
    data class Run(
        val text: String,
        val noteIDs: List<String> = emptyList(),
        /** The person whose voice (لسان الحال) this run is in. Speaker parts cover whole lines. */
        val speakerID: String? = null,
        /** Who the speaker addresses in this part; only with [speakerID]. */
        val addresseeID: String? = null,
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

    /** People named in person notes, speaking a part of the poem or addressed in one, in reading order. */
    val mentions: List<Person>
        get() {
            val byID = people.associateBy(Person::id)
            return editions
                .flatMap { edition ->
                    edition.runs.flatMap { run ->
                        listOfNotNull(run.speakerID, run.addresseeID) +
                            edition.notesFor(run).filter { it.kind == "person" }.flatMap { it.personIDs }
                    }
                }.mapNotNull { byID[it] }
                .distinctBy(Person::id)
        }
}
