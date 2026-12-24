import AVFoundation
import Foundation
@testable import Muntathir
import Testing
import UserNotifications

struct PrayerAlertSoundTests {
    @MainActor @Test func overlappingAnnouncementsKeepBothReceiptsAndSendOnce() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        func row(_ id: String) -> Announcement {
            Announcement(id: id, revision: 1, method: .nakedEye, sourceID: CalendarSource.middleEast,
                         coverage: .init(countries: ["SA"], polygons: []), month: .init(year: 1448, month: 1),
                         start: .init(year: 2026, month: 6, day: 16))
        }
        var pending: CheckedContinuation<Void, Never>?
        var sent: [String] = []
        let service = NotificationService { request in
            sent.append(request.identifier)
            if sent.count == 1 {
                await withCheckedContinuation { pending = $0 }
            }
        }
        let first = Task { await service.announce([row("first")], enabled: true, sound: .silent, defaults: defaults) }
        while pending == nil {
            await Task.yield()
        }
        await service.announce([row("first"), row("second")], enabled: true, sound: .silent, defaults: defaults)
        pending?.resume()
        await first.value
        #expect(sent == ["announcement.first.1", "announcement.second.1"])
        #expect(Set(defaults.stringArray(forKey: "announcements.delivered") ?? []) == ["first.1", "second.1"])
    }

    @Test func roundTripsSharedNotificationSound() throws {
        var preferences = try JSONDecoder().decode(Preferences.self, from: Data(#"{"enabledPrayers":["fajr"]}"#.utf8))
        #expect(preferences.enabledPrayers == [.fajr])
        #expect(preferences.timeSensitiveNotifications)
        #expect(preferences.notificationSound == .chime)
        preferences.notificationSound = .bell
        preferences.timeSensitiveNotifications = false
        let saved = try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(preferences))
        #expect(saved == preferences)
        #expect(saved.notificationSound == .bell)
    }

    @MainActor @Test func combinedMaghribPreservesSoundAndListsTonightEvents() {
        var preferences = Preferences()
        preferences.notificationSound = .bell
        let events = ["A", "B"].map { IslamicEvent(id: $0, month: 1, day: 1, title: ["en": $0]) }
        let content = NotificationService.content(for: .maghrib, preferences: preferences, events: events)
        #expect(content.interruptionLevel == .timeSensitive)
        #expect(content.title == PrayerName.maghrib.title)
        let titles = "A · B"
        #expect(content.body == String(localized: "Tonight: \(titles)"))
        #expect(content.sound == PrayerAlertSound.bell.notificationSound)
    }

    @MainActor @Test func prayerContentUsesSelectedSoundAndInterruptionLevel() {
        var preferences = Preferences()
        preferences.notificationSound = .silent
        let silent = NotificationService.content(for: .fajr, preferences: preferences)
        #expect(silent.sound == nil)
        #expect(silent.interruptionLevel == .timeSensitive)
        #expect(silent.body == PrayerName.fajr.notificationBody)
        for time in PrayerName.allCases {
            let content = NotificationService.content(for: time, preferences: preferences)
            #expect(content.interruptionLevel == (time.isPrayer ? .timeSensitive : .active))
        }
        preferences.timeSensitiveNotifications = false
        let normal = NotificationService.content(for: .dhuhr, preferences: preferences)
        #expect(normal.sound == nil)
        preferences.notificationSound = .bell
        for prayer in PrayerName.allCases {
            #expect(NotificationService.content(for: prayer, preferences: preferences).sound == (prayer.isPrayer ? PrayerAlertSound.bell : .system).notificationSound)
        }
        #expect(normal.interruptionLevel == .active)
        #expect(normal.threadIdentifier != silent.threadIdentifier)
    }

    @MainActor @Test func previewDoesNotScheduleNotification() async throws {
        var scheduled: [UNNotificationRequest] = []
        let service = NotificationService { scheduled.append($0) }
        defer { service.stopPreview() }
        try await service.preview(sound: .bell)
        try await service.preview(sound: .silent)
        #expect(scheduled.isEmpty)
    }

    @Test func bundledSoundsAreNotificationCompatible() throws {
        for sound in PrayerAlertSound.allCases where sound.audioURL != nil {
            let file = try AVAudioFile(forReading: #require(sound.audioURL))
            #expect(file.length > 0)
            #expect(Double(file.length) / file.fileFormat.sampleRate < 30)
            #expect(file.fileFormat.settings[AVFormatIDKey] as? UInt32 == kAudioFormatLinearPCM)
        }
    }
}

extension PrayerAlertSoundTests {
    @Test func legacyAdhanStaysOnPrayersOnly() throws {
        var prefs = Preferences()
        prefs.notificationSound = .bell
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(prefs)) as? [String: Any])
        json.removeValue(forKey: "sunsetSound")
        json.removeValue(forKey: "otherTimesSound")
        json.removeValue(forKey: "calendarEventNotifications")
        let migrated = try JSONDecoder().decode(Preferences.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(migrated.notificationSound == .bell)
        #expect(migrated.sunsetSound == .system)
        #expect(migrated.otherTimesSound == .system)
        #expect(!migrated.calendarEventNotifications)
    }

    @MainActor @Test func calendarEventsAreAlwaysSilentAndNotTimeSensitive() {
        let content = NotificationService.content(for: nil, preferences: Preferences(), events: [.init(id: "test", month: 1, day: 1, title: ["en": "Event"])])
        #expect(content.sound == nil)
        #expect(content.interruptionLevel == .active)
        #expect(content.body == "Event")
    }
}
