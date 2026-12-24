import Foundation

struct CivilDate: Codable, Hashable, Comparable, Sendable {
    let year: Int
    let month: Int
    let day: Int
    static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    init(year: Int, month: Int, day: Int) {
        self.year = year; self.month = month; self.day = day
    }

    init(_ date: Date, in zone: TimeZone) {
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = zone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        year = parts.year!; month = parts.month!; day = parts.day!
    }

    func date(in zone: TimeZone) -> Date? {
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = zone
        return date(using: calendar)
    }

    /// The start of this day in `calendar`, a Gregorian calendar in the time zone the date belongs to.
    func date(using calendar: Calendar) -> Date? {
        guard let date = calendar.date(from: DateComponents(year: year, month: month, day: day)) else { return nil }
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return parts.year == year && parts.month == month && parts.day == day ? date : nil
    }
}

struct HijriMonth: Codable, Hashable, Comparable, Sendable {
    let year: Int
    let month: Int

    static func names(locale: Locale) -> [String] {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = Calendar(identifier: .islamicUmmAlQura)
        return formatter.monthSymbols
    }

    var index: Int {
        year * 12 + month - 1
    }

    var isValid: Bool {
        (1350 ... 1500).contains(year) && (1 ... 12).contains(month)
    }

    func advanced(_ count: Int) -> Self {
        let value = index + count
        return Self(year: value / 12, month: value % 12 + 1)
    }

    static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.index < rhs.index
    }
}

enum DateProvenance: String, Codable, Sendable { case calculated, confirmed, manual }
struct MonthCorrection: Codable, Hashable, Sendable {
    let month: HijriMonth
    let start: CivilDate
    let provenance: DateProvenance
    let sourceID: String?
}

struct MonthOffset: Codable, Equatable, Sendable {
    let month: HijriMonth
    let days: Int
}

struct ResolvedDay: Sendable {
    let month: HijriMonth
    let day: Int
    let provenance: DateProvenance
    let sourceID: String?
}

enum CalendarError: Error, LocalizedError {
    case invalidDate, conflictingMonths
    var errorDescription: String? {
        switch self {
        case .invalidDate: String(localized: "Invalid calendar date.")
        case .conflictingMonths: String(localized: "Month starts must preserve 29 or 30 day months.")
        }
    }
}

struct CalendarEngine: Sendable {
    let timeZone: TimeZone
    private(set) var corrections: [HijriMonth: MonthCorrection] = [:]
    /// Both calendars are made once: creating one, above all the ICU-backed Umm al-Qura calendar, costs far
    /// more than using it, and resolving a year of dates uses them thousands of times.
    let gregorian: Calendar
    let baseline: Calendar

    init(timeZone: TimeZone, manual: [MonthCorrection] = [], confirmed: [MonthCorrection] = []) throws {
        self.timeZone = timeZone
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = timeZone
        self.gregorian = gregorian
        var baseline = Calendar(identifier: .islamicUmmAlQura)
        baseline.timeZone = timeZone
        self.baseline = baseline
        for rows in [confirmed, manual] {
            var seen = Set<HijriMonth>()
            for row in rows {
                guard row.month.isValid, row.start.date(using: gregorian) != nil,
                      row.provenance != .calculated, seen.insert(row.month).inserted else { throw CalendarError.invalidDate }
                corrections[row.month] = row
            }
        }
        let anchors = corrections.keys.sorted()
        for (left, right) in zip(anchors, anchors.dropFirst()) {
            let days = distance(corrections[left]!.start.date(using: gregorian)!, corrections[right]!.start.date(using: gregorian)!)
            let months = right.index - left.index
            guard (29 * months ... 30 * months).contains(days) else { throw CalendarError.conflictingMonths }
        }
        // Limit corrections to nearby baseline starts, preventing mislabeled years or unbounded searches.
        for row in corrections.values {
            guard abs(distance(baselineStart(row.month), row.start.date(using: gregorian)!)) <= 7 else { throw CalendarError.invalidDate }
        }
    }

    init(timeZone: TimeZone, offsets: [MonthOffset], confirmed: [MonthCorrection] = []) throws {
        guard offsets.allSatisfy({ $0.month.isValid && (-2 ... 2).contains($0.days) }),
              Set(offsets.map(\.month)).count == offsets.count else { throw CalendarError.invalidDate }
        let source = try CalendarEngine(timeZone: timeZone, confirmed: confirmed)
        let manual = offsets.filter { $0.days != 0 }.map { offset in
            MonthCorrection(month: offset.month,
                            start: CivilDate(source.addingDays(-offset.days, to: source.start(of: offset.month)), in: timeZone),
                            provenance: .manual, sourceID: nil)
        }
        try self.init(timeZone: timeZone, manual: manual, confirmed: confirmed)
    }

    func distance(_ from: Date, _ to: Date) -> Int {
        gregorian.dateComponents([.day], from: from, to: to).day!
    }

    func addingDays(_ days: Int, to date: Date) -> Date {
        gregorian.date(byAdding: .day, value: days, to: date)!
    }

    func baselineStart(_ month: HijriMonth) -> Date {
        baseline.date(from: DateComponents(year: month.year, month: month.month, day: 1))!
    }

    func baselineLength(_ month: HijriMonth) -> Int {
        distance(baselineStart(month), baselineStart(month.advanced(1)))
    }

    func start(of month: HijriMonth) -> Date {
        if let exact = corrections[month] {
            return exact.start.date(using: gregorian)!
        }
        guard let previous = corrections.keys.filter({ $0 < month }).max() else {
            guard let next = corrections.keys.filter({ $0 > month }).min() else { return baselineStart(month) }
            var cursor = next
            var end = corrections[next]!.start.date(using: gregorian)!
            while cursor > month {
                cursor = cursor.advanced(-1)
                let candidate = baselineStart(cursor)
                end = (29 ... 30).contains(distance(candidate, end)) ? candidate : addingDays(-baselineLength(cursor), to: end)
            }
            return end
        }
        var cursor = previous
        var date = corrections[previous]!.start.date(using: gregorian)!
        let next = corrections.keys.filter { $0 > previous }.min()
        while cursor < month {
            var length = baselineLength(cursor)
            if let next, cursor < next {
                let remaining = next.index - cursor.index - 1
                let days = distance(date, corrections[next]!.start.date(using: gregorian)!)
                length = min(max(length, days - 30 * remaining), days - 29 * remaining)
            } else {
                let candidate = baselineStart(cursor.advanced(1))
                if (29 ... 30).contains(distance(date, candidate)) {
                    length = distance(date, candidate)
                }
            }
            date = addingDays(length, to: date)
            cursor = cursor.advanced(1)
        }
        return date
    }

    func resolve(_ date: Date) -> ResolvedDay {
        let parts = baseline.dateComponents([.year, .month], from: date)
        var month = HijriMonth(year: parts.year!, month: parts.month!)
        while date < start(of: month) {
            month = month.advanced(-1)
        }
        while date >= start(of: month.advanced(1)) {
            month = month.advanced(1)
        }
        return ResolvedDay(month: month, day: distance(start(of: month), gregorian.startOfDay(for: date)) + 1,
                           provenance: corrections[month]?.provenance ?? .calculated, sourceID: corrections[month]?.sourceID)
    }

    func days(in month: HijriMonth) -> [Date] {
        let start = start(of: month)
        return (0 ..< distance(start, self.start(of: month.advanced(1)))).map { addingDays($0, to: start) }
    }
}

extension Date.FormatStyle {
    func inZone(_ zone: TimeZone) -> Self {
        var style = self; style.timeZone = zone; style.calendar = Calendar(identifier: .gregorian); return style
    }
}

/// Corrected Hijri dates written out by the locale's own patterns. A correction can give a month a 30th day
/// that the Umm al-Qura calendar lacks, so the parts fill the pattern directly: formatting them through a
/// `Date` would roll Ramadan 30 over to Shawwal 1.
enum HijriDateText {
    /// The month and day as numbers in the locale's order, like "9/30" or "30.9.".
    static func numeric(month: Int, day: Int, locale: Locale) -> String {
        // Islamic CLDR patterns spell months out, so the Gregorian pattern gives the numeric order.
        var numericLocale = Locale.Components(identifier: locale.identifier)
        numericLocale.calendar = .gregorian
        let pattern = DateFormatter.dateFormat(fromTemplate: "Md", options: 0, locale: Locale(components: numericLocale)) ?? "M/d"
        return fill(pattern, month: month, day: day, locale: locale)
    }

    /// Replaces a date pattern's month and day fields, keeping its literals (quoted text, separators, and
    /// direction marks) as they are. Digits follow `locale`, as a date formatter's would.
    static func fill(_ pattern: String, month: Int, day: Int, locale: Locale) -> String {
        var result = ""
        var quoted = false
        var index = pattern.startIndex
        while index < pattern.endIndex {
            let character = pattern[index]
            var next = pattern.index(after: index)
            if character == "'" {
                // Two quotes stand for one; a single quote starts or ends literal text.
                if next < pattern.endIndex, pattern[next] == "'" {
                    result.append("'")
                    index = pattern.index(after: next)
                } else {
                    quoted.toggle()
                    index = next
                }
                continue
            }
            guard !quoted, character.isASCII, character.isLetter else {
                result.append(character)
                index = next
                continue
            }
            var width = 1
            while next < pattern.endIndex, pattern[next] == character {
                width += 1
                next = pattern.index(after: next)
            }
            switch character {
            case "M", "L": result += number(month, width: width, locale: locale)
            case "d": result += number(day, width: width, locale: locale)
            default: break
            }
            index = next
        }
        return result
    }

    private static func number(_ value: Int, width: Int, locale: Locale) -> String {
        value.formatted(.number.locale(locale).grouping(.never).precision(.integerLength(min(width, 2)...)))
    }
}
