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
    enum Kind { case rain, blood, sun, card, moon }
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
            case .sun:
                drip(&context, x: size.width / 2, y: size.width - 1, elapsed: time, distance: 28)
            case .moon:
                let d = size.width
                var crack = Path()
                crack.move(to: CGPoint(x: d * 0.59, y: d * 0.02))
                for (x, y) in [(0.42, 0.28), (0.56, 0.37), (0.37, 0.59), (0.54, 0.64), (0.45, 0.99)] {
                    crack.addLine(to: CGPoint(x: d * x, y: d * y))
                }
                context.stroke(crack.trimmedPath(from: 0, to: min(1, time / 1.4)), with: .color(.black), lineWidth: 2.4)
                if time >= 1.4 {
                    context.stroke(crack, with: .color(crimson.opacity(min(1, (time - 1.4) * 2))), lineWidth: 1.4)
                    drip(&context, x: d * 0.45, y: d * 0.99, elapsed: time - 1.4, distance: 30)
                }
            }
        }
    }

    private func drip(_ context: inout GraphicsContext, x: Double, y: Double, elapsed: Double, distance: Double) {
        let flow = elapsed + 0.48 * sin(elapsed * 1.1 + x * 0.04)
        let phase = max(0, flow).truncatingRemainder(dividingBy: 3.7) / 3.7
        let fall = max(0, (phase - 0.72) / 0.28)
        let tip = CGPoint(x: x, y: y + phase * 8 + fall * fall * distance)
        let base = CGPoint(x: x, y: fall == 0 ? y : tip.y - 4)
        drop(&context, from: base, to: tip, tint: crimson.opacity(1 - fall * fall), width: 2, radius: 1.3 + phase * 1.4)
    }

    private func rain(_ context: inout GraphicsContext, _ size: CGSize) {
        let blood = kind == .blood
        let count = min(240, size.width * (blood ? 0.125 : 0.04 + strength * 0.36))
        for i in 0 ..< Int(count.rounded(.up)) {
            // Stable seeds keep drops on their paths as the reading changes.
            let depth = Double((i * i * 37 + i * 17 + 53) % 251) / 251
            let x = (Double(i) * 0.618034).truncatingRemainder(dividingBy: 1) * size.width
            let speed = blood ? 0.32 + depth * 0.45 : 0.65 + depth * 0.7 + Double(i) / size.width * 3
            let y = (Double((i * i * 83 + i * 131 + 47) % 257) / 257 + time * speed).truncatingRemainder(dividingBy: 1)
            let alpha = min(1, (1 - y) * 5, count - Double(i))
            let tint = blood ? crimson.opacity(0.45 + depth * 0.5) : Color.white.opacity(0.18 + depth * 0.38)
            let length = blood ? 3 + depth * 7 : 3 + strength * 10 + depth * 4
            let tip = CGPoint(x: x, y: y * size.height)
            drop(&context, from: CGPoint(x: x + (blood ? 0 : length * 0.15), y: tip.y - length),
                 to: tip, tint: tint.opacity(alpha), width: blood ? 1 + depth : 0.6 + depth * 0.7,
                 radius: blood ? 0.8 + depth : 0)
        }
    }

    private func drop(_ context: inout GraphicsContext, from: CGPoint, to: CGPoint, tint: Color, width: Double, radius: Double) {
        var line = Path()
        line.move(to: from)
        line.addLine(to: to)
        context.stroke(line, with: .color(tint), style: StrokeStyle(lineWidth: width, lineCap: .round))
        if radius > 0 {
            let rect = CGRect(x: to.x - radius, y: to.y - radius, width: radius * 2, height: radius * 2)
            context.fill(Path(ellipseIn: rect), with: .color(tint))
        }
    }
}
