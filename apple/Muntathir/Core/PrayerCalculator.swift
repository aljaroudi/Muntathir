import Foundation

struct SavedLocation: Codable, Hashable, Sendable {
    var latitude: Double
    var longitude: Double
    var countryCode: String
    var timeZoneID: String
    var timeZone: TimeZone {
        TimeZone(identifier: timeZoneID) ?? .gmt
    }

    var hasValidCoordinates: Bool {
        latitude.isFinite && longitude.isFinite && (-90 ... 90).contains(latitude) && (-180 ... 180).contains(longitude)
    }

    var isValid: Bool {
        hasValidCoordinates && TimeZone(identifier: timeZoneID) != nil
    }
}

enum PrayerMethod: String, Codable, CaseIterable, Identifiable, Sendable {
    case jafari, tehran, ummAlQura
    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .jafari: String(localized: "Jafari, Qum")
        case .tehran: String(localized: "Jafari, Tehran")
        case .ummAlQura: String(localized: "Umm al-Qura")
        }
    }
}

enum PrayerName: String, Codable, CaseIterable, Identifiable, Sendable {
    case imsak, fajr, sunrise, dhuhr, asr, sunset, maghrib, isha, midnight
    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .imsak: String(localized: "Imsak")
        case .fajr: String(localized: "Fajr")
        case .sunrise: String(localized: "Sunrise")
        case .dhuhr: String(localized: "Dhuhr")
        case .asr: String(localized: "Asr")
        case .midnight: String(localized: "Midnight")
        case .sunset: String(localized: "Sunset")
        case .maghrib: String(localized: "Maghrib")
        case .isha: String(localized: "Isha")
        }
    }

    var symbol: String {
        switch self {
        case .imsak: "moonset"
        case .fajr: "sun.horizon"
        case .sunrise: "sunrise"
        case .dhuhr: "sun.max"
        case .asr: "sun.haze"
        case .sunset: "sunset"
        case .maghrib: "moon.haze"
        case .isha: "moon.stars"
        case .midnight: "moon.zzz"
        }
    }

    var isRequired: Bool {
        [.fajr, .dhuhr, .maghrib].contains(self)
    }

    var isPrayer: Bool {
        [.fajr, .dhuhr, .asr, .maghrib, .isha].contains(self)
    }

    func isVisible(hidden: Set<Self>) -> Bool {
        isRequired || !hidden.contains(self)
    }

    static var optionalTimes: [Self] {
        allCases.filter { !$0.isRequired }
    }

    static var notifiable: [Self] {
        allCases.filter(\.isPrayer)
    }
}

struct PrayerMoment: Identifiable, Sendable {
    let name: PrayerName
    let date: Date
    var id: String {
        name.rawValue
    }
}

enum PrayerCalculator {
    static func times(on date: Date, location: SavedLocation, method: PrayerMethod, imsakMinutes: Int = 10) -> [PrayerMoment] {
        // Display metadata must not suppress astronomical calculations for a valid coordinate.
        guard location.hasValidCoordinates else { return [] }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = location.timeZone
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        calendar.timeZone = .gmt
        guard let civil = calendar.date(from: components) else { return [] }
        let times = prayerTimes(day: Int32(civil.timeIntervalSince1970 / 86400), latitude: location.latitude, longitude: location.longitude, method: method.rawValue, imsakMinutes: Int32(clamping: imsakMinutes))
        return zip(PrayerName.allCases, times).map { PrayerMoment(name: $0, date: Date(timeIntervalSince1970: $1)) }
    }

    static func qibla(_ location: SavedLocation) -> Double {
        coreBearing(location.latitude, location.longitude) ?? .nan
    }
}

private func coreBearing(_ latitude: Double, _ longitude: Double) -> Double? {
    qibla(latitude: latitude, longitude: longitude)
}
