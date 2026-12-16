import Foundation
@testable import Muntathir
import Testing

struct HijriDateTextTests {
    static let locales = ["en_US", "en_GB", "ar", "ar_SA@numbers=latn", "de", "es", "fa", "fr", "ja", "ru", "tr", "ur", "zh-Hans"]

    /// Where Gregorian has the same month and day, the text matches what a date formatter writes for the pattern.
    @Test(arguments: locales)
    func matchesTheLocalesNumericDate(identifier: String) throws {
        let locale = Locale(identifier: identifier)
        var numericLocale = Locale.Components(identifier: identifier)
        numericLocale.calendar = .gregorian
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.timeZone = .gmt
        formatter.dateFormat = DateFormatter.dateFormat(fromTemplate: "Md", options: 0, locale: Locale(components: numericLocale))
        for (month, day) in [(1, 1), (9, 5), (9, 30), (12, 29)] {
            let date = try #require(calendar.date(from: DateComponents(year: 2024, month: month, day: day)))
            #expect(HijriDateText.numeric(month: month, day: day, locale: locale) == formatter.string(from: date))
        }
    }

    /// Ramadan 30 after a correction, which the Umm al-Qura calendar would roll over to Shawwal 1.
    @Test func keepsADayTheBaselineMonthLacks() {
        #expect(HijriDateText.numeric(month: 9, day: 30, locale: Locale(identifier: "en_US")) == "9/30")
        #expect(HijriDateText.numeric(month: 2, day: 30, locale: Locale(identifier: "en_GB")) == "30/02")
        #expect(HijriDateText.numeric(month: 9, day: 30, locale: Locale(identifier: "de")) == "30.9.")
    }

    @Test func keepsQuotedTextAndEscapedQuotes() {
        let locale = Locale(identifier: "en_US")
        #expect(HijriDateText.fill("d 'de' M", month: 9, day: 5, locale: locale) == "5 de 9")
        #expect(HijriDateText.fill("d''M", month: 9, day: 5, locale: locale) == "5'9")
        #expect(HijriDateText.fill("dd.MM", month: 9, day: 5, locale: locale) == "05.09")
    }
}
