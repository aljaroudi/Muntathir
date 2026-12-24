import CoreGraphics

/// Justifies Arabic verse with tatweel (ـ, kashida), the way printed dīwāns stretch each line to a common width.
/// Offsets count Unicode scalars, so they apply alike to `String`, `AttributedString` and `NSAttributedString`.
enum Kashida {
    static let tatweel: Unicode.Scalar = "\u{0640}"
    /// The most tatweels one join takes, and the most joins one word stretches at, so no word balloons.
    static let cap = 4
    static let joinsPerWord = 2

    struct Insertion: Equatable {
        let offset: Int
        let count: Int
    }

    // Letters that connect to the letter after them, and those that connect only to the letter before.
    private static let dualJoining = Set("ئبتثجحخسشصضطظعغفقكلمنهىيٮٯپچڤکگھی".unicodeScalars)
    private static let rightJoining = Set("آأؤإاةدذرزوٱژ".unicodeScalars)
    private static let alefs = Set("آأإاٱ".unicodeScalars)
    private static let lam: Unicode.Scalar = "ل"

    /// Where a tatweel may go in a line, best first: each word's last join, longest words first, then each word's next join back.
    static func slots(in line: String) -> [Int] {
        ranked(line).slots
    }

    /// The slots, best first, and how many words have one: the first round, one tatweel per word.
    private static func ranked(_ line: String) -> (slots: [Int], words: Int) {
        // Each word's letters, with the offset of each; harakat stay with their letter, so the tatweel goes after them.
        var letters: [[(scalar: Unicode.Scalar, offset: Int)]] = [[]]
        for (offset, scalar) in line.unicodeScalars.enumerated() where scalar.properties.generalCategory != .nonspacingMark {
            if scalar.properties.isWhitespace {
                if !letters[letters.count - 1].isEmpty {
                    letters.append([])
                }
            } else {
                letters[letters.count - 1].append((scalar, offset))
            }
        }
        let words = letters.map { word in
            let joins = word.indices.dropFirst().filter { index in
                let (previous, scalar) = (word[index - 1].scalar, word[index].scalar)
                // Anything else — an existing tatweel, punctuation, a digit — breaks the run of joins.
                guard dualJoining.contains(previous), dualJoining.contains(scalar) || rightJoining.contains(scalar) else { return false }
                // لا keeps its ligature, and so does the name of God (لله in الله، لله، والله).
                if previous == lam, alefs.contains(scalar) {
                    return false
                }
                let name = word[max(0, index - 2) ..< min(word.count, index + 2)].map(\.scalar)
                return !String(String.UnicodeScalarView(name)).contains("لله")
            }
            return (length: word.count, joins: joins.suffix(joinsPerWord).map { word[$0].offset })
        }
        let order = words.enumerated().sorted { ($0.element.length, -$0.offset) > ($1.element.length, -$1.offset) }
        var result: [Int] = []
        for round in 0 ..< (words.map(\.joins.count).max() ?? 0) {
            for (_, word) in order where round < word.joins.count {
                result.append(word.joins[word.joins.count - 1 - round])
            }
        }
        return (result, words.count { !$0.joins.isEmpty })
    }

    /// Spreads `count` tatweels evenly over the best slots, at most `cap` to a slot; any excess is dropped.
    static func insertions(in line: String, count: Int) -> [Insertion] {
        let (slots, words) = ranked(line)
        guard count > 0, !slots.isEmpty else { return [] }
        // One per word before any word takes a second; more slots only once every used one is full.
        let used = min(slots.count, max(min(words, count), (count + cap - 1) / cap))
        return slots.prefix(used).enumerated()
            .map { index, offset in Insertion(offset: offset, count: min(cap, count / used + (index < count % used ? 1 : 0))) }
            .sorted { $0.offset < $1.offset }
    }

    static func apply(_ insertions: [Insertion], to text: String) -> String {
        var scalars = Array(text.unicodeScalars)
        for insertion in insertions.reversed() {
            scalars.insert(contentsOf: repeatElement(tatweel, count: insertion.count), at: insertion.offset)
        }
        var result = String.UnicodeScalarView()
        result.append(contentsOf: scalars)
        return String(result)
    }

    static func stretch(_ line: String, by count: Int) -> String {
        apply(insertions(in: line, count: count), to: line)
    }

    /// The edges lines stretch to, widest first. The widest line that fits unwrapped sets the first, and every line
    /// that can reach it joins it; the widest line left sets the next. Long and short lines of mixed-meter verse
    /// then each share an edge, and wide columns don't pull verse apart.
    /// A line's inset (a speaker's rule) counts toward its width, so indented stanzas end on the same edge.
    static func tiers(for lines: [(text: String, inset: CGFloat)], width: CGFloat, measure: (String) -> CGFloat) -> [CGFloat] {
        var remaining = lines.compactMap { line -> (natural: CGFloat, reach: CGFloat)? in
            let natural = measure(line.text) + line.inset
            guard natural <= width else { return nil }
            return (natural, reach(of: line.text, measure: measure) + line.inset)
        }
        .sorted { $0.natural > $1.natural }
        var result: [CGFloat] = []
        while let widest = remaining.first {
            result.append(widest.natural)
            remaining.removeAll { $0.reach >= widest.natural }
        }
        return result
    }

    /// The widest `line` gets fully stretched, plus a tatweel of slack, as `count(for:to:measure:)` allows.
    private static func reach(of line: String, measure: (String) -> CGFloat) -> CGFloat {
        let natural = measure(line)
        let limit = slots(in: line).count * cap
        guard limit > 0 else { return natural }
        let step = max(0, measure(stretch(line, by: 1)) - natural)
        return measure(stretch(line, by: limit)) + step
    }

    /// The most tatweels that bring `line` to `target`, or none if it can't get there with a modest stretch:
    /// a short line left as written reads better than one pulled apart that still falls short.
    static func count(for line: String, to target: CGFloat, measure: (String) -> CGFloat) -> Int {
        let limit = slots(in: line).count * cap
        let natural = measure(line)
        guard limit > 0, natural < target else { return 0 }
        let step = measure(stretch(line, by: 1)) - natural
        guard step > 0 else { return 0 }
        // Estimate from one tatweel's width, then correct: joining can change the advances around it.
        var count = min(limit, Int((target - natural) / step))
        while count > 0, measure(stretch(line, by: count)) > target {
            count -= 1
        }
        while count < limit, measure(stretch(line, by: count + 1)) <= target {
            count += 1
        }
        return measure(stretch(line, by: count)) + step < target ? 0 : count
    }

    /// Insertions for every newline-separated line of `text`, each stretched to the widest tier it reaches,
    /// with offsets into the whole text.
    static func justify(_ text: String, tiers: [CGFloat], inset: CGFloat, measure: (String) -> CGFloat) -> [Insertion] {
        var result: [Insertion] = []
        var start = 0
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = String(line)
            let natural = measure(line) + inset
            var count = 0
            for tier in tiers where natural < tier {
                count = self.count(for: line, to: tier - inset, measure: measure)
                if count > 0 {
                    break
                }
            }
            result += insertions(in: line, count: count).map { Insertion(offset: start + $0.offset, count: $0.count) }
            start += line.unicodeScalars.count + 1
        }
        return result
    }
}
