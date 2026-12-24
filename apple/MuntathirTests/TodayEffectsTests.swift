import Foundation
@testable import Muntathir
import Testing
import WeatherKit

struct TodayEffectsTests {
    @Test func observances() {
        for month in 1 ... 12 {
            for day in 1 ... 30 {
                let theme = MourningTheme.resolve(month: month, day: day)
                #expect((theme.grayscale == 1) == (month == 1 && day <= 13))
                #expect((theme == .ashura) == (month == 1 && day == 10))
                #expect((theme == .imamAli) == (month == 9 && (19 ... 21).contains(day)))
            }
        }
    }

    @Test func rainfall() throws {
        let now = Date.now
        func reading(_ condition: WeatherCondition, _ rate: Double? = nil) -> WeatherReading {
            WeatherReading(temperature: .init(value: 20, unit: .celsius), apparentTemperature: .init(value: 20, unit: .celsius),
                           condition: condition.description, weatherCondition: condition, date: now, attribution: nil,
                           precipitationMillimetersPerHour: rate)
        }
        let drizzle = reading(.drizzle, 0.2)
        let rain = reading(.rain, 4)
        #expect(drizzle.rainStrength(at: now) > 0)
        #expect(drizzle.rainStrength(at: now) < rain.rainStrength(at: now))
        #expect(rain.rainStrength(at: now) < reading(.thunderstorms, 15).rainStrength(at: now))
        #expect(reading(.heavyRain, 100).rainStrength(at: now) == 1)
        #expect(reading(.rain, 0).rainStrength(at: now) == 0)
        #expect(reading(.snow, 10).rainStrength(at: now) == 0)
        #expect(reading(.clear, 10).rainStrength(at: now) == 0)
        #expect(rain.rainStrength(at: rain.expiresAt) == 0)
        let legacy = try JSONDecoder().decode(WeatherReading.self, from: JSONEncoder().encode(reading(.rain)))
        #expect(legacy.rainStrength(at: now) > 0)
    }
}
