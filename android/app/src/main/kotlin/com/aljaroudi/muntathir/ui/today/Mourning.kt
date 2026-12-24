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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalInspectionMode
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.delay
import kotlin.math.sin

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
        Offset(.42f, .28f),
        Offset(.56f, .37f),
        Offset(.37f, .59f),
        Offset(.54f, .64f),
        Offset(.45f, .99f),
    )

private fun DrawScope.drip(
    origin: Offset,
    time: Float,
    distance: Float,
) {
    val flow = time + .48f * sin(time * 1.1f + origin.x / density * .04f)
    val phase = flow.coerceAtLeast(0f) % 3.7f / 3.7f
    val fall = ((phase - .72f) / .28f).coerceAtLeast(0f)
    val tip = origin + Offset(0f, (phase * 8 + fall * fall * distance) * density)
    val tint = crimson.copy(alpha = 1 - fall * fall)
    drawLine(tint, if (fall == 0f) origin else tip - Offset(0f, 4 * density), tip, density * 2f, StrokeCap.Round)
    drawCircle(tint, density * (1.3f + phase * 1.4f), tip)
}

internal enum class Effect { Rain, Card, Sun, Moon }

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
                    val y = ((((i * i * 83 + i * 131 + 47) % 257) / 257f + t * (.32f + depth * .45f)) % 1f)
                    val tip = Offset(x, y * size.height)
                    val tint = crimson.copy(alpha = (.45f + .5f * depth) * minOf(1f, (1 - y) * 5))
                    drawLine(
                        tint,
                        tip - Offset(0f, density * (3 + depth * 7)),
                        tip,
                        density * (1 + depth),
                        StrokeCap.Round,
                    )
                    drawCircle(tint, density * (.8f + depth), tip)
                }
            }

            Effect.Card -> {
                drip(Offset(size.width * .24f, size.height), t, 6f)
                drip(Offset(size.width * .82f, size.height), t * .83f + 1.5f, 6f)
            }

            Effect.Sun -> {
                drip(Offset(center.x, size.height * .98f), t, 28f)
            }

            Effect.Moon -> {
                val progress = (t / 1.4f).coerceAtMost(1f)
                for (i in 0 until fault.lastIndex) {
                    val start = fault[i] * size.width
                    val end = fault[i + 1] * size.width
                    val fraction = (progress * fault.lastIndex - i).coerceIn(0f, 1f)
                    if (fraction > 0) {
                        val tip = start + (end - start) * fraction
                        drawLine(Color(0xFF271619), start, tip, 2f * density, StrokeCap.Round)
                        drawLine(crimson.copy(alpha = ((t - 1.4f) * 2).coerceIn(0f, 1f)), start, tip, density)
                    }
                }
                if (t >= 1.4f) drip(fault.last() * size.width, t - 1.4f, 30f)
            }
        }
    }
}
