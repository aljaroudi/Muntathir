package com.aljaroudi.muntathir.ui.reader

import android.graphics.Typeface
import android.text.Spanned
import android.text.style.ForegroundColorSpan
import android.text.style.LineHeightSpan
import android.view.View
import androidx.compose.material3.LocalContentColor
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.viewinterop.AndroidView
import com.aljaroudi.muntathir.R
import com.aljaroudi.muntathir.core.highlight.ReadingHighlight
import com.aljaroudi.muntathir.core.text.HadithLayout
import com.aljaroudi.muntathir.core.text.StyledText
import com.aljaroudi.muntathir.core.text.TextRange

/** Selectable reader text at a reading size: a [HighlightTextView] with saved highlights for [block]. */
@Composable
fun ReaderText(
    text: StyledText,
    block: String,
    sizeSp: Float,
    modifier: Modifier = Modifier,
    typeface: Typeface? = null,
    rightToLeft: Boolean = false,
    highlights: List<ReadingHighlight> = emptyList(),
    onHighlight: (List<TextRange>) -> Unit = {},
    canHighlight: (List<TextRange>) -> Boolean = { false },
    onOpenHighlights: (List<ReadingHighlight>) -> Unit = {},
    honorifics: Boolean = false,
    layout: HadithLayout? = null,
    configure: HighlightTextView.() -> Unit = {},
) {
    val color = LocalContentColor.current.toArgb()
    val subdued = LocalContentColor.current.copy(alpha = 0.65f).toArgb()
    val display = text.readingDisplay(honorifics, layout)
    AndroidView(
        factory = { context ->
            HighlightTextView(context).apply {
                includeFontPadding = false
                configure()
            }
        },
        update = { view ->
            view.setTextColor(color)
            view.textDirection = if (rightToLeft) View.TEXT_DIRECTION_RTL else View.TEXT_DIRECTION_FIRST_STRONG
            view.textAlignment = View.TEXT_ALIGNMENT_VIEW_START
            view.layoutDirection = if (rightToLeft) View.LAYOUT_DIRECTION_RTL else View.LAYOUT_DIRECTION_INHERIT
            val style = sizeSp to typeface
            if (view.getTag(R.id.reading_style) != style) {
                view.setTag(R.id.reading_style, style)
                view.applyReadingStyle(sizeSp, typeface)
            }
            view.copyDisplay = display.takeIf { honorifics }
            view.contentDescription = text.text.takeIf { honorifics }
            view.onHighlight = { onHighlight(display?.let { map -> it.map(map::sourceRange) } ?: it) }
            view.canHighlight = { canHighlight(display?.let { map -> it.map(map::sourceRange) } ?: it) }
            view.onOpenHighlights = onOpenHighlights
            view.render(
                display?.text ?: text,
                highlights,
                block,
                layoutKey = display to subdued,
                rangesOf = { highlight ->
                    val ranges = highlight.ranges(text.text, block)
                    display?.let { ranges.map(it::displayRange).filter { range -> range.length > 0 } } ?: ranges
                },
                decorate = { passage ->
                    val matn = layout?.matn
                    if (matn != null && display != null) {
                        val end = display.displayRange(TextRange(0, matn)).end
                        passage.setSpan(ForegroundColorSpan(subdued), 0, end, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
                        if (end < passage.length) {
                            val spacing =
                                LineHeightSpan { _, start, _, _, _, metrics ->
                                    if (start == end) metrics.ascent -= (view.textSize * 0.25f).toInt()
                                }
                            passage.setSpan(spacing, end, end + 1, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
                        }
                    }
                },
            )
        },
        modifier = modifier,
    )
}
