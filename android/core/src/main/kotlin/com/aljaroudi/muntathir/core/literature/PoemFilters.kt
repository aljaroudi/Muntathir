package com.aljaroudi.muntathir.core.literature

import java.io.Serializable

data class PoemFilters(
    val mentions: Set<String> = emptySet(),
    val subjects: Set<String> = emptySet(),
    val authors: Set<String> = emptySet(),
    val allMentions: Boolean = false,
    val allSubjects: Boolean = false,
) : Serializable {
    val count: Int get() = mentions.size + subjects.size + authors.size

    fun matches(poem: Poem): Boolean =
        (authors.isEmpty() || poem.authorKeys.any { it in authors }) &&
            (mentions.isEmpty() || matchesPeople(poem.mentions, mentions, allMentions)) &&
            (subjects.isEmpty() || matchesPeople(poem.subjects, subjects, allSubjects))

    private fun matchesPeople(
        people: List<Poem.Person>,
        keys: Set<String>,
        all: Boolean,
    ): Boolean = if (all) people.map { it.filterKey }.containsAll(keys) else people.any { it.filterKey in keys }
}

// The schema excludes empty author names, so the empty string identifies an uncredited poem.
val Poem.authorKeys: List<String> get() = authors.ifEmpty { listOf("") }
