package com.aljaroudi.muntathir.widgets

import android.content.Context
import android.view.LayoutInflater
import android.view.View.MeasureSpec
import android.widget.FrameLayout
import android.widget.TextView
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.LocalContext
import androidx.glance.LocalSize
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.appwidget.lazy.LazyColumn
import androidx.glance.appwidget.provideContent
import androidx.glance.layout.Column
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.padding
import com.aljaroudi.muntathir.R
import com.aljaroudi.muntathir.core.app.AppState
import com.aljaroudi.muntathir.core.app.AppTool
import com.aljaroudi.muntathir.core.calendar.EventLibrary
import com.aljaroudi.muntathir.ui.components.Formats
import com.aljaroudi.muntathir.ui.navigation.OpenRequest
import java.time.Instant
import kotlin.math.roundToInt

class EventsWidget : GlanceAppWidget() {
    override val sizeMode = SizeMode.Exact

    override suspend fun provideGlance(
        context: Context,
        id: GlanceId,
    ) {
        val deps = context.widgetDeps()
        provideContent {
            val app by deps.model().state.collectAsState()
            val revision by deps.updater().revision.collectAsState()
            val host = LocalContext.current
            val size = LocalSize.current
            val rows =
                remember(app, revision, size, host) {
                    eventRows(host, size, app, deps.events(), deps.clock().instant())
                }
            val open = OpenRequest.intent(host, AppTool.Calendar)
            WidgetSurface(R.drawable.widget_background, open) {
                when {
                    rows.isEmpty() -> {
                        WidgetText(host.getString(R.string.no_events), TITLE_SP)
                    }

                    rows.first().overflow -> {
                        // Allow scrolling if even one complete event exceeds the host at accessibility sizes.
                        LazyColumn {
                            item { EventRow(rows.first(), GlanceModifier.clickable(actionStartActivity(open))) }
                        }
                    }

                    else -> {
                        Column(GlanceModifier.fillMaxWidth()) {
                            rows.forEachIndexed { index, row ->
                                EventRow(row, GlanceModifier.padding(top = if (index == 0) 0.dp else GAP))
                            }
                        }
                    }
                }
            }
        }
    }
}

private const val TITLE_SP = 15f
private const val DETAIL_SP = 13f
private val GAP = 6.dp

internal data class EventLine(
    val title: String,
    val detail: String,
    val overflow: Boolean,
)

@Composable
private fun EventRow(
    row: EventLine,
    modifier: GlanceModifier,
) {
    Column(modifier.fillMaxWidth()) {
        WidgetText(row.title, TITLE_SP, GlanceModifier.fillMaxWidth(), WidgetFont.Strong, maxLines = Int.MAX_VALUE)
        WidgetText(row.detail, DETAIL_SP, GlanceModifier.fillMaxWidth(), WidgetFont.Secondary, maxLines = Int.MAX_VALUE)
    }
}

/** Measure the exact RemoteViews styles, including the system's nonlinear sp scaling and font fallback. */
internal fun eventRows(
    context: Context,
    size: DpSize,
    app: AppState,
    library: EventLibrary,
    now: Instant,
): List<EventLine> {
    val density = context.resources.displayMetrics.density
    val padding = 2 * (WIDGET_PADDING.value * density).roundToInt()
    val width = ((size.width.value * density).toInt() - padding).coerceAtLeast(1)
    var room = (size.height.value * density).toInt() - padding
    val locale = context.widgetLocale
    val engine = app.engine
    val today = engine.localDate(now)
    val sunset = app.prayerSettings.sunset(today)
    val firstDay = if (sunset != null && now >= sunset) today.plusDays(1) else today

    val parent = FrameLayout(context)

    fun label(
        font: WidgetFont,
        sp: Float,
    ) = (LayoutInflater.from(context).inflate(font.layout, parent, false) as TextView).apply { textSize = sp }

    fun TextView.heightOf(value: String): Int {
        text = value
        measure(MeasureSpec.makeMeasureSpec(width, MeasureSpec.EXACTLY), MeasureSpec.UNSPECIFIED)
        return measuredHeight
    }

    val title = label(WidgetFont.Strong, TITLE_SP)
    val detail = label(WidgetFont.Secondary, DETAIL_SP)
    val rows = mutableListOf<EventLine>()
    // Glance columns support at most ten direct children.
    for ((date, event) in library.upcomingEvents(firstDay, engine).take(10)) {
        val days = engine.distance(today, date)
        val timing =
            when (days) {
                0 -> Formats.relativeDay(0, locale)
                1 -> if (sunset == null) Formats.relativeDay(1, locale) else context.getString(R.string.tonight)
                else -> Formats.inDays(days, locale)
            }
        val name = event.title(locale)
        val hijri = "${Formats.number(event.day, locale)} ${Formats.hijriMonth(event.month, locale)}"
        val full = "$timing · $hijri"
        room -= title.heightOf(name)
        val info = if (detail.heightOf(full) <= room && detail.lineCount == 1) full else timing
        room -= detail.heightOf(info)
        if (room < 0 && rows.isNotEmpty()) break
        rows += EventLine(name, info, room < 0)
        room -= (GAP.value * density).roundToInt()
        if (room <= 0) break
    }
    return rows
}
