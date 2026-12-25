import CoreGraphics
import Foundation
@testable import Muntathir
import Testing

struct PrayerYearTests {
    let location = SavedLocation(latitude: 40.71, longitude: -74, countryCode: "US", timeZoneID: "America/New_York")

    @Test func leapYearAndLocalClock() async throws {
        let engine = try CalendarEngine(timeZone: location.timeZone)
        let date = try #require(CivilDate(year: 2024, month: 2, day: 29).date(in: location.timeZone))
        let key = PrayerYear.Key(location: location, method: .jafari, engine: engine, date: date, hijri: false)
        let year = try await PrayerYear.load(key, engine: engine)
        #expect(year.dates.count == 366)
        #expect(year.sky?.width == 366)
        #expect(year.dates[59] == date)
        #expect(year.months[2] == 60)
        for index in [0, 59, 68, 69, 307, 308, 365] {
            let day = year.dates[index]
            #expect(engine.distance(year.dates[0], day) == index)
            let expected = PrayerCalculator.times(on: day, location: location, method: .jafari).filter(\.name.isRequired)
            #expect(year.times[index].count == 3)
            for prayer in expected {
                #expect(year.times[index][prayer.name] == prayer.date)
                let point = try #require(year.curves[prayer.name]?.first { $0.day == index })
                #expect(Int(point.hour) == engine.gregorian.component(.hour, from: prayer.date))
            }
        }
    }

    @Test func correctedMuharram() async throws {
        let month = HijriMonth(year: 1448, month: 1)
        let engine = try CalendarEngine(timeZone: location.timeZone, offsets: [.init(month: month, days: 1)])
        let start = engine.start(of: month)
        #expect(start != engine.baselineStart(month))
        let key = PrayerYear.Key(location: location, method: .tehran, engine: engine, date: start, hijri: true)
        let year = try await PrayerYear.load(key, engine: engine)
        #expect(year.dates.first == start)
        #expect(year.dates.last == engine.addingDays(-1, to: engine.start(of: month.advanced(12))))
        #expect(year.months.count == 13)
    }
}
