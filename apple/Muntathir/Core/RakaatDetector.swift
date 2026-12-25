import Foundation

struct RakaatDetector: ~Copyable, Sendable {
    let target: Int
    private let detector = LightDetector(fastCalibration: true)
    private var state = LightReading(count: 0, baseline: nil)
    var sujoodCount: Int { Int(state.count) }
    var baseline: Double? { state.baseline }

    var rakaat: Int {
        sujoodCount / 2
    }

    var complete: Bool {
        sujoodCount >= target * 2
    }

    init(target: Int) {
        precondition((2 ... 4).contains(target))
        self.target = target
    }

    mutating func sample(_ light: Double, at time: Double) {
        guard !complete else { return }
        state = detector.sample(light: light, time: time)
    }
}
