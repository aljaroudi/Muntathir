import SwiftUI

struct QuranPageReader: View {
    let page: QuranPage
    let surahs: [QuranSurah]
    let highlight: ReadingHighlight?
    let select: (Ayah) -> Void
    @Environment(\.searchMatchQuery) private var searchQuery
    @Environment(\.quranUserStore) private var store
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiate
    @Environment(\.locale) private var locale
    @State private var editing: ReadingHighlight?
    @State private var additionalHighlights: [ReadingHighlight] = []
    @State private var actionVerse: Ayah?
    @State private var tappedHighlights: [ReadingHighlight] = []
    @State private var choosingHighlight = false
    @State private var actions = VerseActionState()
    /// Lines shorter than this scroll within the page instead of shrinking the script past readability.
    @ScaledMetric(relativeTo: .body) private var minimumLineHeight = QuranPageLayout.minimumLineHeight

    var body: some View {
        let content = QuranPageText(page: page, surahs: surahs)
        let highlights = (store?.highlights ?? []).filter { !$0.isHadith && $0.ruling == nil && content.verses[$0.source] != nil }
        let missingFocus = highlight.flatMap { value in highlights.contains { $0.id == value.id } ? nil : value }
        let mappedHighlights = highlights + [missingFocus].compactMap(\.self)
        let ranges = Dictionary(uniqueKeysWithValues: mappedHighlights.map { ($0.id, content.displayRanges(for: $0)) })
        GeometryReader { geometry in
            let layout = QuranPageLayout(size: geometry.size, lineCount: content.lines.count,
                                         minimumLineHeight: minimumLineHeight, fold: HorizontalFold.read(geometry))
            let page = text(content, layout: layout, highlights: highlights, ranges: ranges)
                .frame(width: layout.textWidth, height: layout.textHeight)
            if layout.scrolls {
                // Too short for 15 readable lines (iPhone landscape): scroll within the page.
                ScrollView {
                    page.frame(width: geometry.size.width)
                }
            } else {
                // Lines start at the top when they must step over the fold.
                page.frame(width: geometry.size.width, height: geometry.size.height,
                           alignment: layout.gapAfterLine == nil ? .center : .top)
            }
        }
        .sheet(item: $editing) { value in
            HighlightEditor(highlight: value, existing: highlights.contains { $0.id == value.id }, additionalHighlights: additionalHighlights)
        }
        .confirmationDialog("Highlights", isPresented: $choosingHighlight, titleVisibility: .visible) {
            ForEach(tappedHighlights) { value in
                Button(value.note.isEmpty ? String(value.excerpt.prefix(60)) : value.note) { editing = value }
            }
        }
        .confirmationDialog("Verse actions", isPresented: Binding(get: { actionVerse != nil }, set: {
            if !$0 {
                actionVerse = nil
            }
        }), titleVisibility: .visible) {
            if let ayah = actionVerse {
                VerseActionMenu(ayah: ayah, translation: nil, actions: actions)
            }
        }
        .modifier(VerseActionPresentation(actions: actions, anchor: .point(.center)))
    }

    private func text(_ content: QuranPageText, layout: QuranPageLayout, highlights: [ReadingHighlight],
                      ranges: [String: [NSRange]]) -> some View
    {
        SelectableHighlightText(
            attributed: SearchMatch.applying(to: Self.attributed(content, width: layout.textWidth, lineHeight: layout.lineHeight,
                                                                 gapAfterLine: layout.gapAfterLine, gap: layout.gap), query: searchQuery),
            highlights: highlights, block: "arabic", focused: highlight,
            differentiate: differentiate,
            select: { selection in
                let drafts = content.highlights(in: selection)
                additionalHighlights = Array(drafts.dropFirst())
                editing = drafts.first
            }, tap: { matches in
                additionalHighlights = []
                if matches.count == 1 {
                    editing = matches.first
                } else {
                    tappedHighlights = matches; choosingHighlight = true
                }
            }, mappedRanges: ranges,
            additionalActions: { selection in
                content.sources(in: selection).compactMap { source in
                    guard let ayah = content.verses[source] else { return nil }
                    return HighlightTextAction(title: String(localized: "Actions for verse \(QuranReference.display(source, locale: locale))"), systemImage: "ellipsis.circle") {
                        select(ayah)
                        actionVerse = ayah
                    }
                }
            }, selectionChanged: { range in
                if let source = content.sources(in: [range]).first, let ayah = content.verses[source] {
                    select(ayah)
                }
            }, canHighlight: content.canHighlight
        )
        .accessibilityIdentifier("quran-page-text-\(page.number)")
        // Highlights open with a tap on their words, and a verse's actions from the selection menu, neither of
        // which VoiceOver or Switch Control can aim at on a page of text.
        .accessibilityActions {
            ForEach(highlights.filter { ranges[$0.id]?.isEmpty == false }) { highlight in
                Button(highlight.accessibilityActionName) {
                    additionalHighlights = []
                    editing = highlight
                }
            }
            ForEach(Self.verses(in: content)) { ayah in
                Button("Actions for verse \(QuranReference.display(ayah.id, locale: locale))") {
                    select(ayah)
                    actionVerse = ayah
                }
            }
        }
    }

    /// The page's verses in reading order.
    static func verses(in content: QuranPageText) -> [Ayah] {
        var seen = Set<String>()
        return content.words.compactMap { word in
            seen.insert(word.source).inserted ? content.verses[word.source] : nil
        }
    }

    /// `gap` follows line `gapAfterLine`, keeping the lines after it off a horizontal fold.
    static func attributed(_ content: QuranPageText, width: CGFloat, lineHeight: CGFloat,
                           gapAfterLine: Int? = nil, gap: CGFloat = 0) -> NSMutableAttributedString
    {
        let reference = PlatformFont(name: "KFGQPCHAFSUthmanicScript-Regula", size: 100) ?? .systemFont(ofSize: 100)
        let text = content.text as NSString
        let widest = content.lines.map { text.substring(with: $0.range).size(withAttributes: [.font: reference]).width }.max() ?? 1
        let size = min(100 * max(1, width - 2) / max(1, widest), lineHeight * 0.6)
        let font = reference.withSize(size)
        let result = NSMutableAttributedString(string: content.text, attributes: [.font: font, .foregroundColor: PlatformColor.label])
        for (index, line) in content.lines.enumerated() {
            let style = NSMutableParagraphStyle()
            if index + 1 == gapAfterLine {
                style.paragraphSpacing = gap
            }
            style.baseWritingDirection = .rightToLeft
            style.alignment = line.kind != .ayah || line.centered ? .center : .justified
            style.minimumLineHeight = lineHeight
            style.maximumLineHeight = lineHeight
            let paragraphRange = NSRange(location: line.range.location, length: min(line.range.length + 1, result.length - line.range.location))
            result.addAttribute(.paragraphStyle, value: style, range: paragraphRange)
            if line.kind == .ayah, !line.centered, let indices = Range(line.range, in: content.text) {
                let spaces = content.text[indices].indices.filter { content.text[$0] == " " }
                let measured = text.substring(with: line.range).size(withAttributes: [.font: font]).width
                let expansion = max(0, width - 2 - measured) / CGFloat(max(1, spaces.count))
                // UIKit leaves forced lines ragged; spacing real spaces keeps selection and backgrounds continuous.
                for index in spaces {
                    result.addAttribute(.kern, value: expansion, range: NSRange(index ... index, in: content.text))
                }
            }
        }
        return result
    }
}

/// Fits a mushaf page's lines to its slot: readable lines that scroll when the slot is too short,
/// a printed page's proportions on wide slots, and no line on a horizontal fold.
nonisolated struct QuranPageLayout: Equatable {
    static let lines: CGFloat = 15
    /// Lines below this make the script too small to read comfortably.
    static let minimumLineHeight: CGFloat = 28
    /// Width to height of the text block; wider stretches word spacing across the page.
    static let maximumAspect: CGFloat = 0.7

    var lineHeight: CGFloat
    var textWidth: CGFloat
    var textHeight: CGFloat
    /// The number of lines above the fold, followed by `gap`.
    var gapAfterLine: Int?
    var gap: CGFloat = 0
    var scrolls: Bool

    init(size: CGSize, lineCount: Int, minimumLineHeight: CGFloat, fold: HorizontalFold) {
        lineHeight = max(minimumLineHeight, size.height / Self.lines)
        if fold.active, let span = fold.span, span.lowerBound > 0, span.upperBound < size.height {
            // Step the lines below the fold past it, shrinking lines slightly to make room.
            var height = (size.height - (span.upperBound - span.lowerBound)) / Self.lines
            let above = min(lineCount, Int(span.lowerBound / max(1, height)))
            if above > 0, above < lineCount {
                height = min(height, (size.height - span.upperBound) / CGFloat(lineCount - above))
                if height >= minimumLineHeight {
                    lineHeight = height
                    gapAfterLine = above
                    gap = span.upperBound - CGFloat(above) * height
                }
            }
        }
        textHeight = lineHeight * CGFloat(lineCount) + gap
        textWidth = max(1, min(size.width, lineHeight * Self.lines * Self.maximumAspect))
        scrolls = textHeight > size.height + 0.5
    }
}
