import SwiftUI

struct ShareHighlightText: View {
    let text: AttributedString
    let highlights: [ReadingHighlight]
    let block: String
    var sourceText: String?
    var offset = 0
    var layout: HadithLayout?

    var body: some View {
        rendered.textRenderer(HighlightRenderer())
            // Selectable text uses a native drawing path that bypasses image highlight rendering.
            .textSelection(.disabled)
    }

    private var rendered: Text {
        guard !highlights.isEmpty || layout != nil else { return Text(text) }
        return segments.reduce(Text("")) { result, segment in
            let part = Text(segment.text)
            if let color = segment.color {
                return Text("\(result)\(part.customAttribute(Background(color: Color(color))))")
            }
            return Text("\(result)\(part)")
        }
    }

    var segments: [(text: AttributedString, color: PlatformColor?)] {
        let raw = String(text.characters)
        let colored = HighlightTextContent.applying(highlights, to: NSAttributedString(string: sourceText ?? raw), block: block)
        var slice = colored.attributedSubstring(from: NSRange(location: offset, length: raw.utf16.count))
        var text = text
        if let layout {
            let passage = NSMutableAttributedString(attributedString: NSAttributedString(text))
            slice.enumerateAttribute(.backgroundColor, in: NSRange(location: 0, length: slice.length)) { color, range, _ in
                if let color {
                    passage.addAttribute(.backgroundColor, value: color, range: range)
                }
            }
            let display = ArabicDisplay(passage, showMarks: true, layout: layout).attributed
            slice = display
            let copy = NSMutableAttributedString(attributedString: display)
            copy.removeAttribute(.backgroundColor, range: NSRange(location: 0, length: copy.length))
            text = AttributedString(copy)
        }
        let visible = slice.string
        var result: [(text: AttributedString, color: PlatformColor?)] = []
        slice.enumerateAttribute(.backgroundColor, in: NSRange(location: 0, length: slice.length)) { color, range, _ in
            guard let indices = Range(range, in: visible),
                  let start = AttributedString.Index(indices.lowerBound, within: text),
                  let end = AttributedString.Index(indices.upperBound, within: text) else { return }
            result.append((AttributedString(text[start ..< end]), color as? PlatformColor))
        }
        return result
    }

    private struct Background: TextAttribute {
        let color: Color
    }

    private struct HighlightRenderer: TextRenderer {
        func draw(layout: Text.Layout, in context: inout GraphicsContext) {
            for line in layout {
                for run in line {
                    if let background = run[Background.self] {
                        context.fill(Path(run.typographicBounds.rect), with: .color(background.color))
                    }
                }
                context.draw(line)
            }
        }
    }
}
