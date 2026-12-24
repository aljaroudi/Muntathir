import SwiftUI
import WeatherKit

enum MourningTheme {
    case none, muharram, ashura, imamAli

    static func resolve(month: Int, day: Int) -> Self {
        switch (month, day) {
        case (1, 10): .ashura
        case (1, 1 ... 13): .muharram
        case (9, 19 ... 21): .imamAli
        default: .none
        }
    }

    var grayscale: Double { self == .muharram || self == .ashura ? 1 : 0 }
}

extension WeatherReading {
    func rainStrength(at now: Date) -> Double {
        guard isCurrent(at: now) else { return 0 }
        let style = WeatherSceneStyle(weatherCondition)
        guard style == .rain || style == .storm else { return 0 }
        if let rate = precipitationMillimetersPerHour {
            // Compress the range so drizzle is visible and cloudbursts have a bounded cost.
            return min(1, sqrt(max(0, rate) / 20))
        }
        switch weatherCondition {
        case .drizzle, .freezingDrizzle: return 0.12
        case .heavyRain: return 0.9
        default: return style == .rain ? 0.45 : 0
        }
    }
}

extension View {
    func mourningCard(_ theme: MourningTheme) -> some View {
        grayscale(theme.grayscale)
            .overlay(alignment: .bottom) {
                if theme == .ashura {
                    TodayEffect(kind: .card).frame(height: 18).offset(y: 16)
                }
            }
    }
}

struct TodayEffect: View {
    enum Kind { case rain, blood, card, moon }
    let kind: Kind
    var strength = 1.0
    var previewTime: Double?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scene
    @State private var start = Date.now

    var body: some View {
        let paused = reduceMotion || scene != .active || previewTime != nil
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: paused)) { tick in
            let time = previewTime ?? (reduceMotion ? 3 : max(0, tick.date.timeIntervalSince(start)))
            EffectFrame(kind: kind, time: time, strength: strength)
                .animation(reduceMotion ? nil : .easeInOut(duration: 1), value: strength)
        }
        .onAppear { start = .now }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct EffectFrame: View, Animatable {
    let kind: TodayEffect.Kind
    let time: Double
    var strength: Double
    var animatableData: Double {
        get { strength }
        set { strength = newValue }
    }

    private let crimson = Color(red: 0.61, green: 0.06, blue: 0.15)

    var body: some View {
        Canvas { context, size in
            switch kind {
            case .rain, .blood:
                rain(&context, size)
            case .card:
                drip(&context, x: size.width * 0.24, y: 1, elapsed: time, distance: 6)
                drip(&context, x: size.width * 0.82, y: 1, elapsed: time * 0.83 + 1.5, distance: 6)
            case .moon:
                let d = size.width
                var crack = Path()
                crack.move(to: CGPoint(x: d * 0.59, y: d * 0.02))
                for (x, y) in [(0.54, 0.19), (0.55, 0.24), (0.47, 0.39), (0.49, 0.46),
                               (0.43, 0.54), (0.46, 0.69), (0.44, 0.74), (0.45, 0.99)]
                {
                    crack.addLine(to: CGPoint(x: d * x, y: d * y))
                }
                let crackDuration = 1.1
                let seepDuration = 0.7
                let seepTime = time - crackDuration
                let seam = crack.trimmedPath(from: 0, to: min(1, time / crackDuration))
                context.stroke(seam.offsetBy(dx: 0.55, dy: 0), with: .color(.white.opacity(0.28)), lineWidth: 0.35)
                context.stroke(seam, with: .color(.black.opacity(0.52)), lineWidth: 0.82)
                if seepTime >= 0 {
                    let wet = crack.trimmedPath(from: 0.54, to: min(1, 0.54 + seepTime / seepDuration * 0.46))
                    context.stroke(wet, with: .color(crimson.opacity(0.68)), lineWidth: 0.88)
                }
                if seepTime >= seepDuration {
                    drip(&context, x: d * 0.45, y: d * 0.99, elapsed: seepTime - seepDuration, distance: 30, fillTime: 2.8)
                }
            }
        }
    }

    private func drip(_ context: inout GraphicsContext, x: Double, y: Double, elapsed: Double, distance: Double, fillTime: Double = 4.6) {
        // A bead collects at the rim, pinches off, then accelerates under gravity.
        let phase = elapsed.truncatingRemainder(dividingBy: fillTime + 1)
        let growth = min(1, phase / fillTime)
        let fall = max(0, phase - fillTime)
        let radius = 0.45 + 1.16 * sqrt(growth)
        let tip = CGPoint(x: x, y: y + growth * growth * 5 + fall * fall * distance)
        let pigment = crimson.opacity(0.78)
        var neck = Path()
        neck.move(to: CGPoint(x: x, y: y))
        neck.addLine(to: CGPoint(x: x, y: y + growth * growth * 5 * max(0, 1 - fall * 6)))
        context.stroke(neck, with: .color(pigment), lineWidth: 1.15 - 0.69 * pow(growth, 6))
        let bead = Path(ellipseIn: CGRect(x: x - radius, y: tip.y - radius, width: radius * 2, height: radius * 2.15))
        var liquid = context
        liquid.opacity *= 1 - fall * fall
        liquid.fill(bead, with: .radialGradient(
            Gradient(colors: [Color(red: 0.92, green: 0.53, blue: 0.49), crimson, Color(red: 0.27, green: 0.02, blue: 0.05)]),
            center: CGPoint(x: x - radius * 0.36, y: tip.y - radius * 0.4), startRadius: 0, endRadius: radius * 1.22
        ))
    }

    private func rain(_ context: inout GraphicsContext, _ size: CGSize) {
        guard size.height > 0 else { return }
        let blood = kind == .blood
        let count = min(240, size.width * (blood ? 0.125 : 0.04 + strength * 0.36))
        for i in 0 ..< Int(count.rounded(.up)) {
            // Terminal speed in points/s. Heavier showers add drops without speeding up existing ones.
            let depth = Double((i * i * 37 + i * 17 + 53) % 251) / 251
            let speed = blood ? 36 + depth * 66 : 78 + depth * 112
            let seed = Double((i * i * 83 + i * 131 + 47) % 257) / 257
            let y = (seed + time * speed / size.height).truncatingRemainder(dividingBy: 1)
            let drift = blood ? 0.035 : 0.11
            let x = (Double(i) * 0.618034).truncatingRemainder(dividingBy: 1) * size.width
            let tip = CGPoint(x: x + (0.5 - y) * size.height * drift, y: y * size.height)
            let length = speed * 0.046
            let tail = CGPoint(x: tip.x + length * drift, y: tip.y - length)
            let alpha = min(1, (1 - y) * 5, count - Double(i))
            let tint = blood ? crimson.opacity(0.15 + depth * 0.28) : Color.white.opacity(0.1 + depth * 0.21)
            var streak = Path()
            streak.move(to: tail)
            streak.addLine(to: tip)
            context.stroke(streak, with: .linearGradient(Gradient(colors: [tint.opacity(0), tint.opacity(alpha)]),
                                                         startPoint: tail, endPoint: tip),
                           style: StrokeStyle(lineWidth: blood ? 0.85 + depth : 0.55 + depth * 0.55, lineCap: .round))
            if blood {
                let r = 0.52 + depth * 0.64
                context.fill(Path(ellipseIn: CGRect(x: tip.x - r, y: tip.y, width: 2 * r, height: 2 * r)), with: .color(tint.opacity(alpha)))
            }
        }
    }
}
