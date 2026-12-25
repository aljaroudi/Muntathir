import CoreGraphics
import Foundation

struct PrayerYear: Sendable {
    struct Key: Hashable {
        let location: SavedLocation
        let method: PrayerMethod
        let corrections: [HijriMonth: MonthCorrection]
        let hijri: Bool
        let year: Int

        init(location: SavedLocation, method: PrayerMethod, engine: CalendarEngine, date: Date, hijri: Bool) {
            self.location = location
            self.method = method
            corrections = engine.corrections
            self.hijri = hijri
            year = hijri ? engine.resolve(date).month.year : engine.gregorian.component(.year, from: date)
        }
    }

    struct Point: Sendable {
        let day: Int
        let hour: Double
        var plotHeight: Double { 24 - hour }
        let segment: Int
        let series: String
        var outlineSeries: String { "outline-" + series }
    }

    let key: Key
    let dates: [Date]
    let times: [[PrayerName: Date]]
    let curves: [PrayerName: [Point]]
    let months: [Int]
    let sky: CGImage?

    @concurrent static func load(_ key: Key, engine: CalendarEngine) async throws -> Self {
        let calendar = engine.gregorian
        let boundaries = (0 ... 12).map { index in
            if key.hijri {
                return engine.start(of: HijriMonth(year: key.year, month: 1).advanced(index))
            }
            return calendar.date(from: DateComponents(year: key.year, month: index + 1, day: 1))!
        }
        let months = boundaries.map { engine.distance(boundaries[0], $0) }
        let count = months[12]
        var dates = [Date]()
        var times = [[PrayerName: Date]]()
        var curves = [PrayerName: [Point]]()
        let height = 144
        var pixels = [UInt8](repeating: 0, count: count * height * 3)
        for day in 0 ..< count {
            try Task.checkCancellation()
            let date = calendar.startOfDay(for: engine.addingDays(day, to: boundaries[0]))
            dates.append(date)
            var values = [PrayerName: Date]()
            for moment in PrayerCalculator.times(on: date, location: key.location, method: key.method) where moment.name.isRequired {
                values[moment.name] = moment.date
                let clock = calendar.dateComponents([.hour, .minute, .second], from: moment.date)
                let hour = Double(clock.hour!) + Double(clock.minute!) / 60 + Double(clock.second!) / 3600
                let last = curves[moment.name]?.last
                var segment = last?.segment ?? 0
                if let last, last.day != day - 1 || abs(last.hour - hour) > 12 { segment += 1 }
                curves[moment.name, default: []].append(Point(day: day, hour: hour, segment: segment, series: "\(moment.name.rawValue)-\(segment)"))
            }
            times.append(values)

            // Sample wall-clock rows, including on 23- and 25-hour days.
            let offset = engine.timeZone.secondsFromGMT(for: date)
            for row in 0 ..< height {
                let instant = date.addingTimeInterval(Double(row * 600 + 300))
                let shift = offset - engine.timeZone.secondsFromGMT(for: instant)
                guard let sun = SolarPosition.calculate(at: instant.addingTimeInterval(Double(shift)),
                                                        latitude: key.location.latitude, longitude: key.location.longitude) else { continue }
                let color = skyColor(sun)
                let i = (row * count + day) * 3
                pixels[i] = UInt8(color.x)
                pixels[i + 1] = UInt8(color.y)
                pixels[i + 2] = UInt8(color.z)
            }
        }
        let sky = CGDataProvider(data: Data(pixels) as CFData).flatMap {
            CGImage(width: count, height: height, bitsPerComponent: 8, bitsPerPixel: 24, bytesPerRow: count * 3,
                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: [], provider: $0, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        }
        return Self(key: key, dates: dates, times: times, curves: curves, months: months, sky: sky)
    }

    private static func skyColor(_ sun: SolarPosition) -> SIMD3<Double> {
        let night = SIMD3<Double>(11, 18, 43)
        let twilight = SIMD3<Double>(82, 78, 146)
        let horizon = sun.isRising ? SIMD3<Double>(238, 142, 135) : SIMD3<Double>(249, 132, 74)
        let blue = SIMD3<Double>(91, 164, 212)
        let noon = SIMD3<Double>(30, 93, 168)
        let e = sun.elevation
        switch e {
        case ..<(-18): return night
        case ..<(-6): return night + (twilight - night) * ((e + 18) / 12)
        case ..<0: return twilight + (horizon - twilight) * ((e + 6) / 6)
        case ..<10: return horizon + (blue - horizon) * (e / 10)
        default: return blue + (noon - blue) * min(1, (e - 10) / 40)
        }
    }
}
