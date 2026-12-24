import SwiftUI
import WidgetKit

private struct EventsEntry: TimelineEntry {
    let date: Date
    let rows: [WidgetEvent]
}

private struct EventsProvider: TimelineProvider {
    func placeholder(in context: Context) -> EventsEntry {
        snapshot(in: context)
    }

    func getSnapshot(in context: Context, completion: @escaping (EventsEntry) -> Void) {
        completion(snapshot(in: context))
    }

    private func snapshot(in context: Context) -> EventsEntry {
        entries(in: context, timeline: false)[0]
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<EventsEntry>) -> Void) {
        completion(Timeline(entries: entries(in: context, timeline: true), policy: .atEnd))
    }

    private func entries(in context: Context, timeline: Bool) -> [EventsEntry] {
        let now = Date.now
        let settings = WidgetCalendarSettings.read()
        let engine = settings.engine
        let prayers = WidgetPrayerStore.read()
        let library = ContentLibrary(events: ContentLibrary.loadEvents())
        var dates: Set<Date> = [now]
        if timeline {
            dates.formUnion(settings.timelineDates(from: now))
            for offset in 0 ... 7 {
                let day = engine.addingDays(offset, to: now)
                let timing = EventDayTiming(day, engine: engine, prayers: prayers)
                dates.formUnion([timing.fajr, timing.maghrib].filter { $0 > now })
            }
        }
        // Even at the smallest text size, a title, countdown and gap need over 24 points.
        let limit = max(1, Int(context.displaySize.height / 24))
        return dates.sorted().map { date in
            EventsEntry(date: date, rows: library.widgetEvents(at: date, engine: engine,
                                                               prayers: prayers, limit: limit))
        }
    }
}

struct EventsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "CalendarEvents", provider: EventsProvider()) { entry in
            EventsCard(rows: entry.rows)
                .containerBackground(.background, for: .widget)
                .widgetURL(WidgetEvent.calendarURL)
        }
        .configurationDisplayName("Calendar events")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}
