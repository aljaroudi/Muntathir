package com.aljaroudi.muntathir.ui.today

import org.junit.Assert.assertEquals
import org.junit.Test

class MourningThemeTest {
    @Test
    fun observances() {
        for (month in 1..12) {
            for (day in 1..30) {
                val theme = MourningTheme.resolve(month, day)
                assertEquals(month == 1 && day <= 13, theme.grayscale)
                assertEquals(month == 1 && day == 10, theme == MourningTheme.Ashura)
                assertEquals(month == 9 && day in 19..21, theme == MourningTheme.ImamAli)
            }
        }
    }
}
