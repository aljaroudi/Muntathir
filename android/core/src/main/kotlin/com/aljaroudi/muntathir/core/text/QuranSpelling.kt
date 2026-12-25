package com.aljaroudi.muntathir.core.text

import java.util.TreeMap

/** Index terms with the number of verses holding each. */
class QuranVocabulary(
    terms: Map<String, Int>,
) {
    private val docs = TreeMap(terms)

    /** Verses holding the term, or any term starting with it when [prefix]. */
    fun weight(
        spelling: String,
        prefix: Boolean,
    ): Int =
        if (!prefix) {
            docs[spelling] ?: 0
        } else {
            docs
                .tailMap(spelling, true)
                .entries
                .takeWhile { it.key.startsWith(spelling) }
                .sumOf { it.value }
        }
}

/**
 * Typed Arabic to the spelling the Quran word index holds.
 *
 * The index folds the Uthmani text ([QuranSearchText.normalize]): the superscript alef, small ya and
 * other marks are deleted, so words that standard spelling writes with a long vowel lose it:
 * الصلاة is indexed as الصلوه, الكتاب as الكتب, النبيين as النبين, آمنوا as ءامنوا. Typing the standard
 * spelling finds nothing. [resolve] rewrites a typed key to a spelling the index really contains, so it
 * never invents a match. Port of Swift `QuranSpelling` and shared/search/quran_spelling.py;
 * shared/fixtures/quran-spelling.json holds the cases all three must agree on.
 */
object QuranSpelling {
    fun candidates(key: String): Map<String, Int> = uniffi.muntathir_core.quranCandidates(key)

    /**
     * The key if the index holds it, else the spelling it holds with the fewest edits, then the most
     * typed letters kept (replacing an alef beats deleting it), then the most verses.
     */
    fun resolve(
        key: String,
        vocabulary: QuranVocabulary,
        prefix: Boolean = false,
    ): String {
        if (vocabulary.weight(key, prefix) > 0) return key
        return candidates(key)
            .mapNotNull { (spelling, edits) ->
                vocabulary.weight(spelling, prefix).takeIf { it > 0 }?.let {
                    Triple(edits, spelling.length, it) to
                        spelling
                }
            }.minWithOrNull(
                compareBy<Pair<Triple<Int, Int, Int>, String>>(
                    { it.first.first },
                    { -it.first.second },
                    { -it.first.third },
                ).thenBy { it.second },
            )?.second ?: key
    }

    /** Query terms in the spelling the Arabic index holds. */
    fun resolve(
        terms: List<String>,
        vocabulary: QuranVocabulary,
    ): List<String> = terms.map { resolve(it, vocabulary) }
}
