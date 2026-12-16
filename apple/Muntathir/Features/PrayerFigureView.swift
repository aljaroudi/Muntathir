import RealityKit
import SwiftUI

struct PrayerFigureView: View {
    let url: URL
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
            LegacyPrayerFigure(url: url, time: time)
        }
    }
}

private struct LegacyPrayerFigure: View {
    let url: URL
    let time: Double
    @State private var controller: AnimationPlaybackController?
    @State private var failed = false
    @State private var yaw = 0.55
    @State private var zoom = 1.0
    @GestureState private var drag = 0.0
    @GestureState private var pinch = 1.0
    @State private var camera = PerspectiveCamera()

    var body: some View {
        RealityView { content in
            content.camera = .virtual
            content.add(camera)
            let light = DirectionalLight()
            light.light.intensity = 2000
            light.look(at: .zero, from: [-2, 4, 4], relativeTo: nil)
            content.add(light)
            do {
                let figure = try await Entity(contentsOf: url)
                content.add(figure)
                guard let owner = animatedEntity(figure), let clip = owner.availableAnimations.first else {
                    failed = true
                    return
                }
                let playback = owner.playAnimation(clip)
                playback.speed = 0
                controller = playback
            } catch {
                failed = true
            }
        } update: { _ in
            controller?.time = time
            let angle = Float(yaw + drag)
            let distance = Float(2.9 / min(3.5, max(0.75, zoom * pinch)))
            camera.camera.fieldOfViewInDegrees = 42
            camera.look(at: [0, 0.85, 0.2], from: [sin(angle) * distance, 0.85 + distance * 0.14, 0.2 + cos(angle) * distance], relativeTo: nil)
        }
        .contentShape(Rectangle())
        .gesture(DragGesture().updating($drag) { value, state, _ in
            state = -value.translation.width / 140
        }.onEnded { yaw -= $0.translation.width / 140 })
        .simultaneousGesture(MagnifyGesture().updating($pinch) { value, state, _ in
            state = value.magnification
        }.onEnded { zoom = min(3.5, max(0.75, zoom * $0.magnification)) })
        .overlay {
            if failed {
                ContentUnavailableView("Model unavailable", systemImage: "figure.stand")
            } else if controller == nil {
                ProgressView()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(failed ? Text("Model unavailable") : Text("Prayer posture"))
        .accessibilityIdentifier(controller == nil ? "prayer-figure-loading" : "prayer-figure-ready")
    }

    private func animatedEntity(_ entity: Entity) -> Entity? {
        for child in entity.children {
            if let owner = animatedEntity(child) {
                return owner
            }
        }
        return entity.availableAnimations.isEmpty ? nil : entity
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
