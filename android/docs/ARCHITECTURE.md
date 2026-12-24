# Architecture

## Stack

Kotlin 2.x · AGP 9 · Compose BOM + Material 3 Expressive (dynamic color, emerald fallback) · Navigation 3 · Hilt · Coroutines/Flow · kotlinx.serialization · Room · DataStore · WorkManager · Glance · CameraX · Maps Compose (optional key) · Play Asset Delivery (`asset-delivery-ktx`) · Ktor client · Adhan Swift 1.5.0 ported into `core/prayer/adhan`.

minSdk 26, compile/target latest. Edge-to-edge, predictive back, per-app language (AppCompat `setApplicationLocales` + `locales_config.xml`). No AGSL; the Today sky uses an animated gradient `Brush`.

## Modules

```
android/
  core/    Pure Kotlin/JVM. Calendar, feed, prayer, solar/moon, qibla, text, tasbih, rakaat detector, models.
  app/     All Android code: ui/<feature>, data, assets, notifications, widgets, wear (sync to the watch).
  wear/    Wear OS app: prayer list, complications, tile. Reads the phone's snapshot only.
  packs/   PAD modules: hadith, supplications, quran_translations, rulings.
```

## UI

- `NavigationSuiteScaffold` (bar on phones, rail on large screens) with Today, ≤3 user shortcuts, and Tools. Same rules as `AppTool.swift`.
- Nav3: one saved back stack per tab. List-detail scenes for Quran, Hadith, Rulings, Figures, Saved, Settings.
- Each screen: a ViewModel exposing one `StateFlow<UiState>` plus event functions. Composables stay stateless.
- RTL, `sp` text scaling, TalkBack labels. iOS accessibility IDs are reused as test tags.

## Data

| Kind | Store |
|---|---|
| Quran Arabic + English, events, surahs, daily ids | `assets/`, copied once to `noBackupFilesDir` |
| Hadith, Supplications, Rulings, Quran translations | PAD packs |
| Content SQLite (read-only, FTS5 `unicode61 remove_diacritics 2`) | `androidx.sqlite` **BundledSQLiteDriver** (platform SQLite lacks FTS5) |
| Preferences (`preferences.v1`, same JSON shape and validation as `Preferences.swift`) | DataStore (`files/datastore/preferences.v1.json`) behind `core/app/AppModel` |
| Device-local: onboarding step, GPS location, delivered announcements (later: hadith session) | DataStore in `no_backup/device.v1.json` |
| Reader choices (iOS `ReadingPreferencesSync` keys: text size, mode, translation, palette, Saved grouping) | DataStore `files/datastore/reading.v1.json` via `core/app/ReadingPreferences` (backed up) |
| Recent searches per area | DataStore `files/datastore/search-history.v1.json` (backed up) |
| Hadith and Supplications libraries (copied from the pack, books removable) | `no_backup/Libraries/<pack>/library.db`, flags in `no_backup/Libraries/<pack>.state.json` (`core/hadith/HadithAssetStore`) |
| Rulings | Read in place from the `rulings` pack (`core/rulings/RulingsAssetStore`) |
| Hadith reading position | `no_backup/hadith.session.v1.json` (`ui/hadith/HadithSessionStore`) |
| Downloaded Quran translations | `no_backup/QuranTranslations/<generation>/<id>.db` + atomic `index.json` (`core/quran/QuranTranslationFiles`) |
| Highlights, bookmarks, activity, prayer history (`prayer_history`, v2) | Room `databases/user.db` (bundled driver, schemas in `app/schemas`), stores in `core` behind small interfaces; installation id in `no_backup/QuranIdentity` |

Schema checks match iOS: Hadith `application_id` 1230262606, `user_version` 7–8; Rulings 1179809601 v1. Keep the iOS record design (stable IDs, `modifiedAt`, tombstones) so restore and merge logic stays identical.

## Backup (replaces iCloud)

`dataExtractionRules` (API 31+) and `fullBackupContent` (≤30):
- Include the Room DB and the preferences DataStore.
- Exclude the device-local DataStore, `noBackupFilesDir`, PAD content, and Glance's `GlanceAppWidgetManager` file (which describes this device's home screen).

## Asset packs

| Pack | Mode | Notes |
|---|---|---|
| `hadith` | on-demand | |
| `supplications` | fast-follow | Real file path; iOS "essential" equivalent |
| `quran_translations` | on-demand | Copy validated DBs to `noBackupFilesDir`, then `removePack` (iOS App Group flow); state machine in `core/quran/QuranTranslationStore` |
| `rulings` | on-demand | |

One `AssetPackBackend` over `AssetPackManager`, mirroring `AssetPackBackend.swift` events; handle the cellular/user confirmation dialogs and the post-update "patching" state. Pack content ships with app releases. `apple/AssetPacks/assets.py android` packages them with the same validators (`just android-packs`).

## System

- **State:** `core/app/AppModel` (Swift `AppModel` minus iCloud) holds `StateFlow<AppState>`, validates every change (including building a calendar) before saving, and guards against stale feed responses. One per process via Hilt.
- **Location:** GPS only (see README decisions). Prayer times use a coarse Fused fix: cached ≤10 min, else fresh, else any cached. Zoned with the offline `timezonemap`, stored device-local, refreshed on start after moving >5 km. The UI shows the zone's localized exemplar city, else rounded coordinates. Qibla's precise session (`DeviceQiblaSensors`) is never stored.
- **Notifications:** `AlarmScheduler` sets one alarm for the next alert (exact with `SCHEDULE_EXACT_ALARM`, else a 10-minute window); `AlarmReceiver` posts what's due from current settings and sets the next. `Rescheduler` follows settings; `RescheduleReceiver` handles boot, time, zone, locale, update and permission changes. Sunset and event reminders due together share the sunset sound. Only the five prayers default to high importance. One channel per category; prayer channels versioned by sound (`prayers.chime.v1`). Adhan clips play fully as channel sounds (no foreground service).
- **Feed:** WorkManager periodic 12 h with a network constraint, plus a refresh on every `ON_START`. Ktor (OkHttp) transport, ETag + last-good cache in `cacheDir`. The host is stored in punycode.
- **Widgets:** Glance in `app/widgets` (prayer, daily ayah, Hijri date, upcoming events), reading `AppModel`, `EventLibrary`, `QuranDatabase` and `QuranTranslations` via `WidgetEntryPoint`; text is RemoteViews XML for Plex and Hafs. `WidgetUpdater` re-renders on settings, location, corrections or translation changes, on time/zone/locale changes (`RescheduleReceiver`, `onConfigurationChanged`), and at one alarm for the next prayer, sunset or midnight; it's idle with no widgets placed.
- **Tile and shortcuts:** `NextPrayerTileService` reads the next prayer when the panel opens. Static shortcuts (Quran, Qibla, Tasbih, Calendar), widgets and the tile pass an `OpenRequest` extra to the `singleTop` `MainActivity`; `AppNavigator.open` selects the tool's tab or pushes it onto Tools.
- **Watch:** `app/wear/WatchSync` puts `WatchSnapshot.from(AppState)` at Data Layer path `/settings/v1` whenever it changes. On the watch, `SettingsListenerService` (and `MainActivity` on start) hand it to `WatchStore` (validated, saved in `filesDir`), then `Surfaces.refresh` asks the three complication services and `PrayerTileService` to re-render. Those render `WatchTimeline` spans as timeline entries.
- **Fonts:** IBM Plex Sans Arabic (bundled) for the UI, through `Typography` and the View theme. Reader bodies keep Hafs, Scheherazade New or the system font.

## Testing

- `core`: JUnit ports of `apple/MuntathirTests` logic tests.
- Shared fixtures live in `shared/fixtures/` for both platforms.
- `app`: Compose UI tests (Hilt test modules, no launch-flag branches in production code) and Compose Preview screenshot tests (phone/foldable/tablet × ar/en × light/dark).
- `just android-build`, `just android-test`.
