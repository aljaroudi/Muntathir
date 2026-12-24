import Foundation

/// UTF-16 offsets in the unmodified passage. Only the display layer replaces whitespace.
struct HadithLayout: Hashable, Sendable {
    let matn: Int?
    let breaks: [NSRange]

    // Full text keeps the marks. Capture only the gap after قال: or between قال قال.
    private static let said = #"ق[ـ\p{M}\p{Cf}]*ا[ـ\p{M}\p{Cf}]*ل[ـ\p{M}\p{Cf}]*+"#
    private static let gap = #"[\p{Zs}\t\p{Cf}]"#
    private static let speech = try! NSRegularExpression(pattern: #"(?<![\p{L}\p{M}\p{N}])\#(said)(?:\#(gap)*:|(?=\#(gap)+\#(said)(?![\p{L}\p{N}])))(\#(gap)*)(?=[^\s\p{Cf}\p{Z}])"#)
    // Stop at the first report or first-person account, skipping قال حدثنا and similar relays.
    private static let relay = #"(?:عن|حدثنا|حدثني|[اأ]خبرنا|[اأ]خبرني|[اأ]نبأنا|روى)"#
    private static let report = #"قال(?:\s*+:\s*+|\s++)(?![:\s]|\#(relay)(?!\p{L}))(?=.)"#
    private static let account = #"(?=(?:[اأ]ن\s+(?:النبي|رسول\s+الله|[اأ]با\s+(?:جعفر|عبد\s+الله))|سألته|سألت|سمعت|قلت(?!\s+عن\s))\s)"#
    private static let terminal = try! NSRegularExpression(pattern: #"(?<!\p{L})(?:\#(report)|\#(account)|عليه\s+السلام\s*\)?\s*:\s*(?=\S))"#)
    private static let transmission = try! NSRegularExpression(pattern: #"(?:^|\s)(?:و?\#(relay)|ب[اإ]سناده)\s+"#)
    private static let ambiguous = try! NSRegularExpression(pattern: #"[.؟!«»"]|\n\s*\n|(?:^|\s)(?:قلت\s+عن|فقال|ح\s+وحدثنا|قال\s*:?\s*عن\s)"#)

    static func matnStart(_ text: String) -> Int? {
        // Only inspect the opening chain. Keep an offset for each retained UTF-16 unit.
        var plain = ""
        var positions = [Int]()
        for (index, unit) in text.utf16.prefix(1200).enumerated() {
            guard let scalar = Unicode.Scalar(unit) else { return nil }
            if scalar == "ـ" || scalar.properties.generalCategory == .format || scalar.properties.generalCategory == .nonspacingMark {
                continue
            }
            positions.append(index)
            plain.unicodeScalars.append(scalar)
        }
        let range = NSRange(location: 0, length: positions.count)
        guard let hit = terminal.firstMatch(in: plain, range: range) else { return nil }
        let prefix = NSRange(location: 0, length: hit.range.location)
        let links = transmission.matches(in: plain, range: prefix)
        guard let first = links.first, first.range.location < 120,
              ambiguous.firstMatch(in: plain, range: prefix) == nil else { return nil }
        // A single عن can just mean “about”.
        if links.count == 1, (plain as NSString).substring(with: first.range).contains("عن"),
           !(plain as NSString).substring(with: prefix).contains("عليه")
        {
            return nil
        }
        return positions[NSMaxRange(hit.range)]
    }

    static func preview(_ source: String, terms: [String]) -> String {
        guard let start = matnStart(source) else { return source }
        let raw = source as NSString
        guard SearchMatch.firstMatch(in: raw.substring(to: start), terms: terms) == nil else { return source }
        return raw.substring(from: start)
    }

    init(_ text: String, opening: Bool = true) {
        matn = opening ? Self.matnStart(text) : nil
        let raw = text as NSString
        var ranges = Self.speech.matches(in: text, range: NSRange(location: 0, length: raw.length)).map { $0.range(at: 1) }
        if let matn, !ranges.contains(where: { NSMaxRange($0) == matn }) {
            var start = matn
            while start > 0, let scalar = Unicode.Scalar(raw.character(at: start - 1)), CharacterSet.whitespaces.contains(scalar) {
                start -= 1
            }
            if start > 0, raw.character(at: start - 1) != 10 {
                ranges.append(NSRange(location: start, length: matn - start))
                ranges.sort { $0.location < $1.location }
            }
        }
        breaks = ranges
    }
}
