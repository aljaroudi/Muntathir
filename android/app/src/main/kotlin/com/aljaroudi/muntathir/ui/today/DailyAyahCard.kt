package com.aljaroudi.muntathir.ui.today

import android.content.ClipData
import android.os.Build
import android.widget.Toast
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.MenuBook
import androidx.compose.material.icons.outlined.ContentCopy
import androidx.compose.material.icons.outlined.MoreVert
import androidx.compose.material.icons.outlined.Share
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.ClipEntry
import androidx.compose.ui.platform.LocalClipboard
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.aljaroudi.muntathir.R
import com.aljaroudi.muntathir.core.quran.Ayah
import com.aljaroudi.muntathir.core.quran.QuranReference
import com.aljaroudi.muntathir.data.QuranDatabase
import com.aljaroudi.muntathir.ui.quran.VerseActions
import com.aljaroudi.muntathir.ui.reader.readingDisplay
import com.aljaroudi.muntathir.ui.theme.QuranFont
import kotlinx.coroutines.launch
import java.util.Locale
import kotlin.math.ceil

/** The selected translation beside Arabic; the schedule is loaded with only that translation, if any. */
fun dailyTranslation(ayah: Ayah): String? = ayah.translations.values.firstOrNull()

/** Swift `DailyAyahCard`. */
@Composable
fun DailyAyahCard(
    ayah: Ayah,
    surahNames: Map<Int, String>,
    onSky: Boolean,
    locale: Locale,
    modifier: Modifier = Modifier,
) {
    val reference = QuranReference.display(ayah.id, locale.language, surahNames)
    val translation = dailyTranslation(ayah)
    val shape = RoundedCornerShape(28.dp)
    Box(
        modifier
            .fillMaxWidth()
            .clip(shape)
            .border(1.dp, MaterialTheme.colorScheme.primary.copy(alpha = 0.15f), shape),
    ) {
        if (onSky) {
            Box(
                Modifier.matchParentSize().background(skyCardColor(true)),
            )
        } else {
            AyahBackground(Modifier.matchParentSize())
        }
        CompositionLocalProvider(
            androidx.compose.material3.LocalContentColor provides MaterialTheme.colorScheme.onSurface,
        ) {
            Column(Modifier.padding(20.dp).widthIn(max = 640.dp), verticalArrangement = Arrangement.spacedBy(20.dp)) {
                Row(verticalAlignment = androidx.compose.ui.Alignment.CenterVertically) {
                    Icon(
                        Icons.AutoMirrored.Outlined.MenuBook,
                        contentDescription = null,
                        tint = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    Text(
                        stringResource(R.string.daily_ayah),
                        style = MaterialTheme.typography.titleSmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.padding(start = 8.dp).weight(1f),
                    )
                    VerseActions(ayah, translation, reference, Modifier.testTag("share-daily-ayah"))
                }
                SelectionContainer {
                    Column(verticalArrangement = Arrangement.spacedBy(20.dp)) {
                        AyahArabic(ayah.text.readingDisplay(), Modifier.testTag("daily-ayah-text"))
                        translation?.let {
                            Text(
                                it,
                                textAlign = TextAlign.Center,
                                style = MaterialTheme.typography.bodyLarge,
                                modifier = Modifier.fillMaxWidth().testTag("daily-ayah-translation"),
                            )
                        }
                    }
                }
                Text(
                    reference,
                    style = MaterialTheme.typography.labelMedium.copy(fontFeatureSettings = "tnum"),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    textAlign = TextAlign.End,
                    modifier = Modifier.fillMaxWidth(),
                )
            }
        }
    }
}

/** Arabic verse text, always right to left, in the Hafs font at the reading size (28 sp × 100% for now). */
@Composable
fun AyahArabic(
    text: String,
    modifier: Modifier = Modifier,
    size: Float = 28f,
) {
    CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl) {
        Text(
            text,
            fontFamily = QuranFont,
            fontSize = size.sp,
            lineHeight = (size * 1.75f).sp,
            textAlign = TextAlign.Center,
            modifier = modifier.fillMaxWidth(),
        )
    }
}

/** Swift `ShareArtwork` palette: flat paper, dark ink and the brand emerald. */
object ShareArtworkColors {
    val Paper = Color(0xFFFAF6EC)
    val Ink = Color(0xFF1F2A26)
    val Secondary = Color(0xFF4A554F)
    val Tertiary = Color(0xFF6B746F)
    val Hairline = Color(0xFFD9D2C0)
    val Accent = Color(0xFF0D664F)
}

/** Swift `AyahShareArtwork` + `ShareArtwork`: 540 dp wide, at least 4:3, centered text above a footer. */
@Composable
fun AyahShareArtwork(
    ayah: Ayah,
    translation: String?,
    reference: String,
) {
    Column(
        Modifier
            .width(ShareImageSpec.WIDTH_DP.dp)
            .heightIn(min = ShareImageSpec.MIN_HEIGHT_DP.dp)
            .background(ShareArtworkColors.Paper)
            .padding(start = 40.dp, end = 40.dp, top = 48.dp, bottom = 28.dp),
    ) {
        Spacer(Modifier.weight(1f))
        Column(
            verticalArrangement = Arrangement.spacedBy(24.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            CompositionLocalProvider(LocalContentColor provides ShareArtworkColors.Ink) {
                AyahArabic(ayah.text)
            }
            translation?.let {
                Box(Modifier.width(28.dp).height(1.dp).background(ShareArtworkColors.Accent))
                Text(
                    it,
                    // Follow the translation's own script, not the app language.
                    style = MaterialTheme.typography.bodyLarge.copy(textDirection = TextDirection.Content),
                    color = ShareArtworkColors.Secondary,
                    textAlign = TextAlign.Center,
                    modifier = Modifier.fillMaxWidth(),
                )
            }
        }
        // Weights split any room left under 4:3; long text keeps at least 40 dp above the footer.
        Spacer(Modifier.height(40.dp))
        Spacer(Modifier.weight(1f))
        ShareFooter(reference)
    }
}

@Composable
private fun ShareFooter(reference: String) {
    Column {
        HorizontalDivider(thickness = 1.dp, color = ShareArtworkColors.Hairline)
        Row(
            Modifier.padding(top = 14.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            Text(
                reference,
                style = MaterialTheme.typography.bodySmall.copy(fontFeatureSettings = "tnum"),
                color = ShareArtworkColors.Tertiary,
                maxLines = 2,
                modifier = Modifier.weight(1f),
            )
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Image(
                    painterResource(R.drawable.ic_share_mark),
                    contentDescription = null,
                    modifier = Modifier.size(28.dp).clip(RoundedCornerShape(7.dp)),
                )
                Column {
                    Text(
                        stringResource(R.string.muntathir),
                        style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold),
                        color = ShareArtworkColors.Accent,
                    )
                    Text(
                        "منتظر.com",
                        style = MaterialTheme.typography.labelSmall.copy(textDirection = TextDirection.Ltr),
                        color = ShareArtworkColors.Tertiary,
                    )
                }
            }
        }
    }
}

/** Swift `AyahBackground`: a wash, two glows, accent contours and a fixed paper grain. */
@Composable
fun AyahBackground(
    modifier: Modifier = Modifier,
    dark: Boolean = isSystemInDarkTheme(),
) {
    val accent = MaterialTheme.colorScheme.primary
    Canvas(modifier.clearAndSetSemantics {}) {
        val wash =
            if (dark) {
                listOf(Color(0.04f, 0.21f, 0.18f), Color(0.06f, 0.12f, 0.17f))
            } else {
                listOf(Color(0.77f, 0.89f, 0.82f), Color(0.98f, 0.93f, 0.81f))
            }
        val rtl = layoutDirection == LayoutDirection.Rtl
        val leading = if (rtl) size.width else 0f
        val trailing = size.width - leading
        drawRect(Brush.linearGradient(wash, Offset(leading, 0f), Offset(trailing, size.height)))
        drawRect(
            Brush.radialGradient(
                listOf(Color(0.29f, 0.70f, 0.55f, 0.32f * 0.7f), Color.Transparent),
                center = Offset(leading, 0f),
                radius = size.width * 0.85f,
            ),
        )
        drawRect(
            Brush.radialGradient(
                listOf(Color(0.88f, 0.70f, 0.36f, (if (dark) 0.16f else 0.3f) * 0.7f), Color.Transparent),
                center = Offset(trailing, size.height),
                radius = size.width * 0.7f,
            ),
        )
        val unit = density
        for (index in 0 until 4) {
            val inset = index * 22f * unit
            drawOval(
                accent.copy(alpha = if (dark) 0.14f else 0.09f),
                topLeft = Offset(size.width * 0.62f + inset, -size.height * 0.6f + inset),
                size = Size(size.width * 0.95f, size.height * 1.5f),
                style = Stroke(0.7f * unit),
            )
        }
        // Fixed positions keep the texture identical between renders.
        val dot = 0.4f * unit
        for (row in 0 until ceil(size.height / (4 * unit)).toInt()) {
            for (column in 0 until ceil(size.width / (4 * unit)).toInt()) {
                // 64-bit with truncating remainders, exactly like Swift's Int arithmetic.
                val seed = (row * 73_856_093L) xor (column * 19_349_663L)
                val x = (column * 4 + (seed % 17) / 5f) * unit
                val y = (row * 4 + ((seed / 17) % 17) / 5f) * unit
                val color = if (seed % 2 == 0L) Color.Black.copy(alpha = 0.08f) else Color.White.copy(alpha = 0.16f)
                drawCircle(color, dot, Offset(x + dot, y + dot))
            }
        }
    }
}
