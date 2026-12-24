import SwiftUI

struct TodayPage<Content: View>: View {
    let transparentBackground: Bool
    @ViewBuilder var content: Content
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var minimumColumnWidth = 320
    @State private var geometry = TodayPageGeometry()
    @State private var availableWidth: CGFloat = 0

    var body: some View {
        let twoColumns = Self.usesColumns(width: availableWidth, minimumColumnWidth: minimumColumnWidth,
                                          folded: geometry.division.width > 0, typeSize: typeSize)
        let layout = twoColumns
            ? AnyLayout(TodayColumnsLayout(minimumColumnWidth: minimumColumnWidth, geometry: geometry))
            : AnyLayout(VStackLayout(spacing: 18))
        ScrollView {
            layout { content }
                .frame(maxWidth: Self.maximumWidth(twoColumns: twoColumns))
                .onGeometryChange(for: TodayPageGeometry.self) { proxy in
                    TodayPageGeometry.read(proxy)
                } action: { geometry = $0 }
                .padding(16)
                .frame(maxWidth: .infinity)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { availableWidth = $0 }
        .background(transparentBackground ? Color.clear : Color.groupedBackground)
    }

    /// Two columns when both fit side by side within the page's padding, or whenever a fold already divides it.
    static func usesColumns(width: CGFloat, minimumColumnWidth: CGFloat, folded: Bool, typeSize: DynamicTypeSize) -> Bool {
        guard !typeSize.isAccessibilitySize else { return false }
        return folded || width - 32 >= minimumColumnWidth * 2 + 18
    }

    static func maximumWidth(twoColumns: Bool) -> CGFloat {
        twoColumns ? 1120 : 760
    }
}

nonisolated struct TodayColumnKey: LayoutValueKey {
    static let defaultValue = 0
}

/// A vertical fold (book pose on iPhone Duo), reduced to its horizontal extent so scrolling doesn't change it.
nonisolated struct TodayPageGeometry: Equatable, Sendable {
    /// The fold's frame, which includes the margins that interactive content keeps clear of.
    var division: CGRect = .zero
    var active = false

    static func read(_ proxy: GeometryProxy) -> Self {
        var result = Self()
        if #available(iOS 27.1, macOS 27.1, *),
           let region = proxy.reservedRegions(kind: .division, options: .includeInactive)
               .first(where: { $0.frame.height > $0.frame.width && $0.frame.width > 0 })
        {
            // Scrolling changes vertical coordinates, but only the horizontal fold affects these columns.
            result.division = CGRect(x: region.frame.minX, y: 0, width: region.frame.width, height: 0)
            result.active = region.isActive
        }
        return result
    }

    /// Splits at the fold, keeping clear of it and its margins while it's active.
    func columns(in width: CGFloat, minimumWidth: CGFloat) -> TodayColumns? {
        let folded = division.width > 0
        let center = folded ? division.midX : width / 2
        let start = active ? min(center - 9, division.minX) : center - 9
        let end = active ? max(center + 9, division.maxX) : center + 9
        // An open iPhone Duo leaves halves narrower than the usual minimum; there the fold decides the split.
        let minimum = folded ? min(minimumWidth, 240) : minimumWidth
        guard start >= minimum, width - end >= minimum else { return nil }
        return TodayColumns(leadingWidth: start, trailingOrigin: end, trailingWidth: width - end)
    }

    /// The side of an active fold with the most room, when the fold crosses `content`; otherwise `nil`.
    func clearSide(in width: CGFloat, content: ClosedRange<CGFloat>) -> ClosedRange<CGFloat>? {
        guard active, division.width > 0, division.minX < content.upperBound, division.maxX > content.lowerBound else { return nil }
        let leading = min(width, max(0, division.minX)), trailing = max(0, min(width, division.maxX))
        return leading >= width - trailing ? 0 ... leading : trailing ... width
    }
}

/// A horizontal fold (tabletop pose on iPhone Duo), reduced to its vertical extent so paging sideways doesn't change it.
nonisolated struct HorizontalFold: Equatable, Sendable {
    /// The fold's span, including the margins that interactive content keeps clear of.
    var span: ClosedRange<CGFloat>?
    var active = false

    static func read(_ proxy: GeometryProxy) -> Self {
        var result = Self()
        if #available(iOS 27.1, macOS 27.1, *),
           let region = proxy.reservedRegions(kind: .division, options: .includeInactive)
               .first(where: { $0.frame.width > $0.frame.height && $0.frame.height > 0 })
        {
            result.span = region.frame.minY ... region.frame.maxY
            result.active = region.isActive
        }
        return result
    }
}

extension View {
    /// Fills the proposed width and, while an active vertical fold crosses the centred content,
    /// moves the content beside the fold where there's most room. Has no effect before iOS 27.1.
    func clearOfFold() -> some View {
        modifier(ClearOfFold())
    }
}

private struct ClearOfFold: ViewModifier {
    @State private var geometry = TodayPageGeometry()

    func body(content: Content) -> some View {
        FoldAvoidingLayout(geometry: geometry) { content }
            .onGeometryChange(for: TodayPageGeometry.self) { proxy in
                TodayPageGeometry.read(proxy)
            } action: { geometry = $0 }
    }
}

private struct FoldAvoidingLayout: Layout {
    let geometry: TodayPageGeometry

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        guard let view = subviews.first else { return .zero }
        guard let width = proposal.width, width.isFinite else { return view.sizeThatFits(proposal) }
        let span = span(in: width, view: view, height: proposal.height)
        let size = view.sizeThatFits(.init(width: span.upperBound - span.lowerBound, height: proposal.height))
        return CGSize(width: width, height: size.height)
    }

    func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        guard let view = subviews.first else { return }
        // SwiftUI mirrors custom Layout placement and reserved-region frames together in RTL.
        let span = span(in: bounds.width, view: view, height: bounds.height)
        view.place(at: CGPoint(x: bounds.minX + (span.lowerBound + span.upperBound) / 2, y: bounds.midY), anchor: .center,
                   proposal: .init(width: span.upperBound - span.lowerBound, height: bounds.height))
    }

    private func span(in width: CGFloat, view: LayoutSubview, height: CGFloat?) -> ClosedRange<CGFloat> {
        let natural = min(width, view.sizeThatFits(.init(width: width, height: height)).width)
        return geometry.clearSide(in: width, content: (width - natural) / 2 ... (width + natural) / 2) ?? 0 ... width
    }
}

nonisolated struct TodayColumns: Equatable {
    let leadingWidth: CGFloat
    let trailingOrigin: CGFloat
    let trailingWidth: CGFloat

    func width(for column: Int) -> CGFloat {
        column == 0 ? leadingWidth : trailingWidth
    }

    func origin(for column: Int) -> CGFloat {
        column == 0 ? 0 : trailingOrigin
    }
}

struct TodayColumnsLayout: Layout {
    let minimumColumnWidth: CGFloat
    var geometry = TodayPageGeometry()

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let width = proposal.width ?? minimumColumnWidth
        return CGSize(width: width, height: frames(in: width, subviews: subviews).map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        for (view, frame) in zip(subviews, frames(in: bounds.width, subviews: subviews)) {
            // SwiftUI mirrors custom Layout placement and reserved-region frames together in RTL.
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                       anchor: .topLeading, proposal: ProposedViewSize(frame.size))
        }
    }

    private func frames(in width: CGFloat, subviews: Subviews) -> [CGRect] {
        let columns = geometry.columns(in: width, minimumWidth: minimumColumnWidth)
        var heights: [CGFloat] = [0, 0]
        return subviews.map { view in
            let column = columns == nil ? 0 : view[TodayColumnKey.self]
            let columnWidth = columns?.width(for: column) ?? width
            let size = view.sizeThatFits(.init(width: columnWidth, height: nil))
            let frame = CGRect(x: columns?.origin(for: column) ?? 0, y: heights[column],
                               width: columnWidth, height: size.height)
            heights[column] += size.height + 18
            return frame
        }
    }
}
