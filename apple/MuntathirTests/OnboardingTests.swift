import Foundation
@testable import Muntathir
import Testing

struct OnboardingTests {
    @MainActor @Test func completionNeedsNoLocationAndSurvivesRelaunch() throws {
        let suite = "OnboardingTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = AppModel(defaults: defaults, cloud: nil)
        #expect(model.onboardingCompleted == false)
        #expect(model.preferences.prayerMethod == .tehran)
        #expect(model.preferences.enabledPrayers == [.fajr, .dhuhr, .maghrib])

        model.completeOnboarding()
        #expect(model.location == nil)
        #expect(defaults.bool(forKey: "onboardingCompleted"))
        let relaunched = AppModel(defaults: defaults, cloud: nil)
        #expect(relaunched.onboardingCompleted)
        #expect(relaunched.preferences.prayerMethod == .tehran)
        let encoded = try JSONEncoder().encode(relaunched.preferences)
        #expect(String(decoding: encoded, as: UTF8.self).contains("onboardingCompleted") == false)
    }

    @MainActor @Test func stepPersistsAcrossRelaunchAndCompletionClearsIt() throws {
        let suite = "OnboardingStepTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = AppModel(defaults: defaults, cloud: nil)
        model.moveOnboarding(by: 1)
        #expect(AppModel(defaults: defaults, cloud: nil).onboardingStep == 1)
        model.moveOnboarding(by: -10)
        #expect(model.onboardingStep == 0)
        model.moveOnboarding(by: 100)
        #expect(model.onboardingStep == 1)
        model.completeOnboarding()
        #expect(defaults.object(forKey: "onboardingStep") == nil)
        #expect(AppModel(defaults: defaults, cloud: nil).onboardingStep == 0)
    }

    /// A step saved by an older build with more steps resumes on the last one.
    @MainActor @Test func legacyStepIsClamped() throws {
        let suite = "OnboardingLegacyTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(4, forKey: "onboardingStep")
        #expect(AppModel(defaults: defaults, cloud: nil).onboardingStep == AppModel.lastOnboardingStep)
    }

    @MainActor @Test func rememberedDeviceLocationDoesNotBypassOnboarding() throws {
        let suite = "OnboardingTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = AppModel(defaults: defaults, cloud: nil)
        model.applyLive(SavedLocation(latitude: 21.4225, longitude: 39.8262, name: "Device location", countryCode: "SA", timeZoneID: "Asia/Riyadh"))
        let restored = AppModel(defaults: defaults, cloud: nil)
        #expect(restored.liveLocation != nil)
        #expect(restored.onboardingCompleted == false)
    }
}
