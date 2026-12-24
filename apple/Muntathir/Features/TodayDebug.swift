#if DEBUG
    import SwiftUI

    /// Session-only overrides for Today. The system clock and stored weather stay live.
    struct TodayDebug {
        struct Clock {
            let date: Date
            let started: Date
            let speed: Double

            func value(at now: Date) -> Date {
                date.addingTimeInterval(now.timeIntervalSince(started) * speed)
            }
        }

        var clock: Clock?
        var rain: Double?
        var active: Bool { clock != nil || rain != nil }

        private let mecca = SavedLocation(latitude: 21.4225, longitude: 39.8262, countryCode: "SA", timeZoneID: "Asia/Riyadh")

        func skyLocation(_ location: SavedLocation?) -> SavedLocation? {
            location ?? (active ? mecca : nil)
        }

        mutating func setSpeed(_ speed: Double, now: Date = .now) {
            clock = Clock(date: clock?.value(at: now) ?? now, started: now, speed: speed)
        }

        mutating func jump(month: Int, day: Int, engine: CalendarEngine, prayers: WidgetPrayerSettings, now: Date = .now) {
            let year = engine.resolve(now).month.year
            let start = engine.start(of: HijriMonth(year: year, month: month))
            let date = engine.addingDays(day - 1, to: start)
            var target = engine.gregorian.date(bySettingHour: 12, minute: 0, second: 0, of: date) ?? date
            if month == 9 {
                // Pick a pre-dawn hour when the real moon is above the horizon.
                target = (0 ... 6).map { date.addingTimeInterval(Double($0) * 3600) }.max { a, b in
                    elevation(a, prayers.location) < elevation(b, prayers.location)
                } ?? date
            } else if day == 9 {
                let boundary = prayers.sunset(on: date) ?? engine.addingDays(1, to: date)
                target = boundary.addingTimeInterval(-300)
            }
            clock = Clock(date: target, started: now, speed: 0)
        }

        private func elevation(_ date: Date, _ location: SavedLocation?) -> Double {
            let place = location ?? mecca
            return MoonPosition.calculate(at: date, latitude: place.latitude, longitude: place.longitude)?.elevation ?? -90
        }
    }

    struct TodayDebugMenu: View {
        @Binding var preview: TodayDebug
        let engine: CalendarEngine
        let prayers: WidgetPrayerSettings

        var body: some View {
            Menu {
                Section("Jump to date") {
                    Button("Ordinary day") { jump(2, 5) }
                    Button("Muharram 5") { jump(1, 5) }
                    Button("5 min before Ashura") { jump(1, 9) }
                    Button("Ashura") { jump(1, 10) }
                    Button("Ramadan 20 · Moon") { jump(9, 20) }
                }
                Menu("Sky clock") {
                    ForEach([0, 1, 60, 600, 3600], id: \.self) { speed in
                        Button {
                            preview.setSpeed(Double(speed))
                        } label: {
                            let label = speed == 0 ? "Pause" : "\(speed)×"
                            if preview.clock?.speed == Double(speed) {
                                Label(label, systemImage: "checkmark")
                            } else {
                                Text(verbatim: label)
                            }
                        }
                    }
                }
                Picker("Sky rain", selection: $preview.rain) {
                    Text("WeatherKit").tag(Double?.none)
                    Text("Dry").tag(0.0 as Double?)
                    Text("Drizzle").tag(0.12 as Double?)
                    Text("Rain").tag(0.45 as Double?)
                    Text("Heavy rain").tag(1.0 as Double?)
                }
                .pickerStyle(.menu)
                Button("Reset to live") { preview = TodayDebug() }
                    .disabled(!preview.active)
            } label: {
                Image(systemName: preview.active ? "flask.fill" : "flask")
                    .accessibilityLabel("Preview sky")
            }
            .accessibilityIdentifier("today-debug")
        }

        private func jump(_ month: Int, _ day: Int) {
            preview.jump(month: month, day: day, engine: engine, prayers: prayers)
        }
    }
#endif
