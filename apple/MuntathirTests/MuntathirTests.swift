import Foundation
@testable import Muntathir
import Testing

struct CalendarTests {
    let zone = TimeZone(identifier: "Asia/Riyadh")!
    @Test func nextEventUsesCorrectedCivilDays() throws {
        let content = ContentLibrary()
        for zoneID in ["Asia/Riyadh", "America/New_York"] {
            let zone = try #require(TimeZone(identifier: zoneID))
            let month = HijriMonth(year: 1448, month: 1)
            let engine = try CalendarEngine(timeZone: zone, offsets: [.init(month: month, days: 1)])
            let eventDates = (0 ... 13).flatMap { engine.days(in: month.advanced($0)) }
                .filter { !content.events(on: engine.resolve($0)).isEmpty }
            for date in eventDates.prefix(20) {
                let noon = try #require(engine.gregorian.date(byAdding: .hour, value: 12, to: date))
                #expect(content.nextEventDate(onOrAfter: noon, engine: engine) == date)
                let tomorrow = engine.addingDays(1, to: date)
                let expected = eventDates.first { $0 >= tomorrow }
                if let expected {
                    #expect(content.nextEventDate(onOrAfter: tomorrow, engine: engine) == expected)
                }
                let before = engine.addingDays(-2, to: date)
                if content.nextEventDate(onOrAfter: before, engine: engine) == date {
                    #expect(engine.distance(before, date) == 2)
                }
            }
        }
    }

    @MainActor @Test func nextEventCrossesYearBoundaryAndFormatsDayCounts() throws {
        let engine = try CalendarEngine(timeZone: zone)
        let content = ContentLibrary()
        let lastDay = try #require(engine.days(in: HijriMonth(year: 1448, month: 12)).last)
        let today = engine.gregorian.startOfDay(for: lastDay)
        let next = try #require(content.nextEventDate(onOrAfter: engine.addingDays(1, to: today), engine: engine))
        #expect(engine.resolve(next).month.year == 1449)
        for days in [1, 2] {
            let text = CalendarScreen.countdownText(days: days, locale: Locale(identifier: "en_US"))
            #expect(text == (days == 1 ? "in 1 day" : "in 2 days"))
        }
    }

    @Test func baselineAndManualPrecedence() throws {
        let month = HijriMonth(year: 1448, month: 1)
        let base = try CalendarEngine(timeZone: zone)
        let moved = base.addingDays(1, to: base.start(of: month))
        let confirmed = MonthCorrection(month: month, start: CivilDate(base.start(of: month), in: zone), provenance: .confirmed, sourceID: "example")
        let manual = MonthCorrection(month: month, start: CivilDate(moved, in: zone), provenance: .manual, sourceID: nil)
        let engine = try CalendarEngine(timeZone: zone, manual: [manual], confirmed: [confirmed])
        #expect(engine.resolve(moved).day == 1)
        #expect(engine.resolve(moved).provenance == .manual)
        #expect(base.resolve(moved).day == 2)
        let ashura = engine.addingDays(9, to: moved)
        #expect(engine.resolve(ashura).day == 10)
        #expect(ContentLibrary().events(on: engine.resolve(ashura)).contains { $0.id == "husayn-death" })
    }

    @Test(arguments: [-3, -1, 1, 3]) func allNeighboringMonthsRemainValid(offset: Int) throws {
        let base = try CalendarEngine(timeZone: zone)
        let month = HijriMonth(year: 1448, month: 1)
        let row = MonthCorrection(month: month, start: CivilDate(base.addingDays(offset, to: base.start(of: month)), in: zone), provenance: .manual, sourceID: nil)
        let engine = try CalendarEngine(timeZone: zone, manual: [row])
        for index in -12 ... 12 {
            let candidate = month.advanced(index)
            #expect((29 ... 30).contains(engine.days(in: candidate).count))
            #expect(engine.resolve(engine.start(of: candidate)).month == candidate)
            #expect(engine.resolve(engine.start(of: candidate)).day == 1)
        }
    }

    @Test func rejectConflictingAnchorsAndInvalidDates() throws {
        let base = try CalendarEngine(timeZone: zone), month = HijriMonth(year: 1448, month: 1)
        let first = MonthCorrection(month: month, start: CivilDate(base.start(of: month), in: zone), provenance: .manual, sourceID: nil)
        let second = MonthCorrection(month: month.advanced(1), start: CivilDate(base.addingDays(28, to: base.start(of: month)), in: zone), provenance: .manual, sourceID: nil)
        #expect(throws: CalendarError.self) { try CalendarEngine(timeZone: zone, manual: [first, second]) }
        #expect(CivilDate(year: 2026, month: 2, day: 30).date(in: zone) == nil)
    }

    @Test func futureAnchorConverges() throws {
        let base = try CalendarEngine(timeZone: zone), month = HijriMonth(year: 1448, month: 1)
        let rows = [month, month.advanced(4)].map { MonthCorrection(month: $0, start: CivilDate(base.addingDays(1, to: base.start(of: $0)), in: zone), provenance: .manual, sourceID: nil) }
        let engine = try CalendarEngine(timeZone: zone, manual: rows)
        #expect((0 ..< 5).allSatisfy { (29 ... 30).contains(engine.days(in: month.advanced($0)).count) })
        #expect(engine.resolve(engine.start(of: month.advanced(2))).provenance == .calculated)
    }
}

struct ContentTests {
    @Test(arguments: [("en_US", "Eid al-Fitr"), ("ar_SA", "عيد الفطر"),
                      ("fr_CA", "Aïd al-Fitr"), ("zh_Hans", "开斋节"), ("zh_Hant", "開齋節")])
    func eventTitlesUseSharedContent(identifier: String, expected: String) throws {
        let event = try #require(ContentLibrary().events.first { $0.id == "fitr" })
        #expect(event.title(locale: Locale(identifier: identifier)) == expected)
    }

    @Test(arguments: ["ar", "ar_SA", "ar-AE", "ar_EG"])
    func eventTitlesUseArabicAcrossRegions(identifier: String) {
        let event = IslamicEvent(id: "test", month: 1, day: 1, title: ["ar": "عنوان", "en": "Title"])
        #expect(event.title(locale: Locale(identifier: identifier)) == "عنوان")
    }

    @Test(arguments: ["fr_CA", "ar_SA", "zh_Hant", "ko_KR"])
    func missingEventTranslationFallsBackToEnglish(identifier: String) {
        let event = IslamicEvent(id: "test", month: 1, day: 1, title: ["en": "Title"])
        #expect(event.title(locale: Locale(identifier: identifier)) == "Title")
    }

    @Test func eventDatesSurviveCoding() throws {
        let original = IslamicEvent(id: "fitr", month: 10, day: 1, title: ["en": "Eid al-Fitr", "ar": "عيد الفطر"])
        let decoded = try JSONDecoder().decode(IslamicEvent.self, from: JSONEncoder().encode(original))
        #expect(decoded == original)
    }

    @Test func eventYearMetadataSurvivesCoding() throws {
        let original = IslamicEvent(id: "husayn-death", month: 1, day: 10, year: 61, title: ["en": "Martyrdom of Imam Husayn"])
        let decoded = try JSONDecoder().decode(IslamicEvent.self, from: JSONEncoder().encode(original))
        #expect(decoded == original)
        #expect(decoded.yearText(locale: Locale(identifier: "en")) == "61 AH")
        let beforeHijra = IslamicEvent(id: "prophet-birth", month: 3, day: 17, year: -53, title: ["en": "Birth of Prophet Muhammad"])
        #expect(beforeHijra.yearText(locale: Locale(identifier: "en")) == "-53 AH")
    }

    @Test func missingContentHasNoDailyVerse() throws {
        let emptyBundle = try #require(Bundle(identifier: "com.apple.Foundation"))
        #expect(try ContentLibrary(bundle: emptyBundle).verse(on: Date(), engine: CalendarEngine(timeZone: .gmt)) == nil)
    }

    @Test func bundledContentIsCompleteAndStable() throws {
        let library = ContentLibrary()
        #expect(library.verses.count == 360)
        #expect(library.events.count >= 30)
        for event in library.events {
            for language in ["en", "ar"] {
                let title = event.title(locale: Locale(identifier: language))
                #expect(title != event.id)
                #expect(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
            }
        }
        #expect(Set(library.events.map(\.id)).count == library.events.count)
        let zone = try #require(TimeZone(identifier: "Asia/Riyadh"))
        let day = try #require(CivilDate(year: 2026, month: 10, day: 17).date(in: zone))
        #expect(try library.verse(on: day, engine: CalendarEngine(timeZone: zone))?.id == library.verse(on: day.addingTimeInterval(300), engine: CalendarEngine(timeZone: zone))?.id)
        #expect(try library.verse(on: day, engine: CalendarEngine(timeZone: zone))?.id != library.verse(on: day.addingTimeInterval(86400), engine: CalendarEngine(timeZone: zone))?.id)
    }
}

struct PrayerTests {
    struct Fixture: Decodable {
        struct Params: Decodable { let latitude: Double; let longitude: Double; let timezone: String; let madhab: String }
        let params: Params
        let variance: Int?
        let times: [[String: String]]
    }

    @Test func matchesTehranReferenceFixture() throws {
        let name = "Tehran-Tehran"
        let url = try #require(Bundle(for: BundleMarker.self).url(forResource: name, withExtension: "json"))
        let fixture = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
        let location = SavedLocation(latitude: fixture.params.latitude, longitude: fixture.params.longitude, countryCode: "", timeZoneID: fixture.params.timezone)
        let method: PrayerMethod = .tehran
        let dateParser = DateFormatter(); dateParser.locale = Locale(identifier: "en_US_POSIX"); dateParser.timeZone = location.timeZone; dateParser.dateFormat = "yyyy-MM-dd"
        let timeParser = DateFormatter(); timeParser.locale = Locale(identifier: "en_US_POSIX"); timeParser.timeZone = location.timeZone; timeParser.dateFormat = "yyyy-MM-dd h:mm a"
        for row in fixture.times {
            let day = try #require(row["date"]), date = try #require(dateParser.date(from: day))
            let times = PrayerCalculator.times(on: date, location: location, method: method)
            #expect(times.count == 9)
            for prayer in times where prayer.name != .sunset && prayer.name != .midnight && prayer.name != .imsak {
                // The London fixture uses Hanafi Asr; this app always uses standard Asr.
                if prayer.name == .asr, fixture.params.madhab == "Hanafi" {
                    continue
                }
                let expectedText = try #require(row[prayer.name.rawValue])
                let expected = try #require(timeParser.date(from: day + " " + expectedText))
                #expect(abs(prayer.date.timeIntervalSince(expected)) <= Double(max(1, fixture.variance ?? 1) * 60))
            }
        }
    }

    @Test func highLatitudeFailureIsHonest() throws {
        let location = SavedLocation(latitude: 89, longitude: 0, countryCode: "", timeZoneID: "GMT")
        let date = try #require(CivilDate(year: 2026, month: 6, day: 21).date(in: .gmt))
        #expect(PrayerCalculator.times(on: date, location: location, method: .tehran).isEmpty)
    }

    @Test func schedulesFuturePrayersOnly() throws {
        let location = SavedLocation(latitude: 24.7, longitude: 46.7, countryCode: "SA", timeZoneID: "Asia/Riyadh")
        var preferences = Preferences(); preferences.enabledPrayers = [.fajr, .maghrib]
        let now = try #require(CivilDate(year: 2026, month: 10, day: 17).date(in: location.timeZone))
        let plan = NotificationPlan.make(now: now, preferences: preferences, location: location)
        #expect(!plan.isEmpty && plan.count <= 20)
        #expect(plan.allSatisfy { $0.date > now && preferences.enabledPrayers.contains($0.name) })
        #expect(Set(plan.map(\.id)).count == plan.count)
        preferences.enabledPrayers = []
        #expect(NotificationPlan.make(now: now, preferences: preferences, location: location).isEmpty)
    }
}

private final class BundleMarker: NSObject {}

struct FeedTests {
    @Test func sharedFixtureDecodes() throws {
        let url = try #require(Bundle(for: BundleMarker.self).url(forResource: "corrections-v1", withExtension: "json"))
        #expect(try CorrectionsFeed.decode(Data(contentsOf: url)).announcements.count == 1)
    }

    @Test func coverageAndSelectedSource() throws {
        let location = SavedLocation(latitude: 24, longitude: 46, countryCode: "SA", timeZoneID: "Asia/Riyadh")
        let polygon = Coverage(countries: [], polygons: [[.init(latitude: 20, longitude: 40), .init(latitude: 30, longitude: 40), .init(latitude: 30, longitude: 50), .init(latitude: 20, longitude: 50)]])
        #expect(polygon.contains(location))
        #expect(!Coverage(countries: ["IQ"], polygons: []).contains(location))
        let engine = try CalendarEngine(timeZone: location.timeZone), month = HijriMonth(year: 1448, month: 1)
        let row = Announcement(id: "example", revision: 1, method: .nakedEye, sourceID: CalendarSource.middleEast, coverage: polygon, month: month, start: CivilDate(engine.start(of: month), in: location.timeZone))
        let feed = try CorrectionsFeed.decode(JSONEncoder().encode(CorrectionsFeed(schemaVersion: 1, announcements: [row])))
        #expect(try feed.matching(location: location, sourceID: nil).isEmpty)
        #expect(try feed.matching(location: location, sourceID: "other").isEmpty)
        #expect(try feed.matching(location: location, sourceID: CalendarSource.middleEast).count == 1)
        #expect(throws: CalendarError.self) { try CorrectionsFeed.decode(JSONEncoder().encode(CorrectionsFeed(schemaVersion: 2, announcements: []))) }
        #expect(throws: CalendarError.self) { try CorrectionsFeed.decode(JSONEncoder().encode(CorrectionsFeed(schemaVersion: 1, announcements: [row, row]))) }
    }

    @Test func dateLinePolygon() {
        let coverage = Coverage(countries: [], polygons: [[.init(latitude: -10, longitude: 170), .init(latitude: 10, longitude: 170), .init(latitude: 10, longitude: -170), .init(latitude: -10, longitude: -170)]])
        #expect(coverage.contains(.init(latitude: 0, longitude: 179, countryCode: "", timeZoneID: "GMT")))
        #expect(!coverage.contains(.init(latitude: 0, longitude: 0, countryCode: "", timeZoneID: "GMT")))
    }
}

@MainActor struct PreferenceTests {
    @Test func persistsDeviceLocationAndAutomaticUpdates() throws {
        let suite = "Muntathir.Tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = AppModel(defaults: defaults, cloud: nil)
        #expect(model.automaticallyUpdateLocation)
        model.automaticallyUpdateLocation = false
        model.applyLive(.init(latitude: 25, longitude: 47, countryCode: "SA", timeZoneID: "Asia/Riyadh"))
        model.update { $0.prayerMethod = .ummAlQura; $0.hiddenPrayers = [.asr, .isha] }
        let restored = AppModel(defaults: defaults, cloud: nil)
        #expect(restored.location == model.location)
        #expect(restored.location != nil)
        #expect(!restored.automaticallyUpdateLocation)
        #expect(restored.preferences.prayerMethod == .ummAlQura)
        #expect(restored.preferences.enabledPrayers == [.fajr, .dhuhr, .maghrib])
        #expect(!restored.preferences.isVisible(.asr))
        #expect(!restored.preferences.isVisible(.isha))
        var fix = try #require(restored.location)
        fix.latitude += 1
        restored.applyLive(fix, automatic: true)
        #expect(restored.location != fix)
        restored.automaticallyUpdateLocation = true
        restored.applyLive(fix, automatic: true)
        #expect(restored.location == fix)
        fix.latitude += 0.01
        restored.applyLive(fix, automatic: true)
        #expect(restored.location != fix)
        fix.timeZoneID = "UTC"
        restored.applyLive(fix, automatic: true)
        #expect(restored.location == fix)
    }
}

struct PrayerBoundaryTests {
    @Test(arguments: [CivilDate(year: 2026, month: 1, day: 1), CivilDate(year: 2026, month: 6, day: 1)])
    func tehranMaghribIsAfterSunset(day: CivilDate) throws {
        let location = SavedLocation(latitude: 24.7, longitude: 46.7, countryCode: "SA", timeZoneID: "Asia/Riyadh")
        let date = try #require(day.date(in: location.timeZone))
        let shia = try #require(PrayerCalculator.times(on: date, location: location, method: .tehran).first { $0.name == .maghrib })
        let sunset = try #require(PrayerCalculator.times(on: date, location: location, method: .ummAlQura).first { $0.name == .maghrib })
        #expect(shia.date > sunset.date)
    }

    @Test func correctionsDoNotChangePrayerMath() throws {
        let location = SavedLocation(latitude: 24.7, longitude: 46.7, countryCode: "SA", timeZoneID: "Asia/Riyadh")
        let date = try #require(CivilDate(year: 2026, month: 3, day: 1).date(in: location.timeZone))
        let times = PrayerCalculator.times(on: date, location: location, method: .ummAlQura)
        let maghrib = try #require(times.first { $0.name == .maghrib })
        let isha = try #require(times.first { $0.name == .isha })
        #expect(isha.date.timeIntervalSince(maghrib.date) == 120 * 60)
    }
}

struct MeccaPrayerTests {
    @Test(arguments: [PrayerMethod.jafari, .tehran]) func todayInMeccaHasEveryPrayer(method: PrayerMethod) throws {
        let location = SavedLocation(latitude: 21.4225, longitude: 39.8262, countryCode: "SA", timeZoneID: "Asia/Riyadh")
        let date = try #require(CivilDate(year: 2026, month: 10, day: 17).date(in: location.timeZone))
        let prayers = PrayerCalculator.times(on: date, location: location, method: method)
        #expect(prayers.map(\.name) == PrayerName.allCases)
        let calendar = try CalendarEngine(timeZone: location.timeZone).gregorian
        let maghrib = try #require(prayers.first { $0.name == .maghrib })
        #expect(calendar.component(.hour, from: maghrib.date) == 18)
        #expect(calendar.component(.minute, from: maghrib.date) == (method == .jafari ? 9 : 11))
    }

    @Test func gpsWithoutPlaceNameStillCalculates() throws {
        let location = SavedLocation(latitude: 21.4225, longitude: 39.8262, countryCode: "", timeZoneID: "Asia/Riyadh")
        let date = try #require(CivilDate(year: 2026, month: 10, day: 17).date(in: location.timeZone))
        #expect(PrayerCalculator.times(on: date, location: location, method: .tehran).count == 9)
    }
}

struct PreferenceMigrationTests {
    @Test func oldSettingsDiscardNamedLocationAndKeepPrayerMethod() throws {
        let json = #"{"savedLocation":{"latitude":21.4225,"longitude":39.8262,"name":"Mecca","countryCode":"SA","timeZoneID":"Asia/Riyadh"},"prayerMethod":"tehran"}"#
        let preferences = try JSONDecoder().decode(Preferences.self, from: Data(json.utf8))
        #expect(preferences.prayerMethod == .tehran)
        let encoded = try JSONEncoder().encode(preferences)
        #expect(!String(decoding: encoded, as: UTF8.self).contains("savedLocation"))
        #expect(preferences.hiddenPrayers.isEmpty)
    }
}

@MainActor struct BackgroundRefreshTests {
    @Test func appLaunchRegistersRefreshHandler() {
        #expect(BackgroundRefresh.isRegistered)
        let identifiers = Bundle.main.object(forInfoDictionaryKey: "BGTaskSchedulerPermittedIdentifiers") as? [String]
        #expect(identifiers?.contains(BackgroundRefresh.identifier) == true)
    }
}

extension CalendarTests {
    @Test(arguments: [-2, -1, 0, 1, 2])
    func sourceRelativeOffsetsPreserveBoundaries(days: Int) throws {
        let month = HijriMonth(year: 1448, month: 1)
        let baseline = try CalendarEngine(timeZone: zone)
        let confirmation = MonthCorrection(month: month,
                                           start: CivilDate(baseline.addingDays(1, to: baseline.start(of: month)), in: zone),
                                           provenance: .confirmed, sourceID: CalendarSource.middleEast)
        let source = try CalendarEngine(timeZone: zone, confirmed: [confirmation])
        let offset = MonthOffset(month: month, days: days)
        let engine = try CalendarEngine(timeZone: zone, offsets: [offset], confirmed: [confirmation])
        #expect(engine.start(of: month) == source.addingDays(-days, to: source.start(of: month)))
        #expect(engine.resolve(engine.start(of: month)).day == 1)
        #expect(engine.resolve(engine.start(of: month)).provenance == (days == 0 ? .confirmed : .manual))
        for index in -12 ... 12 {
            let candidate = month.advanced(index)
            #expect((29 ... 30).contains(engine.days(in: candidate).count))
            #expect(engine.resolve(engine.start(of: candidate)).month == candidate)
        }
        let manual = engine.corrections.values.filter { $0.provenance == .manual }
        let widget = WidgetCalendarSettings(timeZoneID: zone.identifier, manual: manual, confirmed: [confirmation])
        let watch = WatchSettings(prayers: .init(location: nil, method: .jafari, hiddenPrayers: []), calendar: widget)
        #expect(widget.engine.start(of: month) == engine.start(of: month))
        #expect(try WatchSettings.decode(watch.encoded()).calendar.engine.start(of: month) == engine.start(of: month))
    }

    @MainActor @Test func monthOffsetPersistenceMigrationAndConflictRejection() throws {
        let suite = "CalendarOffset.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(Data(#"{"prayerMethod":"tehran","showFeelsLikeTemperature":true,"selectedSourceID":"legacy","overrides":[{"month":{"year":1448,"month":1},"start":{"year":2026,"month":6,"day":16},"provenance":"manual"}]}"#.utf8), forKey: "preferences.v1")
        let model = AppModel(defaults: defaults, cloud: nil)
        #expect(model.preferences.monthOffsets.isEmpty)
        #expect(model.preferences.tabShortcuts == [.calendar])
        #expect(model.preferences.prayerMethod == .tehran)
        #expect(model.preferences.showFeelsLikeTemperature)
        let month = HijriMonth(year: 1448, month: 12)
        try model.correct(month: month, offset: -2)
        let saved = model.preferences
        #expect(throws: CalendarError.self) { try model.correct(month: month.advanced(1), offset: 2) }
        #expect(model.preferences == saved)
        #expect(throws: CalendarError.self) { try model.correct(month: month, offset: 3) }
        let restored = AppModel(defaults: defaults, cloud: nil)
        #expect(restored.preferences.monthOffsets == saved.monthOffsets)
        try restored.correct(month: month, offset: 0)
        #expect(restored.preferences.monthOffsets.isEmpty)
        #expect(restored.engine.start(of: month) == restored.engine.baselineStart(month))
        #expect(try String(decoding: JSONEncoder().encode(restored.preferences), as: UTF8.self).contains("overrides") == false)
    }

    @Test func governmentSourceIsSaudiOnly() {
        #expect(CalendarSource.countries == ["SA"])
        #expect(CalendarSource.method(for: "government-SA") == .government)
        for country in ["KW", "BH", "OM", "AE", "QA"] {
            #expect(CalendarSource.sightingMethod(for: "government-" + country) == nil)
        }
    }

    @Test func productionAnnouncementsResolveConfirmedMonths() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("web/public/calendar/corrections-v1.json"))
        let feed = try CorrectionsFeed.decode(data)
        let location = SavedLocation(latitude: 21.4, longitude: 39.8, countryCode: "SA", timeZoneID: "Asia/Riyadh")
        let octoberStart = CivilDate(year: 2026, month: 10, day: 13)
        let novemberStart = CivilDate(year: 2026, month: 11, day: 12)
        for (source, starts) in [
            (CalendarSource.middleEast, [octoberStart, novemberStart]),
            ("government-SA", [octoberStart]),
        ] {
            let rows = try feed.matching(location: location, sourceID: source)
            #expect(rows.count == starts.count)
            let engine = try CalendarEngine(timeZone: zone, confirmed: rows.map(\.correction))
            for (offset, start) in starts.enumerated() {
                let month = HijriMonth(year: 1448, month: 5 + offset)
                #expect(CivilDate(engine.start(of: month), in: zone) == start)
                #expect(try engine.resolve(#require(start.date(in: zone))).provenance == .confirmed)
            }
        }
    }

    @Test func knownSourcesApplyWorldwideAndRequireMatchingMethod() throws {
        let location = SavedLocation(latitude: 51.5, longitude: -0.1, countryCode: "GB", timeZoneID: "Europe/London")
        let coverage = Coverage(countries: ["SA"], polygons: [])
        let month = HijriMonth(year: 1448, month: 1)
        let base = try CalendarEngine(timeZone: location.timeZone)
        for source in [CalendarSource.middleEast] + CalendarSource.countries.map({ "government-" + $0 }) {
            let method = try #require(CalendarSource.sightingMethod(for: source))
            let row = Announcement(id: source, revision: 1, method: method, sourceID: source, coverage: coverage,
                                   month: month, start: CivilDate(base.start(of: month), in: location.timeZone))
            let wrong = Announcement(id: source + "-wrong", revision: 1, method: .aidedSight, sourceID: source,
                                     coverage: coverage, month: month, start: row.start)
            let feed = CorrectionsFeed(schemaVersion: 1, announcements: [row, wrong])
            #expect(try feed.matching(location: location, sourceID: source) == [row])
            #expect(try feed.matching(location: location, sourceID: nil).isEmpty)
            #expect(try feed.matching(location: location, sourceID: "unknown").isEmpty)
        }
    }
}

extension CalendarTests {
    @Test(arguments: ["en", "ar", "fr", "de", "id", "it", "ja", "ms", "fa", "ru", "es", "tr", "ur", "zh-Hans", "zh-Hant"])
    func supportedLanguagesAreBundled(language: String) throws {
        let app = Bundle.main
        let relativeBundles = ["", "PlugIns/MuntathirWidgets.appex", "Watch/MuntathirWatch.app",
                               "Watch/MuntathirWatch.app/PlugIns/MuntathirWatchWidgets.appex"]
        for path in relativeBundles {
            let url = app.bundleURL.appendingPathComponent(path)
            let bundle = try #require(Bundle(url: url))
            #expect(bundle.localizations.contains(language))
            let translation = try #require(bundle.url(forResource: "Localizable", withExtension: "strings", subdirectory: nil, localization: language))
            let contents = try Data(contentsOf: translation)
            let strings = try #require(try PropertyListSerialization.propertyList(from: contents, format: nil) as? [String: String])
            // English is the source language, so its table only holds values that differ from their keys.
            guard language != "en" else { continue }
            #expect(strings["Calendar"]?.isEmpty == false)
            #expect(strings["System calendar"]?.isEmpty == false)
            #expect(strings["Day adjustment"]?.isEmpty == false)
            #expect(strings["System calendar"] != "System calendar")
        }
    }
}

extension CalendarTests {
    @MainActor @Test func futureCalendarDatesRequireMatchingConfirmation() throws {
        for zoneID in ["Asia/Riyadh", "America/New_York"] {
            let zone = try #require(TimeZone(identifier: zoneID))
            let base = try CalendarEngine(timeZone: zone)
            let month = HijriMonth(year: 1449, month: 1)
            let now = base.addingDays(-2, to: base.start(of: month))
            let confirmation = MonthCorrection(month: month, start: CivilDate(base.start(of: month), in: zone), provenance: .confirmed, sourceID: "example")
            #expect(CalendarScreen.isExpected(month, now: now, engine: base, confirmations: []))
            let confirmed = try CalendarEngine(timeZone: zone, confirmed: [confirmation])
            #expect(CalendarScreen.isExpected(month, now: now, engine: confirmed, confirmations: [confirmation]) == false)
            let manual = try CalendarEngine(timeZone: zone, offsets: [.init(month: month, days: 1)], confirmed: [confirmation])
            #expect(CalendarScreen.isExpected(month, now: now, engine: manual, confirmations: [confirmation]))
            #expect(CalendarScreen.isExpected(month, now: now, engine: manual, confirmations: []))
            #expect(CalendarScreen.isExpected(month, now: manual.start(of: month), engine: manual, confirmations: []) == false)
            #expect(CalendarScreen.isExpected(month.advanced(-1), now: now, engine: base, confirmations: []) == false)
        }
    }

    @MainActor @Test func calendarInitialPositionStaysInsideSelectedYear() {
        let month = HijriMonth(year: 1448, month: 12)
        let next = ResolvedDay(month: month, day: 18, provenance: .calculated, sourceID: nil)
        let nextYear = ResolvedDay(month: month.advanced(1), day: 2, provenance: .calculated, sourceID: nil)
        #expect(CalendarScreen.initialTarget(year: 1448, currentMonth: month, nextDay: next) == "calendar-events-1448-12-18")
        #expect(CalendarScreen.initialTarget(year: 1448, currentMonth: month, nextDay: nextYear) == "calendar-month-1448-12")
        #expect(CalendarScreen.initialTarget(year: 1448, currentMonth: month, nextDay: nil) == "calendar-month-1448-12")
        #expect(CalendarScreen.initialTarget(year: 1447, currentMonth: month, nextDay: next) == "calendar-month-1447-1")
    }

    @MainActor @Test func calendarJumpUsesNextEventOrMonthHeading() throws {
        let engine = try CalendarEngine(timeZone: zone)
        let month = HijriMonth(year: 1448, month: 9)
        let day = ResolvedDay(month: month, day: 2, provenance: .calculated, sourceID: nil)
        #expect(CalendarScreen.jumpTarget(day, eventDays: [1, 10, 5], engine: engine) == "calendar-events-1448-9-5")
        #expect(CalendarScreen.jumpTarget(day, eventDays: [1, 2, 5], engine: engine) == "calendar-events-1448-9-2")
        #expect(CalendarScreen.jumpTarget(day, eventDays: [1, 31], engine: engine) == "calendar-month-1448-9")
        #expect(CalendarScreen.jumpTarget(day, eventDays: [], engine: engine) == "calendar-month-1448-9")
        #expect(CalendarScreen.dayID(month, 1) != CalendarScreen.dayID(month.advanced(1), 1))
    }
}
