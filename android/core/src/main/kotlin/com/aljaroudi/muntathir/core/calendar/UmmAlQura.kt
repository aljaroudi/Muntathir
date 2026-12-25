package com.aljaroudi.muntathir.core.calendar

import java.time.LocalDate
import java.time.chrono.HijrahChronology
import java.time.chrono.HijrahDate
import java.time.temporal.ChronoField

/**
 * Umm al-Qura month starts exported from Apple's calendar (`shared/ummalqura.json`), so Android, the JVM
 * and iOS share one baseline. `HijrahChronology` covers dates outside the exported range.
 */
object UmmAlQura {
    val coverage = HijriMonth(1349, 12)..HijriMonth(1501, 1)

    fun start(month: HijriMonth): LocalDate {
        uniffi.muntathir_core.baselineStart(month.index)?.let { return LocalDate.ofEpochDay(it.toLong()) }
        return LocalDate.from(HijrahChronology.INSTANCE.date(month.year, month.month, 1))
    }

    fun length(month: HijriMonth): Int = (start(month.advanced(1)).toEpochDay() - start(month).toEpochDay()).toInt()

    fun month(date: LocalDate): HijriMonth {
        val day = date.toEpochDay()
        if (day in Int.MIN_VALUE..Int.MAX_VALUE) {
            uniffi.muntathir_core.baselineMonth(day.toInt())?.let { return HijriMonth(it / 12, it % 12 + 1) }
        }
        val hijrah = HijrahDate.from(date)
        return HijriMonth(hijrah.get(ChronoField.YEAR), hijrah.get(ChronoField.MONTH_OF_YEAR))
    }
}
