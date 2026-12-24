package com.aljaroudi.muntathir.core.literature

/**
 * Justifies Arabic verse with tatweel (ـ, kashida), the way printed dīwāns stretch each line to a common width.
 * Mirrors the Swift `Kashida`; offsets here are UTF-16 indices, as Kotlin strings and Compose text use.
 */
object Kashida {
    const val TATWEEL = 'ـ'

    /** The most tatweels one join takes, and the most joins one word stretches at, so no word balloons. */
    const val CAP = 4
    const val JOINS_PER_WORD = 2

    data class Insertion(
        val offset: Int,
        val count: Int,
    )

    class Line(
        val text: String,
        val inset: Float = 0f,
    )

    // Letters that connect to the letter after them, and those that connect only to the letter before.
    private val dualJoining = "ئبتثجحخسشصضطظعغفقكلمنهىيٮٯپچڤکگھی".toSet()
    private val rightJoining = "آأؤإاةدذرزوٱژ".toSet()
    private val alefs = "آأإاٱ".toSet()
    private const val LAM = 'ل'

    /** Where a tatweel may go in a line, best first: each word's last join, longest words first, then each word's next join back. */
    fun slots(line: String): List<Int> = ranked(line).first

    /** The slots, best first, and how many words have one: the first round, one tatweel per word. */
    private fun ranked(line: String): Pair<List<Int>, Int> {
        // Each word's letters, with the offset of each; harakat stay with their letter, so the tatweel goes after them.
        val letters = mutableListOf(mutableListOf<Pair<Char, Int>>())
        line.forEachIndexed { offset, char ->
            when {
                Character.getType(char) == Character.NON_SPACING_MARK.toInt() -> Unit
                char.isWhitespace() -> if (letters.last().isNotEmpty()) letters += mutableListOf<Pair<Char, Int>>()
                else -> letters.last() += char to offset
            }
        }
        val words =
            letters.map { word ->
                val joins =
                    (1 until word.size).filter { index ->
                        val previous = word[index - 1].first
                        val letter = word[index].first
                        // Anything else — an existing tatweel, punctuation, a digit — breaks the run of joins.
                        if (previous !in dualJoining ||
                            (letter !in dualJoining && letter !in rightJoining)
                        ) {
                            return@filter false
                        }
                        // لا keeps its ligature, and so does the name of God (لله in الله، لله، والله).
                        if (previous == LAM && letter in alefs) return@filter false
                        val name = word.subList(maxOf(0, index - 2), minOf(word.size, index + 2)).map { it.first }
                        "لله" !in name.joinToString("")
                    }
                word.size to joins.takeLast(JOINS_PER_WORD).map { word[it].second }
            }
        val order =
            words.withIndex().sortedWith(
                compareByDescending<IndexedValue<Pair<Int, List<Int>>>> {
                    it.value.first
                }.thenBy { it.index },
            )
        val result = mutableListOf<Int>()
        for (round in 0 until (words.maxOfOrNull { it.second.size } ?: 0)) {
            for ((_, word) in order) {
                val joins = word.second
                if (round < joins.size) result += joins[joins.size - 1 - round]
            }
        }
        return result to words.count { it.second.isNotEmpty() }
    }

    /** Spreads [count] tatweels evenly over the best slots, at most [CAP] to a slot; any excess is dropped. */
    fun insertions(
        line: String,
        count: Int,
    ): List<Insertion> {
        val (slots, words) = ranked(line)
        if (count <= 0 || slots.isEmpty()) return emptyList()
        // One per word before any word takes a second; more slots only once every used one is full.
        val used = minOf(slots.size, maxOf(minOf(words, count), (count + CAP - 1) / CAP))
        return slots
            .take(used)
            .mapIndexed { index, offset ->
                Insertion(
                    offset,
                    minOf(
                        CAP,
                        count / used + if (index < count % used) 1 else 0,
                    ),
                )
            }.sortedBy { it.offset }
    }

    fun apply(
        insertions: List<Insertion>,
        text: String,
    ): String {
        val result = StringBuilder(text)
        for (insertion in insertions.sortedByDescending { it.offset }) {
            result.insert(insertion.offset, TATWEEL.toString().repeat(insertion.count))
        }
        return result.toString()
    }

    fun stretch(
        line: String,
        count: Int,
    ): String = apply(insertions(line, count), line)

    /**
     * The edges lines stretch to, widest first. The widest line that fits unwrapped sets the first, and every line
     * that can reach it joins it; the widest line left sets the next. Long and short lines of mixed-meter verse
     * then each share an edge, and wide columns don't pull verse apart.
     * A line's inset counts toward its width, so indented stanzas end on the same edge.
     */
    fun tiers(
        lines: List<Line>,
        width: Float,
        measure: (String) -> Float,
    ): List<Float> {
        val remaining =
            lines
                .mapNotNull { line ->
                    val natural = measure(line.text) + line.inset
                    if (natural > width) null else natural to reach(line.text, measure) + line.inset
                }.sortedByDescending { it.first }
                .toMutableList()
        val result = mutableListOf<Float>()
        while (remaining.isNotEmpty()) {
            val widest = remaining.first().first
            result += widest
            remaining.removeAll { it.second >= widest }
        }
        return result
    }

    /** The widest [line] gets fully stretched, plus a tatweel of slack, as [count] allows. */
    private fun reach(
        line: String,
        measure: (String) -> Float,
    ): Float {
        val natural = measure(line)
        val limit = slots(line).size * CAP
        if (limit == 0) return natural
        val step = maxOf(0f, measure(stretch(line, 1)) - natural)
        return measure(stretch(line, limit)) + step
    }

    /**
     * The most tatweels that bring [line] to [target], or none if it can't get there with a modest stretch:
     * a short line left as written reads better than one pulled apart that still falls short.
     */
    fun count(
        line: String,
        target: Float,
        measure: (String) -> Float,
    ): Int {
        val limit = slots(line).size * CAP
        val natural = measure(line)
        if (limit == 0 || natural >= target) return 0
        val step = measure(stretch(line, 1)) - natural
        if (step <= 0f) return 0
        // Estimate from one tatweel's width, then correct: joining can change the advances around it.
        var count = minOf(limit, ((target - natural) / step).toInt())
        while (count > 0 && measure(stretch(line, count)) > target) count--
        while (count < limit && measure(stretch(line, count + 1)) <= target) count++
        return if (measure(stretch(line, count)) + step < target) 0 else count
    }

    /** Insertions for every newline-separated line of [text], each stretched to the widest tier it reaches, with offsets into the whole text. */
    fun justify(
        text: String,
        tiers: List<Float>,
        inset: Float = 0f,
        measure: (String) -> Float,
    ): List<Insertion> {
        val result = mutableListOf<Insertion>()
        var start = 0
        for (line in text.split('\n')) {
            val natural = measure(line) + inset
            val count =
                tiers
                    .asSequence()
                    .filter { natural < it }
                    .map { count(line, it - inset, measure) }
                    .firstOrNull { it > 0 } ?: 0
            result += insertions(line, count).map { Insertion(start + it.offset, it.count) }
            start += line.length + 1
        }
        return result
    }
}
