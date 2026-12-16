import Foundation
import Observation
import OSLog
import WidgetKit

@MainActor @Observable final class CurrentWeatherStore {
    private(set) var reading: WeatherReading?
    private(set) var isLoading = false
    private(set) var failed = false
    private var location: SavedLocation?
    private var fetchedAt: Date?
    private var attemptedAt: Date?
    private var requestID = UUID()
    private var task: Task<Void, Never>?
    private let cached: (SavedLocation, Date) -> WeatherReading?
    private let publish: (WeatherReading, SavedLocation) -> Void
    private let fetch: (SavedLocation) async throws -> WeatherReading

    init(cached: @escaping (SavedLocation, Date) -> WeatherReading? = { SharedWeatherStore.read(for: $0, at: $1) }, publish: @escaping (WeatherReading, SavedLocation) -> Void = { reading, location in
        SharedWeatherStore.write(reading, for: location)
        SharedWeatherStore.reloadWidgets()
    }, fetch: @escaping (SavedLocation) async throws -> WeatherReading = { location in
        guard let reading = await SharedWeatherStore.refresh(for: location, backoff: false) else { throw URLError(.cannotLoadFromNetwork) }
        return reading
    }) {
        self.cached = cached
        self.fetch = fetch
        self.publish = publish
    }

    func refresh(location newLocation: SavedLocation?, now: Date = .now, force: Bool = false) async {
        guard !Task.isCancelled else { return }
        if location != newLocation {
            task?.cancel()
            requestID = UUID()
            location = newLocation
            reading = newLocation.flatMap { cached($0, now) }
            fetchedAt = reading?.date
            attemptedAt = nil
            isLoading = false
            failed = false
        }
        guard let newLocation else { reading = nil; return }
        // A replacement view task can start before the cancelled fetch unwinds.
        if isLoading, task?.isCancelled == true {
            requestID = UUID()
            attemptedAt = nil
            isLoading = false
        }
        guard !isLoading, force || fetchedAt == nil || now.timeIntervalSince(fetchedAt!) >= 900 else { return }
        guard force || attemptedAt == nil || now.timeIntervalSince(attemptedAt!) >= 300 else { return }
        attemptedAt = now
        let id = UUID()
        requestID = id
        isLoading = true
        failed = false
        let work = Task { [weak self, fetch] in
            do {
                let result = try await fetch(newLocation)
                guard let self, requestID == id, !Task.isCancelled else { return }
                reading = result
                publish(result, newLocation)
                fetchedAt = now
                isLoading = false
            } catch {
                guard let self, requestID == id, !Task.isCancelled else { return }
                let failure = error as NSError
                Logger(subsystem: "com.aljaroudi.Muntathir", category: "CalendarWeather")
                    .error("App weather refresh failed: \(failure.domain, privacy: .public) (\(failure.code))")
                failed = true
                isLoading = false
            }
        }
        task = work
        await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
        if requestID == id {
            if work.isCancelled, isLoading {
                attemptedAt = nil
            }
            isLoading = false
        }
    }
}

extension SharedWeatherStore {
    static func reloadWidgets() {
        WidgetCenter.shared.reloadTimelines(ofKind: "WeatherDate")
        WidgetCenter.shared.reloadTimelines(ofKind: "CalendarWeather")
    }

    /// Keeps the weather widgets current while the app runs in the background.
    @MainActor static func refreshInBackground(for location: SavedLocation?) async {
        guard let location, await refresh(for: location, backoff: false) != nil else { return }
        reloadWidgets()
    }
}
