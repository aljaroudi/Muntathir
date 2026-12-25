import Foundation

struct RakaatDetector: Sendable {
    let target: Int
    private var state = DetectorState(count: 0, baseline: nil, covered: false, transition: nil, last: nil, samples: [])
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
        state = sampleLight(state: state, light: light, time: time, fastCalibration: true)
    }
}
