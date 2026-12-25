import SwiftUI

struct ReadingTextStyle: ViewModifier {
    nonisolated static let scheherazadeScale: CGFloat = 0.8

    var arabic = false
    var hadith = false
    var heading: Int?
    var adjustable = true
    @AppStorage("readingSizePercent") private var percent = 100
    @ScaledMetric(relativeTo: .body) private var bodySize = 17
    @ScaledMetric(relativeTo: .title2) private var arabicSize = 28

    func body(content: Content) -> some View {
        let scale = adjustable ? Double(min(160, max(80, percent))) / 100 : 1
        let fontScale = arabic && hadith ? Self.scheherazadeScale : 1
        let size = (arabic ? arabicSize : bodySize) * scale * fontScale * (heading.map { $0 <= 2 ? 1.3 : 1.1 } ?? 1)
        let font = arabic
            ? PlatformFont(name: hadith ? "ScheherazadeNew-Regular" : "KFGQPCHAFSUthmanicScript-Regula", size: size) ?? PlatformFont.systemFont(ofSize: size)
            : PlatformFont.systemFont(ofSize: size, weight: heading == nil ? .regular : .semibold)
        content
            .font(Font(font))
            // Subtract native leading; never compress the font’s diacritics below its natural line height.
            .lineSpacing(adjustable ? max(0, size * 1.75 - font.lineHeight) : (arabic ? 12 : 0))
    }
}

extension View {
    func readingText(arabic: Bool = false, hadith: Bool = false, heading: Int? = nil, adjustable: Bool = true) -> some View {
        modifier(ReadingTextStyle(arabic: arabic, hadith: hadith, heading: heading, adjustable: adjustable))
    }

    func readingColumn() -> some View {
        frame(maxWidth: 640).frame(maxWidth: .infinity)
    }

    /// `readingColumn()` for a `List`: narrows the rows, not the list, so the whole width still scrolls
    /// and the scroll indicator stays at the edge.
    func readingListColumn() -> some View {
        modifier(ReadingListColumn())
    }
}

private struct ReadingListColumn: ViewModifier {
    @State private var width: CGFloat = 0

    func body(content: Content) -> some View {
        content
            // Extra safe area adds to the list's own margins, so compact widths get none and look as before.
            .safeAreaPadding(.horizontal, max(0, (width - 680) / 2))
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}
