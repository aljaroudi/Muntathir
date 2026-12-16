import CoreLocation
import Foundation
import Observation
import WidgetKit

struct Preferences: Codable, Equatable, Sendable {
    var prayerMethod: PrayerMethod = .tehran
    var imsakMinutes = 10
    var enabledPrayers: Set<PrayerName> = [.fajr, .dhuhr, .maghrib]
    var showFeelsLikeTemperature = false
    var horizontalPrayerTimes = true
    var announcementNotifications = false
    var timeSensitiveNotifications = true
    var notificationSound: PrayerAlertSound = .chime
    var sunsetSound: PrayerAlertSound = .system
    var otherTimesSound: PrayerAlertSound = .system
    var calendarEventNotifications = false

    func sound(for time: PrayerName) -> PrayerAlertSound {
        time.isPrayer ? notificationSound : (time == .sunset ? sunsetSound : otherTimesSound)
    }

    var tabShortcuts: [AppTool] = [.calendar]
    var monthOffsets: [MonthOffset] = []
    var hiddenPrayers: Set<PrayerName> = []
    func isVisible(_ prayer: PrayerName) -> Bool {
        prayer.isVisible(hidden: hiddenPrayers)
    }

    enum CodingKeys: String, CodingKey {
        case timeSensitiveNotifications, notificationSound, sunsetSound, otherTimesSound, calendarEventNotifications
        case showFeelsLikeTemperature, horizontalPrayerTimes, prayerMethod, imsakMinutes, enabledPrayers, announcementNotifications, tabShortcuts, monthOffsets, hiddenPrayers
    }

    init() {}
    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        showFeelsLikeTemperature = try c.decodeIfPresent(Bool.self, forKey: .showFeelsLikeTemperature) ?? false
        horizontalPrayerTimes = try c.decodeIfPresent(Bool.self, forKey: .horizontalPrayerTimes) ?? true
        prayerMethod = try c.decodeIfPresent(PrayerMethod.self, forKey: .prayerMethod) ?? .tehran
        imsakMinutes = try min(120, max(0, c.decodeIfPresent(Int.self, forKey: .imsakMinutes) ?? 10))
        enabledPrayers = try c.decodeIfPresent(Set<PrayerName>.self, forKey: .enabledPrayers) ?? [.fajr, .dhuhr, .maghrib]
        announcementNotifications = try c.decodeIfPresent(Bool.self, forKey: .announcementNotifications) ?? false
        timeSensitiveNotifications = try c.decodeIfPresent(Bool.self, forKey: .timeSensitiveNotifications) ?? true
        notificationSound = try c.decodeIfPresent(PrayerAlertSound.self, forKey: .notificationSound) ?? .chime
        sunsetSound = try c.decodeIfPresent(PrayerAlertSound.self, forKey: .sunsetSound) ?? .system
        otherTimesSound = try c.decodeIfPresent(PrayerAlertSound.self, forKey: .otherTimesSound) ?? .system
        calendarEventNotifications = try c.decodeIfPresent(Bool.self, forKey: .calendarEventNotifications) ?? false
        let shortcuts = try c.decodeIfPresent([String].self, forKey: .tabShortcuts) ?? [AppTool.calendar.rawValue]
        tabShortcuts = AppTool.normalized(shortcuts)
        // Absolute month-start overrides cannot be migrated to source-relative offsets.
        monthOffsets = try c.decodeIfPresent([MonthOffset].self, forKey: .monthOffsets) ?? []
        hiddenPrayers = try c.decodeIfPresent(Set<PrayerName>.self, forKey: .hiddenPrayers) ?? []
    }

    var isValid: Bool {
        monthOffsets.allSatisfy { $0.month.isValid && (-2 ... 2).contains($0.days) }
            && Set(monthOffsets.map(\.month)).count == monthOffsets.count
    }
}

@MainActor @Observable final class AppModel {
    private(set) var onboardingCompleted: Bool
    private(set) var onboardingStep: Int
    private(set) var preferences: Preferences
    private(set) var confirmations: [Announcement] = []
    private(set) var location: SavedLocation?
    var error: String?
    /// Observances only: the daily verse is read where it's shown, off the main actor, rather than at launch.
    let content = ContentLibrary(events: ContentLibrary.loadEvents())
    let locationService = LocationService()
    var automaticallyUpdateLocation: Bool {
        didSet { defaults.set(automaticallyUpdateLocation, forKey: "automaticallyUpdateLocation") }
    }

    let notifications = NotificationService()
    private let feedClient: FeedClient?
    private let defaults: UserDefaults
    private let cloud: NSUbiquitousKeyValueStore?
    private var observer: NSObjectProtocol?
    private var readingSync: ReadingPreferencesSync?
    private var notificationTask: Task<Void, Never>?
    private var calendarRevision = 0
    private let key = "preferences.v1"

    var zone: TimeZone {
        location?.timeZone ?? .current
    }

    /// Built again only when its inputs change: screens read it in every row, and building it walks months
    /// from each correction. Reading the inputs here still makes callers update when they change.
    var engine: CalendarEngine {
        let inputs = EngineInputs(zone: zone, offsets: preferences.monthOffsets, confirmed: confirmations.map(\.correction))
        if let cached = engineCache, cached.inputs == inputs {
            return cached.engine
        }
        let engine = (try? CalendarEngine(timeZone: inputs.zone, offsets: inputs.offsets, confirmed: inputs.confirmed))
            ?? (try! CalendarEngine(timeZone: inputs.zone))
        engineCache = (inputs, engine)
        return engine
    }

    private struct EngineInputs: Equatable {
        let zone: TimeZone
        let offsets: [MonthOffset]
        let confirmed: [MonthCorrection]
    }

    /// Ignored by observation: filling the cache while a view reads the engine must not invalidate that view.
    @ObservationIgnored private var engineCache: (inputs: EngineInputs, engine: CalendarEngine)?

    init(defaults: UserDefaults = .standard, cloud: NSUbiquitousKeyValueStore? = .default, feedClient: FeedClient? = nil) {
        automaticallyUpdateLocation = defaults.object(forKey: "automaticallyUpdateLocation") as? Bool ?? true
        self.defaults = defaults; self.cloud = cloud
        onboardingCompleted = defaults.bool(forKey: "onboardingCompleted")
        onboardingStep = min(Self.lastOnboardingStep, max(0, defaults.integer(forKey: "onboardingStep")))
        self.feedClient = feedClient
        let decoded = defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(Preferences.self, from: $0) }
        preferences = decoded?.isValid == true ? decoded! : Preferences()
        location = defaults.data(forKey: "deviceLocation.v1")
            .flatMap { try? JSONDecoder().decode(SavedLocation.self, from: $0) }
            .flatMap { $0.isValid ? $0 : nil }
        locationService.onFix = { [weak self] fix, automatic in
            self?.applyLive(fix, automatic: automatic)
        }
        if let feed = feedClient?.cachedFeed(), let location,
           let matching = try? feed.matching(location: location, sourceID: CalendarSource.middleEast),
           (try? CalendarEngine(timeZone: zone, offsets: preferences.monthOffsets, confirmed: matching.map(\.correction))) != nil
        {
            confirmations = matching
        }
        if let cloud {
            observer = NotificationCenter.default.addObserver(forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: cloud, queue: .main) { [weak self] notification in
                if let keys = notification.userInfo?[NSUbiquitousKeyValueStoreChangedKeysKey] as? [String], !keys.contains("preferences.v1") {
                    return
                }
                Task { @MainActor [weak self] in self?.receiveCloud() }
            }
            cloud.synchronize()
            if cloud.data(forKey: key) == nil, let decoded, decoded.isValid, let data = try? JSONEncoder().encode(decoded) {
                cloud.set(data, forKey: key)
            }
            receiveCloud()
            if let translationDefaults = QuranTranslationPreferences.defaults {
                readingSync = ReadingPreferencesSync(defaults: defaults, translationDefaults: translationDefaults, cloud: cloud) {
                    QuranTranslationStore.shared.select($0)
                }
            }
        }
    }

    func moveOnboarding(by offset: Int) {
        onboardingStep = min(Self.lastOnboardingStep, max(0, onboardingStep + offset))
        defaults.set(onboardingStep, forKey: "onboardingStep")
    }

    /// Welcome, then prayer reminders; the location is asked for on Today.
    static let lastOnboardingStep = 1

    func completeOnboarding() {
        defaults.set(true, forKey: "onboardingCompleted")
        onboardingCompleted = true
        onboardingStep = 0
        defaults.removeObject(forKey: "onboardingStep")
        reschedule()
    }

    private func receiveCloud() {
        guard let data = cloud?.data(forKey: key) else { return }
        receiveSyncedPreferences(data)
    }

    func receiveSyncedPreferences(_ data: Data) {
        guard let incoming = try? JSONDecoder().decode(Preferences.self, from: data), incoming.isValid else { return }
        guard (try? CalendarEngine(timeZone: location?.timeZone ?? .current,
                                   offsets: incoming.monthOffsets, confirmed: confirmations.map(\.correction))) != nil else { return }
        calendarRevision += 1
        preferences = incoming
        if let normalized = try? JSONEncoder().encode(incoming) {
            defaults.set(normalized, forKey: key)
        }
        reschedule()
    }

    @discardableResult
    func update(_ change: (inout Preferences) -> Void) -> Bool {
        var updated = preferences; change(&updated)
        updated.tabShortcuts = AppTool.normalized(updated.tabShortcuts.map(\.rawValue))
        guard updated.isValid, let data = try? JSONEncoder().encode(updated) else { error = String(localized: "Invalid preferences."); return false }
        do {
            _ = try CalendarEngine(timeZone: location?.timeZone ?? .current,
                                   offsets: updated.monthOffsets, confirmed: confirmations.map(\.correction))
        } catch { self.error = error.localizedDescription; return false }
        calendarRevision += 1
        preferences = updated; defaults.set(data, forKey: key); cloud?.set(data, forKey: key)
        reschedule()
        return true
    }

    func applyLive(_ location: SavedLocation, automatic: Bool = false) {
        guard location.isValid else { return }
        if automatic {
            guard automaticallyUpdateLocation else { return }
            if let previous = self.location, previous.timeZoneID == location.timeZoneID {
                let from = CLLocation(latitude: previous.latitude, longitude: previous.longitude)
                let to = CLLocation(latitude: location.latitude, longitude: location.longitude)
                guard from.distance(from: to) > 5000 else { return }
            }
        }
        guard let data = try? JSONEncoder().encode(location) else { return }
        let matching = (try? feedClient?.cachedFeed()?.matching(location: location, sourceID: CalendarSource.middleEast)) ?? []
        do { _ = try CalendarEngine(timeZone: location.timeZone, offsets: preferences.monthOffsets, confirmed: matching.map(\.correction)) }
        catch { self.error = error.localizedDescription; return }
        calendarRevision += 1
        confirmations = matching
        self.location = location
        defaults.set(data, forKey: "deviceLocation.v1")
        reschedule()
    }

    func correct(month: HijriMonth, offset: Int) throws {
        let rows = preferences.monthOffsets.filter { $0.month != month }
            + (offset == 0 ? [] : [MonthOffset(month: month, days: offset)])
        _ = try CalendarEngine(timeZone: zone, offsets: rows, confirmed: confirmations.map(\.correction))
        update { $0.monthOffsets = rows }
    }

    func receive(_ feed: CorrectionsFeed) async throws {
        guard let location else { return }
        let matching = try feed.matching(location: location, sourceID: CalendarSource.middleEast)
        _ = try CalendarEngine(timeZone: zone, offsets: preferences.monthOffsets, confirmed: matching.map(\.correction))
        confirmations = matching
        reschedule()
        let currentMonth = engine.resolve(Date()).month
        let relevant = matching.filter { $0.month >= currentMonth && $0.month <= currentMonth.advanced(1) }
        await notifications.announce(relevant, enabled: preferences.announcementNotifications, sound: .system)
    }

    @discardableResult func refreshInBackground() async -> Bool {
        var succeeded = true
        let revision = calendarRevision
        if let feedClient, let requestedLocation = location {
            do {
                let feed = try await feedClient.refresh()
                try Task.checkCancellation()
                // A response for old preferences or location must not update the current calendar.
                guard calendarRevision == revision, location == requestedLocation else { return false }
                try await receive(feed)
            } catch {
                succeeded = false
            }
        }
        guard !Task.isCancelled else { return false }
        reschedule()
        let work = notificationTask
        await withTaskCancellationHandler {
            await work?.value
        } onCancel: {
            work?.cancel()
        }
        return succeeded && !Task.isCancelled
    }

    private func syncWidgets() {
        guard !ProcessInfo.processInfo.arguments.contains("--ui-testing") else { return }
        let prayers = WidgetPrayerSettings(location: location, method: preferences.prayerMethod,
                                           hiddenPrayers: preferences.hiddenPrayers, imsakMinutes: preferences.imsakMinutes)
        let manual = engine.corrections.values.filter { $0.provenance == .manual }.sorted { $0.month < $1.month }
        let calendar = WidgetCalendarSettings(timeZoneID: location?.timeZoneID,
                                              showFeelsLikeTemperature: preferences.showFeelsLikeTemperature,
                                              manual: manual, confirmed: confirmations.map(\.correction))
        let prayersChanged = WidgetPrayerStore.write(prayers)
        let calendarChanged = calendar.write()
        #if canImport(WatchConnectivity)
            WatchConnectivityService.shared.send(.init(prayers: prayers, calendar: calendar))
        #endif
        if prayersChanged || calendarChanged {
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    func reschedule() {
        syncWidgets()
        BackgroundRefresh.schedule()
        let previous = notificationTask
        previous?.cancel()
        let prefs = preferences, location = location, engine = engine, events = content.events
        notificationTask = Task {
            await previous?.value
            guard !Task.isCancelled else { return }
            await notifications.rebuild(preferences: prefs, location: location, engine: engine, events: events)
        }
    }

    func setPrayer(_ prayer: PrayerName, enabled: Bool) async {
        if enabled, await !(notifications.authorize()) {
            error = String(localized: "Notifications are disabled. Enable them in system Settings."); return
        }
        update {
            if enabled {
                $0.enabledPrayers.insert(prayer)
            } else {
                $0.enabledPrayers.remove(prayer)
            }
        }
    }
}
