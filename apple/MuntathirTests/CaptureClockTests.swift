import Foundation
@testable import Muntathir
import Testing

#if DEBUG
    struct CaptureClockTests {
        @Test func previewClockPreservesTimeAcrossSpeedChanges() throws {
            let start = Date(timeIntervalSince1970: 1_770_000_000)
            let location = SavedLocation(latitude: 21.4225, longitude: 39.8262, countryCode: "SA", timeZoneID: "Asia/Riyadh")
            let engine = try CalendarEngine(timeZone: location.timeZone)
            let prayers = WidgetPrayerSettings(location: location, method: .jafari, hiddenPrayers: [])
            var preview = TodayDebug()
            #expect(!preview.active)
            preview.jump(month: 1, day: 9, engine: engine, prayers: prayers, now: start)
            let date = try #require(preview.clock?.date)
            #expect(ContentLibrary.verseDay(on: date, engine: engine, prayerSettings: prayers).day == 9)
            preview.setSpeed(60, now: start)
            let fiveSeconds = start.addingTimeInterval(5)
            let boundary = try #require(preview.clock?.value(at: fiveSeconds))
            #expect(boundary == prayers.sunset(on: date))
            #expect(ContentLibrary.verseDay(on: boundary, engine: engine, prayerSettings: prayers).day == 10)
            preview.setSpeed(0, now: fiveSeconds)
            #expect(preview.clock?.value(at: start.addingTimeInterval(20)) == boundary)
            preview.jump(month: 9, day: 20, engine: engine, prayers: prayers, now: start)
            let moonDate = try #require(preview.clock?.date)
            #expect(engine.resolve(moonDate).day == 20)
            #expect(MoonPosition.calculate(at: moonDate, latitude: location.latitude, longitude: location.longitude)?.visibleProgress != nil)
        }

        @Test func previewWithoutLocationUsesSampleSkyAndMidnightBoundary() throws {
            let engine = try CalendarEngine(timeZone: #require(TimeZone(identifier: "Asia/Riyadh")))
            let prayers = WidgetPrayerSettings(location: nil, method: .jafari, hiddenPrayers: [])
            var preview = TodayDebug()
            #expect(preview.skyLocation(nil) == nil)
            preview.jump(month: 1, day: 9, engine: engine, prayers: prayers)
            let date = try #require(preview.clock?.date)
            #expect(preview.skyLocation(nil)?.timeZoneID == "Asia/Riyadh")
            #expect(engine.resolve(date).day == 9)
            #expect(engine.resolve(date.addingTimeInterval(300)).day == 10)
        }

        @Test func requiresExplicitTestMode() {
            #expect(CaptureClock(arguments: ["--sky-date", "2026-10-21T03:19:00Z"]) == nil)
            #expect(CaptureClock(arguments: ["--ui-testing", "--sky-date"]) == nil)
            #expect(CaptureClock(arguments: ["--ui-testing", "--sky-date", "invalid"]) == nil)
        }

        @Test func clampsAndInterpolates() throws {
            let clock = try #require(CaptureClock(arguments: ["--ui-testing", "--sky-date", "2026-10-21T03:19:00Z",
                                                              "--sky-end", "2026-10-21T14:52:00Z", "--sky-duration", "20",
                                                              "--sky-begins-at", "1000"]))
            #expect(clock.date(at: Date(timeIntervalSince1970: 999)) == clock.start)
            #expect(clock.date(at: Date(timeIntervalSince1970: 1010)) == clock.start.addingTimeInterval(clock.end.timeIntervalSince(clock.start) / 2))
            #expect(clock.date(at: Date(timeIntervalSince1970: 1021)) == clock.end)
            #expect(clock.isAnimated)
        }

        @Test func fixedDateAndInvalidDurationStaySafe() throws {
            let clock = try #require(CaptureClock(arguments: ["--ui-testing", "--sky-date", "2026-10-21T03:19:00Z",
                                                              "--sky-duration", "nan"]))
            #expect(clock.isAnimated == false)
            #expect(clock.duration == 20)
            #expect(clock.date(at: .distantFuture) == clock.start)
        }
    }
#endif
