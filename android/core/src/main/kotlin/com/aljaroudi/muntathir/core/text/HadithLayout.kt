package com.aljaroudi.muntathir.core.text

/** UTF-16 offsets in the unmodified passage. Keep in sync with HadithLayout.swift. */
class HadithLayout(
    text: String,
) {
    val matn = matnStart(text)
    val breaks =
        speech.findAll(text).map { it.groups[1]!!.range }.toMutableList().apply {
            if (matn != null && none { it.last + 1 == matn }) {
                var start = matn
                while (start > 0 && text[start - 1].isWhitespace() && text[start - 1] != '\n') start--
                if (start > 0 && text[start - 1] != '\n') {
                    add(start until matn)
                    sortBy { it.first }
                }
            }
        }

    companion object {
        // Full text keeps the marks. Capture only the gap after قال: or between قال قال.
        private const val SAID = """ق[ـ\p{M}\p{Cf}]*ا[ـ\p{M}\p{Cf}]*ل[ـ\p{M}\p{Cf}]*+"""
        private const val GAP = """[\p{Zs}\t\p{Cf}]"""
        private val speech =
            Regex("""(?<![\p{L}\p{M}\p{N}])$SAID(?:$GAP*:|(?=$GAP+$SAID(?![\p{L}\p{N}])))($GAP*)(?=[^\s\p{Cf}\p{Z}])""")

        // Stop at the first report or first-person account, skipping قال حدثنا and similar relays.
        private const val RELAY = """(?:عن|حدثنا|حدثني|[اأ]خبرنا|[اأ]خبرني|[اأ]نبأنا|روى)"""
        private const val REPORT = """قال(?:\s*+:\s*+|\s++)(?![:\s]|$RELAY(?!\p{L}))(?=.)"""
        private const val ACCOUNT =
            """(?=(?:[اأ]ن\s+(?:النبي|رسول\s+الله|[اأ]با\s+(?:جعفر|عبد\s+الله))|سألته|سألت|سمعت|قلت(?!\s+عن\s))\s)"""
        private val terminal =
            Regex("""(?<!\p{L})(?:$REPORT|$ACCOUNT|عليه\s+السلام\s*\)?\s*:\s*(?=\S))""")
        private val transmission =
            Regex("""(?:^|\s)(?:و?$RELAY|ب[اإ]سناده)\s+""")
        private val ambiguous =
            Regex("""[.؟!«»"]|\n\s*\n|(?:^|\s)(?:قلت\s+عن|فقال|ح\s+وحدثنا|قال\s*:?\s*عن\s)""")

        fun matnStart(text: String): Int? {
            val positions = IntArray(minOf(text.length, 1200))
            val plain = StringBuilder()
            for (index in positions.indices) {
                val char = text[index]
                if (char.isSurrogate()) return null
                if (char == 'ـ' || char.category == CharCategory.FORMAT ||
                    char.category == CharCategory.NON_SPACING_MARK
                ) {
                    continue
                }
                positions[plain.length] = index
                plain.append(char)
            }
            val hit = terminal.find(plain) ?: return null
            val prefix = plain.substring(0, hit.range.first)
            val links = transmission.findAll(prefix).toList()
            val first = links.firstOrNull() ?: return null
            if (first.range.first >= 120 || ambiguous.containsMatchIn(prefix)) return null
            // A single عن can just mean “about”.
            if (links.size == 1 && "عن" in first.value && "عليه" !in prefix) return null
            return positions[hit.range.last + 1]
        }

        fun preview(
            source: String,
            terms: List<String>,
        ): String {
            val start = matnStart(source) ?: return source
            if (SearchMatch.ranges(source.substring(0, start), terms).isNotEmpty()) return source
            return source.substring(start)
        }
    }
}
