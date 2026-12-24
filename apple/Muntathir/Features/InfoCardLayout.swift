import SwiftUI

/// Keep compact cards square, but grow for translated text and weather error details.
struct InfoCardLayout: Layout {
    let square: Bool
    /// Caps the square on short screens, such as iPhone landscape, so one card doesn't fill the height.
    var maximumSquareHeight: CGFloat = .infinity

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let width = proposal.width ?? 160
        let content = subviews.first?.sizeThatFits(.init(width: width, height: nil)) ?? .zero
        return CGSize(width: width, height: max(square ? min(width, maximumSquareHeight) : 0, content.height))
    }

    func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        subviews.first?.place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading,
                              proposal: .init(width: bounds.width, height: nil))
    }
}
