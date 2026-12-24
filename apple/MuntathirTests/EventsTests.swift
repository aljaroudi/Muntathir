import Foundation
@testable import Muntathir
import Testing

struct EventsTests {
    @MainActor @Test func allEventsAppearOnceInMonthAndDayOrder() {
        let events = ContentLibrary().events
        #expect(events.isEmpty == false)
        let sections = (1 ... 12).map { EventsView.events(in: $0, from: events) }
        #expect(sections.flatMap(\.self).count == events.count)
        #expect(Set(sections.flatMap(\.self).map(\.id)) == Set(events.map(\.id)))
        for (index, section) in sections.enumerated() {
            #expect(section.allSatisfy { $0.month == index + 1 })
            #expect(section.map(\.day) == section.map(\.day).sorted())
        }
    }

    @MainActor @Test func dayThirtyAndSameDaySourceOrderArePreserved() {
        let events = [
            IslamicEvent(id: "last", month: 2, day: 30, title: ["en": "Last"]),
            IslamicEvent(id: "second", month: 2, day: 1, title: ["en": "Second"]),
            IslamicEvent(id: "first", month: 2, day: 1, title: ["en": "First"]),
            IslamicEvent(id: "other", month: 3, day: 1, title: ["en": "Other"]),
        ]
        #expect(EventsView.events(in: 2, from: events).map(\.id) == ["second", "first", "last"])
        #expect(EventsView.events(in: 1, from: events).isEmpty)
    }

    @Test func upcomingEventFollowsCorrectedDateAndMaghribBoundaries() throws {
        let zone = try #require(TimeZone(identifier: "Asia/Riyadh"))
        let month = HijriMonth(year: 1448, month: 8)
        let engine = try CalendarEngine(timeZone: zone, offsets: [.init(month: month, days: 1)])
        let date = engine.addingDays(2, to: engine.start(of: month))
        let preceding = engine.addingDays(-1, to: date)
        let earlier = engine.addingDays(-2, to: date)
        let location = SavedLocation(latitude: 21.4225, longitude: 39.8262, countryCode: "SA", timeZoneID: zone.identifier)
        let settings = WidgetPrayerSettings(location: location, method: .jafari, hiddenPrayers: [.sunset])
        let opening = try #require(settings.prayers(on: preceding).first { $0.name == .maghrib }?.date)
        let dawn = try #require(settings.prayers(on: date).first { $0.name == .fajr }?.date)
        let sunset = try #require(settings.sunset(on: preceding))
        #expect(sunset < opening)
        let closing = try #require(settings.prayers(on: date).first { $0.name == .maghrib }?.date)
        let library = ContentLibrary()

        for (instant, timing): (Date, ContentLibrary.EventTiming) in [
            (earlier, .countdown(.seconds(opening.timeIntervalSince(earlier)))),
            (preceding, .countdown(.seconds(opening.timeIntervalSince(preceding)))),
            (opening.addingTimeInterval(-1), .countdown(.seconds(1))),
            (opening, .tonight),
            (date, .tonight),
            (dawn.addingTimeInterval(-1), .tonight),
            (dawn, .today),
            (closing.addingTimeInterval(-1), .today),
        ] {
            let event = try #require(library.upcomingEvent(on: instant, engine: engine, prayers: settings))
            #expect(event.events.map(\.id) == ["husayn-birth", "husayn-enter-mecca"])
            #expect(event.timing == timing)
        }
        let next = try #require(library.upcomingEvent(on: closing, engine: engine, prayers: settings))
        #expect(next.events.map(\.id) == ["abbas-birth"])
        #expect(next.timing == .tonight)
    }

    @Test func upcomingEventUsesFixedFallbacks() throws {
        let engine = try CalendarEngine(timeZone: .gmt)
        let date = engine.addingDays(2, to: engine.start(of: .init(year: 1448, month: 8)))
        let earlier = engine.addingDays(-2, to: date)
        let library = ContentLibrary()
        #expect(library.upcomingEvent(on: earlier, engine: engine, prayers: nil)?.timing == .countdown(.seconds(151_200)))
        #expect(library.upcomingEvent(on: date.addingTimeInterval(-1), engine: engine, prayers: nil)?.timing == .tonight)
        #expect(library.upcomingEvent(on: date.addingTimeInterval(5 * 3600), engine: engine, prayers: nil)?.timing == .today)
        let nextDay = engine.addingDays(1, to: date)
        #expect(library.upcomingEvent(on: nextDay.addingTimeInterval(-21601), engine: engine, prayers: nil)?.events.first?.id == "husayn-birth")
        #expect(library.upcomingEvent(on: nextDay, engine: engine, prayers: nil)?.events.first?.id == "abbas-birth")
    }

    @Test func widgetEventsCountIndividualObservancesAcrossMaghribAndTheNewYear() throws {
        let month = HijriMonth(year: 1449, month: 1)
        let engine = try CalendarEngine(timeZone: .gmt, offsets: [.init(month: month, days: 1)])
        let tomorrow = engine.start(of: month)
        let today = engine.addingDays(-1, to: tomorrow)
        let maghrib = today.addingTimeInterval(18 * 3600)
        let library = ContentLibrary(events: [
            IslamicEvent(id: "last", month: 12, day: engine.resolve(today).day, title: [:]),
            IslamicEvent(id: "first", month: 1, day: 1, title: [:]),
            IslamicEvent(id: "second", month: 1, day: 1, title: [:]),
            IslamicEvent(id: "later", month: 4, day: 3, title: [:]),
        ])
        let before = library.widgetEvents(at: today, engine: engine, prayers: nil, limit: 2)
        #expect(before.map(\.event.id) == ["last", "first"])
        #expect(before.map(\.daysAway) == [0, 1])
        let after = library.widgetEvents(at: maghrib, engine: engine, prayers: nil, limit: 3)
        #expect(after.map(\.event.id) == ["first", "second", "later"])
        #expect(after.map(\.tonight) == [true, true, false])
        #expect(after.first?.daysAway == 0)
        #expect(after[2].daysAway > 80)
        let midnight = library.widgetEvents(at: tomorrow, engine: engine, prayers: nil, limit: 1)
        #expect(midnight.first?.daysAway == 0)
        #expect(midnight.first?.tonight == true)
        #expect(library.widgetEvents(at: today, engine: engine, prayers: nil, limit: 2).last?.tonight == false)
    }
}
