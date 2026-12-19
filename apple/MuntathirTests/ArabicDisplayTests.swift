@testable import Muntathir
import Testing
import UIKit

struct ArabicDisplayTests {
    @Test func honorificsKeepOriginalSelections() {
        let phrase = "صَلَّى اللهُ عَلَيْهِ وَآلِهِ وَسَلَّمَ"
        let source = NSMutableAttributedString(string: "🌙 (\(phrase)) عَليه  السّلام، جل جلاله صلى الله عليه وسلم صلى الله عليه وآله عليها السلام عليهما السلام عليهم السلام")
        let range = (source.string as NSString).range(of: phrase)
        let partial = NSRange(location: range.location + 3, length: 2)
        source.addAttribute(.underlineStyle, value: 1, range: partial)
        for marks in [true, false] {
            let display = ArabicDisplay(source, showMarks: marks, honorifics: true)
            #expect(display.attributed.string == "🌙 (﵌) ﵇، ﷻ ﵌ ﵌ عليها السلام عليهما السلام عليهم السلام")
            let symbol = NSRange(location: range.location, length: 1)
            #expect(display.sourceRange(symbol) == range)
            #expect(display.displayRange(partial) == symbol)
            #expect(display.attributed.attribute(.underlineStyle, at: symbol.location, effectiveRange: nil) != nil)
            #expect(display.sourceRange(NSRange(location: 0, length: display.attributed.length)).length == source.length)
        }
    }

    @MainActor @Test func hiddenMarksAroundSymbolsPreserveCopyAndPreview() {
        let text = "قَالَ عَلَيْهِ السَّـلَامُ ثُمَّ جَلَّ جَلَالُهُ"
        let display = ArabicDisplay(NSMutableAttributedString(string: text), showMarks: false, honorifics: true)
        #expect(display.attributed.string == "قال ﵇ ثم ﷻ")
        let selected = display.sourceRange(NSRange(location: 4, length: 4))
        #expect((text as NSString).substring(with: selected) == "عَلَيْهِ السَّـلَامُ ثُمَّ")
        let preview = SearchMatchText(HadithText.highlighted(text, terms: ["السلام"]), honorifics: true)
        #expect(String(preview.text.characters) == "قَالَ ﵇ ثُمَّ ﷻ")
    }

    @Test func selectionAndStyleSurviveHiddenMarks() {
        let prefix = "🌙 أ آ أ آ ۖ "
        let word = "رَّحۡمَٰنࣰ"
        let original = NSMutableAttributedString(string: prefix + word)
        let sourceRange = NSRange(location: prefix.utf16.count, length: word.utf16.count)
        original.addAttribute(.underlineStyle, value: 1, range: sourceRange)
        let display = ArabicDisplay(original, showMarks: false)
        let visible = NSRange(location: prefix.utf16.count, length: 4)
        #expect(Array(display.attributed.string.utf16) == Array((prefix + "رحمن").utf16))
        #expect(display.displayRange(sourceRange) == visible)
        let saved = HighlightRange(display.sourceRange(visible), in: original.string)
        #expect(saved?.quote == word)
        #expect(saved?.validated(in: original.string) == sourceRange)
        #expect(display.attributed.attribute(.underlineStyle, at: visible.location, effectiveRange: nil) != nil)
        #expect(ArabicDisplay(original, showMarks: true).attributed.string == prefix + word)
    }
}
