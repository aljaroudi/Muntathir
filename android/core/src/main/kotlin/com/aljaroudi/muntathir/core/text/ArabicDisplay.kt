package com.aljaroudi.muntathir.core.text

/** UTF-16 boundaries for displaying a passage and saving selections against its source. */
class ArabicDisplay(
    val source: StyledText,
    showMarks: Boolean = false,
    honorifics: Boolean = false,
    layout: HadithLayout? = null,
) {
    private val displayed = IntArray(source.length + 1)
    private val original = IntArray(source.length + 1 + (layout?.breaks?.size ?: 0))
    val text: StyledText

    init {
        val plain = StringBuilder(source.length)
        var position = 0
        var nextBreak = 0

        fun appendUntil(end: Int) {
            while (position < end || layout?.breaks?.getOrNull(nextBreak)?.first == position) {
                val gap = layout?.breaks?.getOrNull(nextBreak)
                if (gap != null && gap.first == position) {
                    nextBreak++
                    val after = gap.last + 1
                    displayed.fill(plain.length, position, after)
                    plain.append('\n')
                    position = after
                    displayed[position] = plain.length
                    original[plain.length] = position
                    continue
                }
                val char = source.text[position++]
                if (showMarks || !isMark(char)) plain.append(char)
                displayed[position] = plain.length
                original[plain.length] = position
            }
        }
        if (honorifics) {
            for (match in phrases.findAll(source.text)) {
                appendUntil(match.range.first)
                val end = match.range.last + 1
                displayed.fill(plain.length, position, end)
                plain.append(
                    when {
                        match.groups[1] != null -> '﵌'
                        match.groups[2] != null -> '﵇'
                        else -> 'ﷻ'
                    },
                )
                position = end
                displayed[end] = plain.length
                original[plain.length] = end
            }
        }
        appendUntil(source.length)
        text =
            StyledText(
                plain.toString(),
                source.spans.mapNotNull { span ->
                    span.copy(start = displayed[span.start], end = displayEnd(span.end)).takeIf { it.start < it.end }
                },
            )
    }

    // A match ending inside a ligature still covers the whole glyph.
    private fun displayEnd(end: Int): Int {
        val index = displayed[end]
        return if (original[index] < end) index + 1 else index
    }

    fun displayRange(range: TextRange) = TextRange.of(displayed[range.location], displayEnd(range.end))

    fun sourceRange(range: TextRange) = TextRange.of(original[range.location], original[range.end])

    companion object {
        private fun phrase(text: String) =
            text
                .map { char ->
                    when (char) {
                        ' ' -> "[\\p{Zs}\\t]*"
                        'ى' -> "[ىيی]"
                        'ي' -> "[يی]"
                        'آ' -> "[آا]"
                        else -> char.toString()
                    } + if (char == ' ') "" else "[ـ\\p{M}]*"
                }.joinToString("")

        private val phrases =
            Regex(
                "(?<![\\p{L}\\p{M}])(?:" +
                    "(${phrase(
                        "صلى الله عليه وآله وسلم",
                    )}|${phrase("صلى الله عليه وآله")}|${phrase("صلى الله عليه وسلم")}|ﷺ)" +
                    "|(${phrase("عليه السلام")})|${phrase("جل جلاله")})(?![\\p{L}\\p{M}])",
            )

        fun isMark(char: Char) =
            char in '\u064b'..'\u0652' || char in '\u0656'..'\u0657' || char == '\u0670' ||
                char == '\u06e1' || char in '\u08f0'..'\u08f2'
    }
}
