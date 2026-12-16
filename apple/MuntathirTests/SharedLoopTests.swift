@testable import Muntathir
import Testing

@MainActor struct SharedLoopTests {
    @MainActor final class Loop {
        var starts = 0
        var running = false

        func run() async {
            starts += 1
            running = true
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(5))
            }
            running = false
        }
    }

    struct TimedOut: Error {}

    private func until(_ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !condition() {
            guard ContinuousClock.now < deadline else { throw TimedOut() }
            try await Task.sleep(for: .milliseconds(5))
        }
    }

    @Test func oneLoopServesEveryCallerUntilTheLastLeaves() async throws {
        let shared = SharedLoop()
        let loop = Loop()
        let first = Task { await shared.join { await loop.run() } }
        let second = Task { await shared.join { await loop.run() } }
        try await until { loop.running }
        try await Task.sleep(for: .milliseconds(50))
        #expect(loop.starts == 1)

        first.cancel()
        await first.value
        try await Task.sleep(for: .milliseconds(20))
        #expect(loop.running)

        second.cancel()
        await second.value
        try await until { !loop.running }

        let third = Task { await shared.join { await loop.run() } }
        try await until { loop.running }
        #expect(loop.starts == 2)
        third.cancel()
        await third.value
        try await until { !loop.running }
    }
}
