package com.aljaroudi.muntathir.core.text

import uniffi.muntathir_core.dictionaryKey
import uniffi.muntathir_core.dictionaryStems

object LexiconSpelling {
    fun spell(text: String): String = dictionaryKey(text, false)

    fun normalize(text: String): String = dictionaryKey(text, true)

    fun stems(word: String): List<String> = dictionaryStems(word)
}
