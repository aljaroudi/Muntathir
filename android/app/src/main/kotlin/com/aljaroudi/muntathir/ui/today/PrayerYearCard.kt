package com.aljaroudi.muntathir.ui.today

import android.graphics.Bitmap
import android.text.format.DateFormat
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.KeyboardArrowRight
import androidx.compose.material.icons.automirrored.outlined.ShowChart
import androidx.compose.material3.Card
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onVisibilityChanged
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.setProgress
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.toIntSize
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.aljaroudi.muntathir.R
import com.aljaroudi.muntathir.core.prayer.PrayerName
import com.aljaroudi.muntathir.ui.components.Formats
import com.aljaroudi.muntathir.ui.components.currentLocale
import com.aljaroudi.muntathir.ui.components.icon
import com.aljaroudi.muntathir.ui.components.title
import java.time.LocalDate
import java.time.ZoneId
import java.util.Date
import java.util.TimeZone
import kotlin.math.abs
import kotlin.math.roundToInt

private val curves =
    mapOf(
        PrayerName.Fajr to Color.Cyan,
        PrayerName.Dhuhr to Color.Yellow,
        PrayerName.Maghrib to Color.White,
    )

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun PrayerYearCard(
    viewModel: TodayViewModel,
    onSky: Boolean,
) {
    val graph by viewModel.graph.collectAsStateWithLifecycle()
    val data = graph
    val locale = currentLocale()
    val title = stringResource(R.string.prayer_times)
    Card(
        enabled = data != null,
        onClick = { data?.let { viewModel.selectYear(YearSelection(it.request.today)) } },
        modifier = Modifier.fillMaxWidth().testTag("yearCard").onVisibilityChanged { if (it) viewModel.showPreview() },
        shape = RoundedCornerShape(24.dp),
        colors = skyCardColors(onSky),
    ) {
        Column(Modifier.padding(20.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Icon(Icons.AutoMirrored.Outlined.ShowChart, null)
                Text(title, Modifier.weight(1f), style = MaterialTheme.typography.titleMedium)
                if (data != null) Text(Formats.number(data.request.today.year, locale))
                Icon(Icons.AutoMirrored.Outlined.KeyboardArrowRight, null)
            }
            val preview = Modifier.fillMaxWidth().height(88.dp)
            if (data == null) {
                Box(preview.background(MaterialTheme.colorScheme.surfaceVariant, RoundedCornerShape(12.dp)))
            } else {
                Plot(data.preview, data.request.today, data.request.place.zone, preview)
            }
        }
    }
    if (data?.detail != null) {
        val close = { viewModel.selectYear(null) }
        ModalBottomSheet(
            onDismissRequest = close,
            sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        ) {
            Column(
                Modifier.verticalScroll(rememberScrollState()).padding(16.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(title, Modifier.weight(1f), style = MaterialTheme.typography.titleLarge)
                    TextButton(onClick = close) { Text(stringResource(R.string.done)) }
                }
                YearDetail(data.detail, data.request, viewModel::selectYear)
            }
        }
    }
}

@Composable
private fun YearDetail(
    year: PrayerYear,
    request: YearRequest,
    select: (YearSelection) -> Unit,
) {
    val locale = currentLocale()
    val selection = requireNotNull(request.selection)
    val date = selection.date
    val day = request.engine.resolve(date)
    val index = request.engine.distance(year.start, date)
    val monthName = Formats.hijriMonth(day.month.month, locale)
    val lunar = "${Formats.number(day.day, locale)} $monthName ${Formats.number(day.month.year, locale)}"
    val civil = Formats.date(date, "EEEyMMMMd", locale)
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        for (hijri in listOf(false, true)) {
            FilterChip(selected = selection.hijri == hijri, onClick = {
                select(
                    selection.copy(hijri = hijri),
                )
            }, label = {
                Text(stringResource(if (hijri) R.string.hijri else R.string.gregorian))
            })
        }
    }
    Text(if (selection.hijri) lunar else civil, style = MaterialTheme.typography.titleMedium)
    Text(if (selection.hijri) civil else lunar, style = MaterialTheme.typography.bodyMedium)
    val context = LocalContext.current
    val use24Hour = DateFormat.is24HourFormat(context)
    val clock =
        remember(context, locale, use24Hour, request.place.zone) {
            DateFormat.getTimeFormat(context).apply { timeZone = TimeZone.getTimeZone(request.place.zone) }
        }
    val hours =
        remember(context, locale, use24Hour) {
            // Use UTC so daylight-saving transitions never move a wall-clock tick.
            val axis = DateFormat.getTimeFormat(context).apply { timeZone = TimeZone.getTimeZone("UTC") }
            (0..24 step 6).map { axis.format(Date(it * 3_600_000L)) }
        }
    val hourStyle = MaterialTheme.typography.labelSmall
    val measurer = rememberTextMeasurer()
    val axisWidth =
        with(LocalDensity.current) {
            hours.maxOf { measurer.measure(it, hourStyle).size.width }.toDp() + 6.dp
        }
    val readings =
        curves.keys.associateWith { prayer ->
            year.times[index][prayer]?.let { clock.format(Date.from(it)) } ?: "—"
        }
    val spoken = curves.keys.map { "${stringResource(it.title)} ${readings[it]}" }.joinToString()
    val title = stringResource(R.string.prayer_times)
    val last = year.times.lastIndex

    fun choose(i: Int) = select(selection.copy(date = year.start.plusDays(i.coerceIn(0, last).toLong())))
    CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
        Row(Modifier.height(290.dp)) {
            Column(Modifier.width(axisWidth).height(290.dp), verticalArrangement = Arrangement.SpaceBetween) {
                for (hour in hours) {
                    Text(hour, style = hourStyle)
                }
            }
            Plot(
                year,
                date,
                request.place.zone,
                Modifier
                    .weight(1f)
                    .height(290.dp)
                    .testTag("yearPlot")
                    .semantics {
                        contentDescription = title
                        stateDescription = "$civil, $lunar, $spoken"
                        progressBarRangeInfo = ProgressBarRangeInfo(index.toFloat(), 0f..last.toFloat(), last - 1)
                        setProgress {
                            choose(it.roundToInt())
                            true
                        }
                    }.pointerInput(year, selection.hijri) {
                        detectTapGestures { choose((it.x / size.width * last).roundToInt()) }
                    }.pointerInput(year, selection.hijri) {
                        detectHorizontalDragGestures { change, _ ->
                            choose((change.position.x / size.width * last).roundToInt())
                        }
                    },
                true,
            )
        }
        Row(Modifier.padding(start = axisWidth)) {
            for (month in 0..9 step 3) {
                val label =
                    if (selection.hijri) {
                        Formats.hijriMonth(month + 1, locale)
                    } else {
                        Formats.date(year.months[month], "MMM", locale)
                    }
                Text(label, Modifier.weight(1f), style = MaterialTheme.typography.labelSmall)
            }
        }
    }
    Row {
        for ((prayer, color) in curves) {
            Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
                Icon(
                    prayer.icon,
                    null,
                    Modifier.size(36.dp).background(Color(0xff19294d), CircleShape).padding(7.dp),
                    tint = color,
                )
                Text(stringResource(prayer.title), style = MaterialTheme.typography.bodyMedium)
                Text(readings.getValue(prayer), style = MaterialTheme.typography.titleMedium)
            }
        }
    }
}

@Composable
private fun Plot(
    year: PrayerYear,
    date: LocalDate,
    zone: ZoneId,
    modifier: Modifier,
    detail: Boolean = false,
) {
    val sky =
        remember(year) {
            Bitmap.createBitmap(year.sky, year.times.size, PrayerYear.ROWS, Bitmap.Config.ARGB_8888).asImageBitmap()
        }
    val background =
        remember(year, zone, detail) {
            Modifier.drawWithCache {
                val dx = size.width / year.times.lastIndex
                val paths =
                    curves.map { (prayer, color) ->
                        val path = Path()
                        var previous: Int? = null
                        year.times.forEachIndexed { i, times ->
                            val seconds = times[prayer]?.atZone(zone)?.toLocalTime()?.toSecondOfDay()
                            if (seconds != null) {
                                val y = size.height * seconds / 86400f
                                val last = previous
                                if (last == null || abs(seconds - last) > 43200) {
                                    path.moveTo(i * dx, y)
                                } else {
                                    path.lineTo(i * dx, y)
                                }
                            }
                            previous = seconds
                        }
                        path to color
                    }
                val outline = Color.Black.copy(alpha = 0.7f)
                val stroke = if (detail) 2.5.dp else 1.4.dp
                onDrawBehind {
                    drawImage(sky, dstSize = size.toIntSize())
                    if (detail) {
                        for (month in 3..9 step 3) {
                            val x = (year.months[month].toEpochDay() - year.start.toEpochDay()) * dx
                            val grid = Color.White.copy(alpha = 0.24f)
                            drawLine(grid, Offset(x, 0f), Offset(x, size.height), 0.75.dp.toPx())
                        }
                    }
                    for ((path, color) in paths) {
                        drawPath(path, outline, style = Stroke((stroke + 1.6.dp).toPx()))
                        drawPath(path, color, style = Stroke(stroke.toPx()))
                    }
                }
            }
        }
    Canvas(modifier.clip(RoundedCornerShape(12.dp)).then(background)) {
        val x = (date.toEpochDay() - year.start.toEpochDay()) * size.width / year.times.lastIndex
        drawLine(Color.White, Offset(x, 0f), Offset(x, size.height), 2.dp.toPx())
    }
}
