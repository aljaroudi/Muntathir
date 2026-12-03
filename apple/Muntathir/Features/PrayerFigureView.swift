import RealityKit
import SwiftUI

struct PrayerFigureView: View {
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
