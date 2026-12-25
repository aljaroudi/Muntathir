import Foundation
precondition(abs(qibla(latitude: 40.7128, longitude: -74.0059)! - 58.48) < 0.01)
precondition(headingError(bearing: 1, heading: 359) == 2)
precondition(baselineMonth(epochDay: -14137) == 16199)
precondition(baselineStart(monthIndex: 16199) == -14137)
precondition(verseIndex(month: 12, day: 30) == 359)
precondition(readingMinutes(words: 201) == 2)

let rows = try String(contentsOfFile: "../../telegram/test/prayer-vectors.csv", encoding: .utf8)
let calendar = Calendar(identifier: .gregorian)
for row in rows.split(separator: "\n") {
    let parts = row.split(separator: ",", omittingEmptySubsequences: false)
    let date = parts[4].split(separator: "-").map { Int($0)! }
    let instant = calendar.date(from: DateComponents(timeZone: .gmt, year: date[0], month: date[1], day: date[2]))!
    let method = parts[3].prefix(1).lowercased() + parts[3].dropFirst()
    let times = prayerTimes(day: Int32(instant.timeIntervalSince1970 / 86400), latitude: Double(parts[1])!,
                            longitude: Double(parts[2])!, method: method, imsakMinutes: 10)
    precondition(times == parts[5].split(separator: " ").map { Double($0)! }, String(row))
}
