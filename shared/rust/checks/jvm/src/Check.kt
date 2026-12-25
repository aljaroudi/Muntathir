import uniffi.muntathir_core.*
import kotlin.math.abs

fun main() {
    check(abs(qibla(40.7128, -74.0059)!! - 58.48) < 0.01)
    check(headingError(1.0, 359.0) == 2.0)
    check(baselineMonth(-14137) == 16199)
    check(baselineStart(16199) == -14137)
    check(verseIndex(12u, 30u) == 359u)
    check(readingMinutes(201u) == 2u)
    java.io.File("../../../../telegram/test/prayer-vectors.csv").forEachLine { row ->
        val fields = row.split(',')
        val day = java.time.LocalDate.parse(fields[4]).toEpochDay().toInt()
        val method = fields[3].replaceFirstChar { it.lowercase() }
        val times = prayerTimes(day, fields[1].toDouble(), fields[2].toDouble(), method, 10)
        check(times.joinToString(" ") { it.toLong().toString() } == fields[5]) { row }
    }
}
