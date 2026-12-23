import SwiftUI

struct PrayerFigureView: View {
    let time: Double
    /// The bundled illustration follows the lesson clock, including recitation holds.
    private static let postures = Bundle.main.url(forResource: "PrayerPostures", withExtension: "pdf")
        .flatMap { CGPDFDocument($0 as CFURL) }
    @State private var zoom = 1.0
    @GestureState private var pinch = 1.0

    var body: some View {
        if let document = Self.postures, document.numberOfPages > 0,
           let page = document.page(at: min(document.numberOfPages, max(1, Int((time * 24).rounded()) + 1)))
        {
            GuideFrame(page: page, zoom: min(3.5, max(1, zoom * pinch)))
                .contentShape(Rectangle())
                .gesture(MagnifyGesture().updating($pinch) { value, state, _ in
                    state = value.magnification
                }.onEnded { zoom = min(3.5, max(1, zoom * $0.magnification)) })
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Prayer posture"))
                .accessibilityIdentifier("prayer-figure-ready")
        } else {
            ContentUnavailableView("Model unavailable", systemImage: "figure.stand")
        }
    }
}

struct GuideFrame: View {
    let page: CGPDFPage
    var zoom = 1.0

    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height) * zoom
            let rect = CGRect(x: (size.width - side) / 2, y: (size.height - side) / 2, width: side, height: side)
            context.withCGContext { cg in
                cg.translateBy(x: 0, y: size.height)
                cg.scaleBy(x: 1, y: -1)
                cg.concatenate(page.getDrawingTransform(.mediaBox, rect: rect, rotate: 0, preserveAspectRatio: true))
                cg.drawPDFPage(page)
            }
        }
    }
}

/// Replay only the illustrated movement. Reversing it would teach the
/// wrong direction for a wash or wipe.
struct GuideLoop<Content: View>: View {
    let duration: Double
    let stillTime: Double
    @ViewBuilder let content: (Double) -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @State private var start = Date.now

    static func position(elapsed: Double, duration: Double) -> Double {
        let cycle = max(0, elapsed).truncatingRemainder(dividingBy: duration + 0.6)
        return min(duration, cycle)
    }

    var body: some View {
        if reduceMotion || duration <= 0 {
            content(stillTime)
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 24, paused: phase != .active)) { timeline in
                content(Self.position(elapsed: timeline.date.timeIntervalSince(start), duration: duration))
            }
        }
    }
}
