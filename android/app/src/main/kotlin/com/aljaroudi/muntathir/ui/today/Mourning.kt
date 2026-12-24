package com.aljaroudi.muntathir.ui.today

import androidx.compose.foundation.Canvas
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.MotionDurationScale
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalInspectionMode
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.delay
import kotlin.math.pow
import kotlin.math.sqrt

enum class MourningTheme {
    None,
    Muharram,
    Ashura,
    ImamAli,
    ;

    val grayscale get() = this == Muharram || this == Ashura

    companion object {
        fun resolve(
            month: Int,
            day: Int,
        ) = when {
            month == 1 && day == 10 -> Ashura
            month == 1 && day in 1..13 -> Muharram
            month == 9 && day in 19..21 -> ImamAli
            else -> None
        }
    }
}

private val monochrome = ColorFilter.colorMatrix(ColorMatrix().apply { setToSaturation(0f) })

internal fun Modifier.mourning(theme: MourningTheme) =
    if (theme.grayscale) graphicsLayer { colorFilter = monochrome } else this

private val crimson = Color(0xFF9B1026)
private val fault =
    listOf(
        Offset(.59f, .02f),
        Offset(.54f, .19f),
        Offset(.55f, .24f),
        Offset(.47f, .39f),
        Offset(.49f, .46f),
        Offset(.43f, .54f),
        Offset(.46f, .69f),
        Offset(.44f, .74f),
        Offset(.45f, .99f),
    )

private fun DrawScope.drip(
    origin: Offset,
    time: Float,
    distance: Float,
    fillTime: Float = 4.6f,
) {
    // Collect at the rim, pinch off, then accelerate under gravity.
    val phase = time % (fillTime + 1)
    val growth = (phase / fillTime).coerceAtMost(1f)
    val fall = (phase - fillTime).coerceAtLeast(0f)
    val radius = density * (.45f + 1.16f * sqrt(growth))
    val extension = growth * growth * 5 * density
    val tip = origin + Offset(0f, extension + fall * fall * distance * density)
    drawLine(
        crimson.copy(alpha = .78f),
        origin,
        origin + Offset(0f, extension * (1 - fall * 6).coerceAtLeast(0f)),
        density * (1.15f - .69f * growth.pow(6)),
    )
    drawCircle(
        Brush.radialGradient(
            listOf(Color(0xFFEB877D), crimson, Color(0xFF45050D)),
            tip - Offset(.36f, .4f) * radius,
            radius * 1.22f,
        ),
        radius,
        tip,
        alpha = 1 - fall * fall,
    )
}

internal enum class Effect { Rain, Card, Moon }

@Composable
internal fun MourningEffect(
    effect: Effect,
    modifier: Modifier,
) {
    val preview = LocalInspectionMode.current
    var time by remember(effect) { mutableFloatStateOf(if (preview) 3f else 0f) }
    LaunchedEffect(effect, preview) {
        if (preview) return@LaunchedEffect
        val scale = currentCoroutineContext()[MotionDurationScale]
        val start = withFrameNanos { it }
        while (true) {
            if (scale?.scaleFactor == 0f) {
                time = 3f
                break
            }
            withFrameNanos { time = (it - start) / 1e9f }
            delay(24)
        }
    }
    Canvas(modifier) {
        val t = time
        when (effect) {
            Effect.Rain -> {
                val count = (size.width / density / 8).toInt().coerceAtMost(160)
                repeat(count) { i ->
                    val depth = ((i * i * 37 + i * 17 + 53) % 251) / 251f
                    val x = (i * .618034f % 1f) * size.width
                    val speed = density * (36 + depth * 66)
                    val seed = ((i * i * 83 + i * 131 + 47) % 257) / 257f
                    val y = (seed + t * speed / size.height.coerceAtLeast(1f)) % 1f
                    val tip = Offset(x + (.5f - y) * size.height * .035f, y * size.height)
                    val tail = tip - Offset(-.035f, 1f) * (speed * .046f)
                    val tint = crimson.copy(alpha = (.15f + .28f * depth) * minOf(1f, (1 - y) * 5))
                    drawLine(
                        Brush.linearGradient(listOf(crimson.copy(alpha = 0f), tint), tail, tip),
                        tail,
                        tip,
                        density * (.85f + depth),
                        StrokeCap.Round,
                    )
                    val radius = density * (.52f + depth * .64f)
                    drawCircle(tint, radius, tip + Offset(0f, radius))
                }
            }

            Effect.Card -> {
                drip(Offset(size.width * .24f, size.height), t, 6f)
                drip(Offset(size.width * .82f, size.height), t * .83f + 1.5f, 6f)
            }

            Effect.Moon -> {
                val crackDuration = 1.1f
                val seepDuration = .7f
                val seepTime = t - crackDuration
                val wetStart = 5
                val wetSegments = (seepTime / seepDuration) * (fault.lastIndex - wetStart)
                val progress = (t / crackDuration).coerceAtMost(1f)
                for (i in 0 until fault.lastIndex) {
                    val start = fault[i] * size.width
                    val end = fault[i + 1] * size.width
                    val fraction = (progress * fault.lastIndex - i).coerceIn(0f, 1f)
                    if (fraction > 0) {
                        val tip = start + (end - start) * fraction
                        val light = Offset(.55f * density, 0f)
                        drawLine(Color.White.copy(alpha = .28f), start + light, tip + light, .35f * density)
                        drawLine(Color.Black.copy(alpha = .52f), start, tip, .82f * density)
                        val wet = (wetSegments - (i - wetStart)).coerceIn(0f, 1f)
                        if (i >= wetStart && wet > 0f) {
                            drawLine(crimson.copy(alpha = .68f), start, start + (end - start) * wet, .88f * density)
                        }
                    }
                }
                if (seepTime >= seepDuration) {
                    drip(fault.last() * size.width, seepTime - seepDuration, 30f, fillTime = 2.8f)
                }
            }
        }
    }
}
