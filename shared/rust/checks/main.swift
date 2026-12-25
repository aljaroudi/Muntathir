import Foundation
precondition(abs(qibla(latitude: 40.7128, longitude: -74.0059)! - 58.48) < 0.01)
precondition(headingError(bearing: 1, heading: 359) == 2)
precondition(baselineMonth(epochDay: -14137) == 16199)
precondition(baselineStart(monthIndex: 16199) == -14137)

let rows = try String(contentsOfFile: "../../telegram/test/prayer-vectors.csv", encoding: .utf8)
let formatter = Date.ISO8601FormatStyle().year().month().day()
for row in rows.split(separator: "\n") {
    let parts = row.split(separator: ",", omittingEmptySubsequences: false)
    let date = try formatter.parse(String(parts[4]))
    let method = PrayerMethod(rawValue: parts[3].prefix(1).lowercased() + parts[3].dropFirst())!
    let location = SavedLocation(latitude: Double(parts[1])!, longitude: Double(parts[2])!, countryCode: "", timeZoneID: "UTC")
    let times = PrayerCalculator.times(on: date, location: location, method: method).map(\.date.timeIntervalSince1970)
    precondition(times == parts[5].split(separator: " ").map { Double($0)! }, String(row))
}
