import BackgroundAssets
import Foundation
import OSLog
import System

protocol AssetPackBackend: Sendable {
    func localURL() async throws -> URL?
    func isDownloading() async -> Bool
    func download() async throws
    func remove() async throws
    func updates() -> AsyncStream<AssetPackEvent>
    /// The revision of the managed pack currently on the device, if any. See `AssetPackUpdatePolicy`.
    func localVersion() async -> Int?
    /// The latest revision published on the server. See `AssetPackUpdatePolicy`.
    func remoteVersion() async throws -> Int?
}

extension AssetPackBackend {
    func localVersion() async -> Int? {
        nil
    }

    func remoteVersion() async throws -> Int? {
        nil
    }
}

/// What prompted an update check.
enum AssetPackUpdateTrigger: Sendable {
    /// Every launch checks, so people see the latest content when they open the app.
    case launch
    /// Returning to the app or a background refresh checks about daily.
    case foreground, background
}

/// Throttles update checks and remembers hosted revisions that failed validation on this device.
///
/// A revision is the hosted pack version, which App Store and TestFlight packs increase with each release.
/// Xcode-served packs all report version 0, so their revision is the negated download size instead: a
/// rebuilt archive differs, and any revision of 0 or less is new whenever it differs from the installed one.
struct AssetPackUpdatePolicy {
    /// Slightly under a day, so a daily background refresh is not skipped by scheduling drift.
    static let interval: TimeInterval = 20 * 60 * 60
    let packID: String
    let defaults: UserDefaults?
    var build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""

    private var checkedKey: String {
        "\(packID).updateCheckedAt"
    }

    private var rejectedKey: String {
        "\(packID).rejectedPackVersion"
    }

    func isDue(_ now: Date, trigger: AssetPackUpdateTrigger) -> Bool {
        guard trigger != .launch, let checked = defaults?.object(forKey: checkedKey) as? Date else { return true }
        return now.timeIntervalSince(checked) >= Self.interval
    }

    func markChecked(_ now: Date) {
        defaults?.set(now, forKey: checkedKey)
    }

    func resetSchedule() {
        defaults?.removeObject(forKey: checkedKey)
    }

    /// A rejected version is skipped until a newer one is published or the app updates, since a newer app may accept it.
    func isRejected(_ version: Int) -> Bool {
        defaults?.string(forKey: rejectedKey) == "\(version)|\(build)"
    }

    func reject(_ version: Int) {
        defaults?.set("\(version)|\(build)", forKey: rejectedKey)
        Logger(subsystem: "com.aljaroudi.Muntathir", category: "AssetPacks")
            .error("Skipping \(packID, privacy: .public) version \(version): it failed validation.")
    }

    /// Copies made before revisions were recorded accept any revision once.
    func accepts(_ version: Int, over installed: Int?) -> Bool {
        guard !isRejected(version) else { return false }
        guard let installed else { return true }
        return version > 0 ? installed < version : installed != version
    }
}

enum AssetPackEvent: Sendable {
    case began
    case progress(Progress)
    case finished
    case failed
}

struct AppleAssetPackBackend: AssetPackBackend {
    static let packID = "hadith"
    var identifier = Self.packID
    var resourcePath = "Hadith/hadith.db"

    #if DEBUG
        private static let rulingsFixture = Result { try RulingsFixture().url }

        /// UI tests read these packs from the source checkout, which the simulator can reach on the host.
        private static let checkoutPacks: [String: URL] = {
            let apple = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            return ["figures": apple.appending(path: "../shared/figures/figures.json").standardizedFileURL,
                    "prayer-guide": apple.appending(path: "AssetPacks/PrayerGuide")]
        }()

        /// Whether UI tests use the source checkout's copy of this pack (`--ui-testing-no-prayer-guide` hides it).
        private var usesCheckoutPack: Bool {
            let arguments = ProcessInfo.processInfo.arguments
            return Self.checkoutPacks[identifier] != nil && arguments.contains("--ui-testing") && !arguments.contains("--marketing-capture")
        }
    #endif

    @concurrent func localURL() async throws -> URL? {
        #if DEBUG
            if identifier == "rulings-v2", ProcessInfo.processInfo.arguments.contains("--ui-testing") {
                guard ProcessInfo.processInfo.arguments.contains("--ui-testing-rulings-fixture") else { return nil }
                return try Self.rulingsFixture.get()
            }
            if identifier == Self.packID, let fixture = HadithUITestFixture.downloadsDirectory {
                let marker = fixture.appending(path: "Removed")
                return FileManager.default.fileExists(atPath: marker.path) ? nil : try HadithUITestFixture.url()
            }
            // Capture builds stage Hadith, Supplications, Figures and the prayer guide at their pack paths;
            // AssetPackManager traps without a managed pack.
            if ProcessInfo.processInfo.arguments.contains("--ui-testing"),
               ProcessInfo.processInfo.arguments.contains("--marketing-capture")
            {
                guard let staged = Bundle.main.resourceURL?.appending(path: resourcePath) else { return nil }
                return FileManager.default.fileExists(atPath: staged.path) ? staged : nil
            }
            if usesCheckoutPack, let source = Self.checkoutPacks[identifier] {
                guard !(identifier == "prayer-guide" && ProcessInfo.processInfo.arguments.contains("--ui-testing-no-prayer-guide")) else {
                    return nil
                }
                return FileManager.default.fileExists(atPath: source.path) ? source : nil
            }
            if ProcessInfo.processInfo.arguments.contains("--ui-testing"),
               (identifier == Self.packID && ProcessInfo.processInfo.arguments.contains("--ui-testing-hadith-fixture")) ||
               (identifier == "supplications" && ProcessInfo.processInfo.arguments.contains("--ui-testing-supplications-fixture"))
            {
                return try HadithUITestFixture.url()
            }
        #endif
        // Resolving a local URL requires no network, including on iOS 26.0.
        do {
            let url = try AssetPackManager.shared.url(for: FilePath(resourcePath))
            return FileManager.default.fileExists(atPath: url.path) ? url : nil
        } catch {
            Logger(subsystem: "com.aljaroudi.Muntathir", category: "AssetPacks")
                .debug("Managed asset file is unavailable: \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    func isDownloading() async -> Bool {
        #if DEBUG
            let arguments = ProcessInfo.processInfo.arguments
            if identifier == "rulings-v2" && arguments.contains("--ui-testing") || usesCheckoutPack {
                return false
            }
            if arguments.contains("--ui-testing"),
               arguments.contains("--marketing-capture") ||
               (identifier == Self.packID && arguments.contains("--ui-testing-hadith-fixture")) ||
               (identifier == "supplications" && arguments.contains("--ui-testing-supplications-fixture"))
            {
                return false
            }
        #endif
        // localStatus reports installed content, not queued or active transfers.
        // Inspect the local queue without fetching a manifest or starting a download.
        guard let downloads = try? await BADownloadManager.shared.currentDownloads else { return false }
        return downloads.contains {
            $0.identifier == identifier && ($0.state == .waiting || $0.state == .downloading)
        }
    }

    func download() async throws {
        let log = Logger(subsystem: "com.aljaroudi.Muntathir", category: "AssetPacks")
        let manager = AssetPackManager.shared
        log.notice("Requesting asset manifest: \(identifier, privacy: .public).")
        let pack = try await remotePack()
        log.notice("Manifest resolved; requesting local availability.")
        if #available(iOS 26.4, macOS 26.4, *) {
            try await manager.ensureLocalAvailability(of: pack, requireLatestVersion: true)
        } else {
            try await manager.ensureLocalAvailability(of: pack)
        }
        UserDefaults.standard.set(Self.revision(of: pack), forKey: downloadedVersionKey)
        log.notice("Asset local availability confirmed.")
    }

    private static func revision(of pack: AssetPack) -> Int {
        pack.version > 0 ? pack.version : -pack.downloadSize
    }

    private func remotePack() async throws -> AssetPack {
        let manager = AssetPackManager.shared
        if #available(iOS 27, macOS 27, *) {
            guard let value = try await manager.manifest.assetPack(withID: identifier) else {
                throw HadithDatabaseError.unavailable
            }
            return value
        }
        return try await manager.assetPack(withID: identifier)
    }

    @concurrent func localVersion() async -> Int? {
        #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--ui-testing") {
                return nil
            }
        #endif
        let downloaded = UserDefaults.standard.object(forKey: downloadedVersionKey) as? Int
        if #available(iOS 27.2, macOS 27.2, *) {
            guard let version = try? AssetPackManager.shared.localVersion(ofAssetPackWithID: identifier) else { return nil }
            // Xcode-served packs report version 0; their size-based revision is known from the download.
            return version > 0 ? version : downloaded.flatMap { $0 <= 0 ? $0 : nil }
        }
        // Earlier systems expose no local version; use the revision this app last downloaded.
        guard await (try? localURL()) != nil else { return nil }
        return downloaded
    }

    private var downloadedVersionKey: String {
        "\(identifier).downloadedPackVersion"
    }

    func remoteVersion() async throws -> Int? {
        #if DEBUG
            // Test and capture launches never contact the hosted manifest.
            if ProcessInfo.processInfo.arguments.contains("--ui-testing") {
                return nil
            }
        #endif
        return try await Self.revision(of: remotePack())
    }

    func remove() async throws {
        #if DEBUG
            if identifier == Self.packID, let fixture = HadithUITestFixture.downloadsDirectory {
                try Data().write(to: fixture.appending(path: "Removed"))
                return
            }
        #endif
        try await AssetPackManager.shared.remove(assetPackWithID: identifier)
    }

    func updates() -> AsyncStream<AssetPackEvent> {
        #if DEBUG
            // Capture/test databases have no hosted download events or hosting entitlements.
            let arguments = ProcessInfo.processInfo.arguments
            if identifier == "rulings-v2" && arguments.contains("--ui-testing") || usesCheckoutPack {
                return AsyncStream { $0.finish() }
            }
            if arguments.contains("--ui-testing"),
               arguments.contains("--marketing-capture") ||
               (identifier == Self.packID && arguments.contains("--ui-testing-hadith-fixture")) ||
               (identifier == "supplications" && arguments.contains("--ui-testing-supplications-fixture"))
            {
                return AsyncStream { $0.finish() }
            }
        #endif
        return AsyncStream { continuation in
            let task = Task {
                // The per-pack sequence ends after the first success or failure.
                let updates = await AssetPackManager.shared.statusUpdates
                for await update in updates {
                    guard !Task.isCancelled else { break }
                    switch update {
                    case let .began(pack) where pack.id == identifier:
                        continuation.yield(.began)
                    case let .downloading(pack, progress) where pack.id == identifier:
                        continuation.yield(.progress(progress))
                    case let .finished(pack) where pack.id == identifier:
                        Logger(subsystem: "com.aljaroudi.Muntathir", category: "AssetPacks")
                            .notice("Asset installation finished.")
                        continuation.yield(.finished)
                    case let .failed(pack, error) where pack.id == identifier:
                        Logger(subsystem: "com.aljaroudi.Muntathir", category: "AssetPacks")
                            .error("Asset download failed: \(String(describing: error), privacy: .public)")
                        continuation.yield(.failed)
                    default: break
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

#if DEBUG
    import SQLite3

    /// Isolated, deterministic data for UI tests; never substitutes for hosted assets in normal launches.
    enum HadithUITestFixture {
        static var downloadsDirectory: URL? {
            let process = ProcessInfo.processInfo
            guard process.arguments.contains("--ui-testing"),
                  let value = process.environment["HADITH_DOWNLOADS_FIXTURE"],
                  let id = UUID(uuidString: value) else { return nil }
            return URL.temporaryDirectory.appending(path: id.uuidString, directoryHint: .isDirectory)
        }

        static func url() throws -> URL {
            let url = URL.applicationSupportDirectory.appending(path: "hadith-ui-fixture-v5.db")
            if FileManager.default.fileExists(atPath: url.path) {
                return url
            }
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            var handle: OpaquePointer?
            guard sqlite3_open(url.path, &handle) == SQLITE_OK, let handle else { throw HadithDatabaseError.unavailable }
            defer { sqlite3_close(handle) }
            let sql = """
            PRAGMA application_id = 1230262606;
            PRAGMA user_version = 7;
            CREATE TABLE collection(id TEXT PRIMARY KEY, name_ar TEXT, name_en TEXT, sort_order INTEGER);
            CREATE TABLE book(id TEXT PRIMARY KEY, collection_id TEXT, name_ar TEXT, name_en TEXT, sort_order INTEGER, author TEXT, author_ar TEXT);
            CREATE TABLE chapter(id INTEGER PRIMARY KEY, book_id TEXT, chapter_idx INTEGER, file_name TEXT, name_ar TEXT, name_en TEXT);
            CREATE TABLE hadith(id INTEGER PRIMARY KEY, book_id TEXT, chapter_id INTEGER, id_in_book INTEGER, source_id INTEGER, arabic TEXT, english_narrator TEXT, english_text TEXT);
            CREATE TABLE introduction(id INTEGER PRIMARY KEY, book_id TEXT, chapter_id INTEGER, title TEXT, arabic TEXT, english TEXT, url TEXT, sort_order INTEGER);
            CREATE TABLE hadith_reading(hadith_id INTEGER PRIMARY KEY, words INTEGER, display_number INTEGER);
            CREATE TABLE grader(id TEXT PRIMARY KEY, name_ar TEXT, name_en TEXT);
            CREATE TABLE hadith_grading(id INTEGER PRIMARY KEY, hadith_id INTEGER, grader_id TEXT, grade_ar TEXT, grade_en TEXT, reference_ar TEXT, reference_en TEXT, status TEXT, original_text TEXT);
            CREATE VIRTUAL TABLE hadith_words USING fts5(text, root, lemma, content='', prefix='2 3');
            CREATE VIRTUAL TABLE hadith_fts USING fts5(text, content='', tokenize='trigram');
            CREATE VIEW hadith_english_content AS SELECT id, trim(english_narrator || ' ' || english_text) AS text FROM hadith;
            CREATE VIRTUAL TABLE hadith_en USING fts5(text, content='hadith_english_content', content_rowid='id', tokenize='porter unicode61');
            INSERT INTO collection VALUES ('bukhari','كتاب الاختبار','Test book',0);
            INSERT INTO book VALUES ('bukhari','bukhari','كتاب الاختبار','Test book',0,'Test author','مؤلف الاختبار');
            INSERT INTO chapter VALUES (1,'bukhari',0,'1.json','باب الاختبار','Test chapter');
            ALTER TABLE chapter ADD COLUMN hadith_count INTEGER NOT NULL DEFAULT 105;
            WITH RECURSIVE n(x) AS (VALUES(1) UNION ALL SELECT x+1 FROM n WHERE x < 105)
            INSERT INTO hadith SELECT x,'bukhari',1,x,x,
              '\(String(repeating: "نص تجريبي لاختبار عرض الحديث وحفظ موضع القراءة. ", count: 35))',
              'Test narrator','\(String(repeating: "Sample text for testing reading position and image sharing. ", count: 35))' FROM n;
            UPDATE hadith SET arabic = 'الأعمال بالنيات', english_text = 'Actions are judged by intentions.' WHERE id = 105;
            INSERT INTO introduction VALUES (1,'bukhari',NULL,'Test introduction','مقدمة الكتاب. نص مستقل عن الأحاديث.','A separate introduction, outside narration numbering.','',0);
            INSERT INTO collection VALUES ('openiti-Sahifa-Sajjadiyya','كتاب الدعاء التجريبي','Test supplications',1);
            INSERT INTO book VALUES ('openiti-Sahifa-Sajjadiyya','openiti-Sahifa-Sajjadiyya','كتاب الدعاء التجريبي','Test supplications',1,'Test author','مؤلف الاختبار');
            INSERT INTO chapter VALUES (2,'openiti-Sahifa-Sajjadiyya',1,'2.json','دعاء تجريبي','Test supplication',1);
            INSERT INTO hadith VALUES (106,'openiti-Sahifa-Sajjadiyya',2,2,2,'نص تجريبي لاختبار حفظ الدعاء والبحث في المحفوظات.','','Sample text for testing saved supplications.');
            INSERT INTO hadith_reading SELECT id, CASE WHEN id=105 THEN 2 ELSE 280 END, id_in_book FROM hadith;
            INSERT INTO hadith_words(rowid,text) SELECT id,arabic FROM hadith;
            INSERT INTO hadith_fts(rowid,text) SELECT id,arabic FROM hadith;
            INSERT INTO hadith_en(rowid,text) SELECT id,text FROM hadith_english_content;
            """
            guard sqlite3_exec(handle, sql, nil, nil, nil) == SQLITE_OK else {
                try? FileManager.default.removeItem(at: url)
                throw HadithDatabaseError.unavailable
            }
            return url
        }
    }
#endif
