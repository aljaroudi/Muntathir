package com.aljaroudi.muntathir.core.rakaat

/**
 * Counts sujood from front-camera luminance (0…1, about 10 samples per second): covering the camera in
 * sujood darkens it. Port of Swift `RakaatDetector`; the CameraX producer is P5.2.
 */
class RakaatDetector(
    val target: Int,
) {
    init {
        require(target in 2..4) { "target must be 2…4" }
    }

    private var state = uniffi.muntathir_core.DetectorState(0, null, false, null, null, emptyList())
    val sujoodCount: Int get() = state.count
    val baseline: Double? get() = state.baseline
    val rakaat: Int get() = sujoodCount / 2
    val complete: Boolean get() = sujoodCount >= target * 2

    fun sample(
        light: Double,
        time: Double,
    ) {
        if (!complete) state = uniffi.muntathir_core.sampleLight(state, light, time, false)
    }

    companion object {
        const val MIN_LIGHT = 0.08
        const val MAX_GAP = 0.3
        const val HOLD = 0.5
        const val COVERED = 0.4
        const val UNCOVERED = 0.7
    }
}

/** Reports why calibration hasn't succeeded, after a 5 s countdown. Port of Swift `RakaatPreparation`. */
class RakaatPreparation {
    enum class Failure { TooDark, Unstable }

    private var darkSince: Double? = null
    private var lastTime: Double? = null

    fun sample(
        light: Double,
        elapsed: Double,
    ): Failure? {
        if (!light.isFinite() || light !in 0.0..1.0 || !elapsed.isFinite() || elapsed < 5) return null
        val last = lastTime
        if (last != null && elapsed <= last) return null
        if (last != null && elapsed - last > RakaatDetector.MAX_GAP) darkSince = null
        lastTime = elapsed
        if (light < RakaatDetector.MIN_LIGHT) {
            val since = darkSince ?: elapsed.also { darkSince = it }
            if (elapsed - since >= 1) return Failure.TooDark
        } else {
            darkSince = null
        }
        return if (elapsed >= 10) Failure.Unstable else null
    }
}
