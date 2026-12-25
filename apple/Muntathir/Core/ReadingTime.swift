import Foundation

/// A deliberately simple estimate of the primary text, independent of enabled translations.
enum ReadingTime {
    static func words(arabic: String, english: String = "") -> Int {
        let source = arabic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? english : arabic
        let plain = (try? AttributedString(markdown: source, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)).characters).map(String.init) ?? source
        return Int(readingWords(plain: plain))
    }

    static func minutes(words: Int) -> Int {
        Int(readingMinutes(words: UInt32(clamping: words)))
    }

    static func duration(words: Int) -> Measurement<UnitDuration>? {
        let minutes = minutes(words: words)
        guard minutes > 0 else { return nil }
        return minutes < 60 ? Measurement(value: Double(minutes), unit: .minutes)
            : Measurement(value: Double((minutes + 59) / 60), unit: .hours)
    }
}
