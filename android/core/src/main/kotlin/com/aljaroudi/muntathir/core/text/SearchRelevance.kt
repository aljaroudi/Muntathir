package com.aljaroudi.muntathir.core.text

import com.aljaroudi.muntathir.core.text.QuranSearchText.fold
import uniffi.muntathir_core.rankWords

/** Comparable relevance within explicit match tiers; lower sorts first. Source text stays untouched. */
data class SearchRelevance(
    val tier: Int,
    val missing: Int,
    val fragments: Int,
    val distance: Int,
    val length: Int,
) : Comparable<SearchRelevance> {
    override fun compareTo(other: SearchRelevance): Int =
        compareValuesBy(this, other, { it.tier }, { it.missing }, { it.fragments }, { it.distance }, { it.length })

    companion object {
        /** `null` when [text] isn't a plausible match for [terms] (from [QuranSearchText.terms]). */
        fun score(
            text: String,
            terms: List<String>,
        ): SearchRelevance? {
            if (text.isEmpty() || terms.isEmpty()) return null
            val query = terms.map(::fold)
            val asciiQuery = query.all { term -> term.all { it.code < 128 } }
            if (asciiQuery && query.any { term -> term.any(Char::isLetter) } &&
                text.none { it.code < 128 && it.isLetter() }
            ) {
                return null
            }
            val normalized = fold(QuranSearchText.normalize(text))
            val absent = query.filter { it !in normalized }
            if (absent.size > 1) return null
            if (absent.isNotEmpty() && query.any { it.count() < 3 }) return null
            val words = QuranSearchText.terms(text).map(::fold)
            if (words.isEmpty()) return null
            val tier = minOf(QuranSearchText.literalRank(text, terms), 2)
            val score = rankWords(words, query, tier) ?: return null
            return SearchRelevance(tier, score.missing, score.fragments, score.distance, words.size)
        }

        private fun String.count(): Int = codePointCount(0, length)
    }
}
