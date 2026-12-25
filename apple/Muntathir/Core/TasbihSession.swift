import Foundation

struct TasbihSession: Equatable {
    private(set) var total = 0 { didSet { state = beadState(total: Int32(total)) } }

    private var state = beadState(total: 0)
    var phrase: String { state.phrase }
    var target: Int { Int(state.target) }
    var count: Int { Int(state.count) }
    var complete: Bool { state.complete }

    mutating func advance() {
        guard !complete else { return }
        total += 1
    }

    mutating func reset() {
        total = 0
    }

    static func pullProgress(_ translation: CGSize) -> Float {
        guard translation.height > 0, translation.height > abs(translation.width) else { return 0 }
        return Float(min(translation.height / 80, 1))
    }

    static func acceptsPull(_ translation: CGSize) -> Bool {
        translation.height > 40 && translation.height > abs(translation.width)
    }
}
