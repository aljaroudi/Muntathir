import OSLog
import SwiftUI

@main
struct MuntathirApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.locale) private var locale
    @State private var model: AppModel
    /// The refresh started when the app became active, so coming back mid-refresh doesn't start a second.
    @State private var activationRefresh: Task<Void, Never>?
    @State private var progressStore = ProgressStore.application()
    @State private var quranStore: QuranUserStore
    init() {
        AppTip.configure()
        let model: AppModel
        #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--ui-testing") {
                let defaults = UserDefaults(suiteName: "Muntathir.UITests")!
                if !ProcessInfo.processInfo.arguments.contains("--ui-testing-preserve-state") {
                    defaults.removePersistentDomain(forName: "Muntathir.UITests")
                }
                if !ProcessInfo.processInfo.arguments.contains("--ui-testing-onboarding") {
                    defaults.set(true, forKey: "onboardingCompleted")
                    if !ProcessInfo.processInfo.arguments.contains("--ui-testing-release-notes") {
                        defaults.set(ReleaseNote.installed, forKey: ReleaseNote.seenKey)
                    }
                }
                model = AppModel(defaults: defaults, cloud: nil)
                if ProcessInfo.processInfo.arguments.contains("--marketing-capture") {
                    let locale = Locale(identifier: Locale.preferredLanguages.first ?? "en")
                    let language = locale.language.languageCode?.identifier ?? "en"
                    let translation = switch language {
                    case "ar": ""
                    case "de", "ru", "es", "zh", "fa": QuranTranslation.preferred(in: QuranTranslation.catalog, locale: locale)?.id ?? QuranTranslation.bundledID
                    default: QuranTranslation.bundledID
                    }
                    QuranTranslationStore.shared.select(translation)
                    let visibleOptional: Set<PrayerName> = ProcessInfo.processInfo.arguments.contains("--marketing-compact") ? [] : [.sunset]
                    model.update { $0.hiddenPrayers = Set(PrayerName.optionalTimes).subtracting(visibleOptional) }
                }
                if ProcessInfo.processInfo.arguments.contains("--ui-testing-mecca") {
                    model.applyLive(SavedLocation(latitude: 21.4225, longitude: 39.8262, countryCode: "SA", timeZoneID: "Asia/Riyadh"))
                }
            } else {
                model = AppModel(feedClient: .production())
            }
        #else
            model = AppModel(feedClient: .production())
        #endif
        _model = State(initialValue: model)
        _quranStore = State(initialValue: QuranUserStore.application())
        BackgroundRefresh.register {
            // Weather doesn't depend on the feed, so both share the short background budget.
            let location = model.location
            async let weather: Void = SharedWeatherStore.refreshInBackground(for: location)
            let refreshed = await model.refreshInBackground()
            await weather
            // Content stays fresh for the next open even when the app goes unopened for days.
            await AssetPackUpdates.shared.run(.background)
            return refreshed
        }
    }

    private struct MigrationInput: Equatable {
        let revision: Int
        let keys: Set<String>
    }

    var body: some Scene {
        WindowGroup {
            appData {
                if model.onboardingCompleted {
                    ContentView().modifier(DictionaryLookupHost()).modifier(ReleaseNotesPrompt())
                } else {
                    OnboardingView().modifier(FreshInstallReleaseMarker())
                }
            }
            .onOpenURL { url in
                if url == WidgetEvent.calendarURL {
                    IntentRouter.shared.pending = .tool(.calendar)
                }
            }
            .task(id: MigrationInput(revision: AssetPackUpdates.shared.hadith.revision, keys: quranStore.legacyNahjKeys)) {
                do {
                    try await quranStore.migrateNahj(using: AssetPackUpdates.shared.hadith.reader)
                } catch is CancellationError {
                } catch {
                    Logger().error("Could not migrate saved Nahj passages: \(error.localizedDescription)")
                }
            }
            .task(id: "\(scenePhase)-\(locale.identifier)") {
                guard scenePhase == .active else { return }
                QuranTranslationStore.shared.activate(languages: Locale.preferredLanguages)
            }
            .onChange(of: scenePhase, initial: true) {
                guard scenePhase == .active, activationRefresh == nil else { return }
                // Not the view's task: a passing phase, like Control Center or a system alert, would cancel it partway
                // through rebuilding notifications. Only a background refresh that runs out of time cancels it.
                activationRefresh = Task {
                    await model.refreshInBackground()
                    activationRefresh = nil
                }
            }
        }
    }

    /// The stores and settings every scene reads from.
    private func appData(@ViewBuilder content: () -> some View) -> some View {
        ProgressDataView(store: progressStore) {
            QuranUserDataView(store: quranStore) {
                content()
            }
        }
        .defaultAppStorage(ProcessInfo.processInfo.arguments.contains("--ui-testing") ? UserDefaults(suiteName: "Muntathir.UITests")! : .standard)
        .environment(model)
    }
}
