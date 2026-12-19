import SwiftUI

/// Boundaries use UTF-16, matching native text selection and saved highlights.
struct ArabicDisplay {
    private static let marks = CharacterSet(charactersIn: Unicode.Scalar(0x064B)! ... Unicode.Scalar(0x0652)!)
        .union(CharacterSet(charactersIn: "\u{0656}\u{0657}\u{0670}\u{06E1}\u{08F0}\u{08F1}\u{08F2}"))
    static func plain(_ text: String) -> String {
        String(text.unicodeScalars.filter { !marks.contains($0) })
    }

    let attributed: NSMutableAttributedString
    private var displayed: [Int] = []
    private var original: [Int] = []

    private static let phrases: NSRegularExpression = {
        func phrase(_ words: String) -> String {
            words.map { letter in
                if letter == " " {
                    return #"\h*"#
                }
                let base = switch letter {
                case "ى": "[ىيی]"
                case "ي": "[يی]"
                case "آ": "[آا]"
                default: String(letter)
                }
                return base + #"[ـ\p{M}]*"#
            }.joined()
        }
        let blessings = ["صلى الله عليه وآله وسلم", "صلى الله عليه وآله", "صلى الله عليه وسلم"].map(phrase).joined(separator: "|")
        let pattern = #"(?<![\p{L}\p{M}])(?:(\#(blessings)|ﷺ)|(\#(phrase("عليه السلام")))|\#(phrase("جل جلاله")))(?![\p{L}\p{M}])"#
        return try! NSRegularExpression(pattern: pattern)
    }()

    static func substitutions(_ source: String) -> [(range: NSRange, symbol: String)] {
        phrases.matches(in: source, range: NSRange(location: 0, length: source.utf16.count)).map {
            ($0.range, $0.range(at: 1).length > 0 ? "﵌" : $0.range(at: 2).length > 0 ? "﵇" : "ﷻ")
        }
    }

    init(_ source: NSMutableAttributedString, showMarks: Bool, honorifics: Bool = false, layout: HadithLayout? = nil) {
        var matches = honorifics ? Self.substitutions(source.string) : []
        if let layout {
            if let end = layout.matn {
                source.addAttribute(.foregroundColor, value: PlatformColor.label.withAlphaComponent(0.65), range: NSRange(location: 0, length: end))
            }
            matches += layout.breaks.map { (range: $0, symbol: "\n") }
            // An insertion immediately before an honorific must precede its contraction.
            matches.sort { ($0.range.location, $0.range.length) < ($1.range.location, $1.range.length) }
        }
        guard !matches.isEmpty || (!showMarks && source.string.rangeOfCharacter(from: Self.marks) != nil) else {
            attributed = source
            return
        }
        attributed = NSMutableAttributedString(attributedString: source)
        original = [0]
        displayed = [0]
        var next = 0
        var removed = IndexSet()
        for (index, unit) in source.string.utf16.enumerated() {
            if next < matches.count, matches[next].range == NSRange(location: index, length: 0) {
                original.append(index)
                displayed[index] += 1
                next += 1
            }
            if next < matches.count, index >= matches[next].range.location {
                if index + 1 == NSMaxRange(matches[next].range) {
                    original.append(index + 1)
                    next += 1
                }
            } else if !showMarks, let scalar = Unicode.Scalar(unit), Self.marks.contains(scalar) {
                original[original.count - 1] = index + 1
                removed.insert(original.count - 1 + removed.count)
            } else {
                original.append(index + 1)
            }
            displayed.append(original.count - 1)
        }
        for (range, symbol) in matches.reversed() {
            var attributes = source.attributes(at: range.location, effectiveRange: nil)
            if symbol == "\n" {
                if NSMaxRange(range) == layout?.matn,
                   let style = (attributes[.paragraphStyle] as? NSParagraphStyle)?.mutableCopy() as? NSMutableParagraphStyle,
                   let font = attributes[.font] as? PlatformFont
                {
                    style.paragraphSpacing = font.pointSize * 0.25
                    attributes[.paragraphStyle] = style
                }
                attributes[.underlineStyle] = nil
                attributed.replaceCharacters(in: range, with: NSAttributedString(string: symbol, attributes: attributes))
                continue
            }
            source.enumerateAttribute(.underlineStyle, in: range) { value, _, _ in
                if let value {
                    attributes[.underlineStyle] = value
                }
            }
            attributed.replaceCharacters(in: range, with: NSAttributedString(string: symbol, attributes: attributes))
        }
        // Delete marks at their positions after phrase contraction.
        for range in removed.rangeView.reversed() {
            let start = range.lowerBound
            attributed.deleteCharacters(in: NSRange(location: start, length: range.count))
        }
    }

    func displayRange(_ range: NSRange) -> NSRange {
        guard !displayed.isEmpty else { return range }
        let start = displayed[range.location]
        var end = displayed[NSMaxRange(range)]
        if original[end] < NSMaxRange(range) {
            end += 1
        }
        return NSRange(location: start, length: end - start)
    }

    func sourceRange(_ range: NSRange) -> NSRange {
        map(range, using: original)
    }

    private func map(_ range: NSRange, using offsets: [Int]) -> NSRange {
        guard !offsets.isEmpty else { return range }
        return NSRange(location: offsets[range.location], length: offsets[NSMaxRange(range)] - offsets[range.location])
    }
}
