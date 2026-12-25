import Foundation

struct IslamicEvent: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let month: Int
    let day: Int
    let title: [String: String]
    /// Optional Hijri year (AH). Negative values are before the Hijra.
    let year: Int?
    private let linkedFigureIDs: [String]?

    var figureIDs: [String] {
        linkedFigureIDs ?? []
    }

    private enum CodingKeys: String, CodingKey {
        case id, month, day, title, year
        case linkedFigureIDs = "figure_ids"
    }

    init(id: String, month: Int, day: Int, year: Int? = nil, title: [String: String], figureIDs: [String]? = nil) {
        self.id = id
        self.month = month
        self.day = day
        self.title = title
        self.year = year
        linkedFigureIDs = figureIDs
    }

    private func bundle(for locale: Locale) -> Bundle {
        let language = Bundle.preferredLocalizations(from: Bundle.main.localizations, forPreferences: [locale.identifier]).first ?? "en"
        return Bundle.main.url(forResource: language, withExtension: "lproj").flatMap(Bundle.init(url:)) ?? .main
    }

    func title(locale: Locale) -> String {
        let language = locale.language.languageCode?.identifier ?? "en"
        let key = language == "zh" ? "zh-\(locale.language.script?.identifier ?? "Hans")" : language
        return title[key] ?? title["en"] ?? id
    }

    /// Localized AH year for separate SwiftUI presentation; `nil` when the source has no year.
    func yearText(locale: Locale) -> String? {
        guard let year else { return nil }
        let format = String(localized: "%lld AH", bundle: bundle(for: locale), locale: locale)
        return String(format: format, locale: locale, year)
    }
}

struct Ayah: Identifiable, Sendable {
    let surah: Int
    let number: Int
    let text: String
    var translations: [String: String] = [:]

    var selectedTranslationText: String? {
        // Database reads include only the shared selected translation.
        translations.values.first
    }

    var id: String {
        "\(surah):\(number)"
    }
}

struct ContentLibrary: Sendable {
    let events: [IslamicEvent]
    let verses: [Ayah]

    init(bundle: Bundle = .main) {
        events = Self.loadEvents(bundle: bundle)
        let dailyIDs = bundle.url(forResource: "quran-daily-ids", withExtension: "json")
            .flatMap { try? Data(contentsOf: $0) }
            .flatMap { try? JSONDecoder().decode([Int].self, from: $0) } ?? []
        let records = QuranDatabase(bundle: bundle).verses(ids: Set(dailyIDs))
        verses = dailyIDs.count == 360 && dailyIDs.allSatisfy { records[$0] != nil }
            ? dailyIDs.compactMap { records[$0] } : []
    }

    init(events: [IslamicEvent], verses: [Ayah] = []) {
        self.events = events
        self.verses = verses
    }

    /// Just the observances, without opening the Quran databases for the daily verses.
    static func loadEvents(bundle: Bundle = .main) -> [IslamicEvent] {
        bundle.url(forResource: "events", withExtension: "json")
            .flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode([IslamicEvent].self, from: $0) } ?? []
    }

    func events(on day: ResolvedDay) -> [IslamicEvent] {
        events.filter { $0.month == day.month.month && $0.day == day.day }
    }

    func nextEventDate(onOrAfter date: Date, engine: CalendarEngine) -> Date? {
        guard !events.isEmpty else { return nil }
        let today = engine.gregorian.startOfDay(for: date)
        let month = engine.resolve(today).month
        return (0 ... 12).lazy.compactMap { offset -> Date? in
            let candidate = month.advanced(offset)
            return engine.days(in: candidate).first {
                $0 >= today && !events(on: engine.resolve($0)).isEmpty
            }
        }.first
    }

    enum EventTiming: Equatable {
        case today, tonight, countdown(Duration)
    }

    func upcomingEvent(on date: Date, engine: CalendarEngine, prayers: WidgetPrayerSettings?)
        -> (events: [IslamicEvent], timing: EventTiming)?
    {
        let current = EventDayTiming(date, engine: engine, prayers: prayers)
        guard let eventDate = nextEventDate(onOrAfter: current.day, engine: engine) else { return nil }
        let timing: EventTiming
        if eventDate == current.day {
            timing = current.tonight ? .tonight : .today
        } else {
            let preceding = engine.addingDays(-1, to: eventDate)
            let opening = EventDayTiming(preceding, engine: engine, prayers: prayers).maghrib
            timing = .countdown(.seconds(opening.timeIntervalSince(date)))
        }
        return (events(on: engine.resolve(eventDate)), timing)
    }

    static func verseDay(on date: Date, engine: CalendarEngine, prayerSettings: WidgetPrayerSettings? = nil) -> ResolvedDay {
        let sunset = prayerSettings?.sunset(on: date)
        return engine.resolve(sunset.map { date >= $0 } == true ? engine.addingDays(1, to: date) : date)
    }

    func verse(on date: Date, engine: CalendarEngine, prayerSettings: WidgetPrayerSettings? = nil) -> Ayah? {
        verse(on: Self.verseDay(on: date, engine: engine, prayerSettings: prayerSettings))
    }

    func verse(on day: ResolvedDay) -> Ayah? {
        guard (1 ... 12).contains(day.month.month), (1 ... 30).contains(day.day) else { return nil }
        let index = (day.month.month - 1) * 30 + day.day - 1
        return verses.indices.contains(index) ? verses[index] : nil
    }
}

struct EventDayTiming {
    let day: Date
    let tonight: Bool
    let fajr: Date
    let maghrib: Date

    init(_ date: Date, engine: CalendarEngine, prayers: WidgetPrayerSettings?) {
        let calendar = engine.gregorian
        let today = calendar.startOfDay(for: date)
        let times = prayers?.prayers(on: today) ?? []
        fajr = times.first { $0.name == .fajr }?.date
            ?? calendar.date(bySettingHour: 5, minute: 0, second: 0, of: today)!
        maghrib = times.first { $0.name == .maghrib }?.date
            ?? calendar.date(bySettingHour: 18, minute: 0, second: 0, of: today)!
        day = date >= maghrib ? engine.addingDays(1, to: today) : today
        tonight = date < fajr || date >= maghrib
    }
}

struct WidgetEvent: Sendable {
    static let calendarURL = URL(string: "muntathir://calendar")!
    let event: IslamicEvent
    let daysAway: Int
    let tonight: Bool
}

extension ContentLibrary {
    func widgetEvents(at date: Date, engine: CalendarEngine, prayers: WidgetPrayerSettings?, limit: Int) -> [WidgetEvent] {
        let current = EventDayTiming(date, engine: engine, prayers: prayers)
        var rows: [WidgetEvent] = []
        var cursor = current.day
        while rows.count < limit, let day = nextEventDate(onOrAfter: cursor, engine: engine) {
            let distance = engine.distance(current.day, day)
            for event in events(on: engine.resolve(day)).prefix(limit - rows.count) {
                rows.append(WidgetEvent(event: event, daysAway: distance, tonight: day == current.day && current.tonight))
            }
            cursor = engine.addingDays(1, to: day)
        }
        return rows
    }
}
