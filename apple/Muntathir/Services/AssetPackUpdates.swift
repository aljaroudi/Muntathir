import Foundation

/// Owns the downloadable content stores and runs their update checks, from the app and from background refresh.
@MainActor final class AssetPackUpdates {
    static let shared = AssetPackUpdates()

    let hadith: HadithAssetStore
    let supplications: HadithAssetStore
    let dictionary = LibraryPackStore<DictionaryReader>(packID: "lexicon", filename: "lexicon/lexicon.db",
                                                        backend: AppleAssetPackBackend(identifier: "lexicon", resourcePath: "Lexicon/lexicon.db"))
    let rulings: RulingsAssetStore
    /// Essential: installed with the app, so it's normally ready at first launch.
    let figures = LibraryPackStore<FigureReader>(packID: "figures", filename: "figures/figures.json",
                                                 backend: AppleAssetPackBackend(identifier: "figures", resourcePath: "Figures/figures.json"))
    /// Essential too; people can remove it in Settings → Downloads and download it again from Learn to Pray.
    let prayerGuide = LibraryPackStore<PrayerGuideReader>(packID: "prayer-guide", filename: "prayer-guide/PrayerGuide",
                                                          backend: AppleAssetPackBackend(identifier: "prayer-guide", resourcePath: "PrayerGuide"))
    private var current: Task<Void, Never>?

    private init() {
        let defaults = ProcessInfo.processInfo.arguments.contains("--ui-testing") ? UserDefaults(suiteName: "Muntathir.UITests")! : .standard
        hadith = HadithAssetStore(defaults: defaults)
        supplications = HadithAssetStore(backend: AppleAssetPackBackend(identifier: "supplications", resourcePath: "Supplications/supplications.db"),
                                         packID: "supplications", defaults: defaults)
        rulings = RulingsAssetStore()
    }

    /// Refreshes every store, then checks each for a newer hosted pack, one pack at a time.
    /// Each run waits for the previous one, so launch and foreground checks never race.
    func run(_ trigger: AssetPackUpdateTrigger) async {
        let previous = current
        let task = Task {
            await previous?.value
            let translations = QuranTranslationStore.shared
            await figures.refresh()
            await dictionary.refresh()
            await rulings.refresh()
            await hadith.refresh()
            await supplications.refresh()
            await translations.refresh()
            await prayerGuide.refresh()
            await figures.checkForUpdates(trigger: trigger)
            await dictionary.checkForUpdates(trigger: trigger)
            await rulings.checkForUpdates(trigger: trigger)
            await hadith.checkForUpdates(trigger: trigger)
            await supplications.checkForUpdates(trigger: trigger)
            await translations.checkForUpdates(trigger: trigger)
            await prayerGuide.checkForUpdates(trigger: trigger)
        }
        current = task
        await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
    }
}

/// One loop for any number of callers, such as a pack's download updates followed by each window and each screen
/// that shows the pack. It starts with the first caller and stops once every caller's task is cancelled, so an
/// update is handled once however many are waiting.
@MainActor final class SharedLoop {
    private var callers = 0
    private var loop: Task<Void, Never>?
    private var generation = 0

    /// Returns when the calling task is cancelled.
    func join(_ body: @escaping @MainActor () async -> Void) async {
        callers += 1
        if loop == nil {
            generation += 1
            let current = generation
            loop = Task {
                await body()
                // A loop that ended by itself is started again by the next caller.
                if generation == current {
                    loop = nil
                }
            }
        }
        await Self.untilCancelled()
        callers -= 1
        if callers == 0 {
            loop?.cancel()
            loop = nil
        }
    }

    private static func untilCancelled() async {
        let (cancelled, continuation) = AsyncStream<Void>.makeStream()
        await withTaskCancellationHandler {
            for await _ in cancelled {}
        } onCancel: {
            continuation.finish()
        }
    }
}
