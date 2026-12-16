import SwiftUI

/// Settings → Downloads: total and free space, then what's on this device (largest first) and what can be
/// downloaded, like Settings › Storage. Each library opens a detail screen with its parts and a Remove button.
struct DownloadsSettingsView: View {
    @Environment(\.rulingsAssets) private var rulings
    @Environment(\.supplicationAssets) private var supplications
    @Environment(\.hadithAssets) private var hadith
    @State private var quran = QuranTranslationStore.shared
    @State private var freeBytes: Int64?
    private let dictionary = AssetPackUpdates.shared.dictionary
    private let prayerGuide = AssetPackUpdates.shared.prayerGuide

    var body: some View {
        let entries = DownloadLibrary.allCases.compactMap(status)
        let installed = entries.filter { $0.bytes != nil }.sorted { ($0.bytes ?? 0) > ($1.bytes ?? 0) }
        let available = entries.filter { $0.bytes == nil }
        List {
            Section {
                LabeledContent { AssetSizeText(bytes: installed.reduce(0) { $0 + ($1.bytes ?? 0) }) } label: { Text("Total size") }
                    .accessibilityIdentifier("downloads-total")
                if let freeBytes {
                    LabeledContent { AssetSizeText(bytes: freeBytes) } label: { Text("Free space") }
                }
            }
            if !installed.isEmpty {
                Section("On this device") {
                    ForEach(installed) { entry in
                        NavigationLink {
                            detail(entry.library)
                        } label: {
                            LibraryLabel(library: entry.library) {
                                AssetSizeText(bytes: entry.bytes ?? 0).foregroundStyle(.secondary)
                            }
                        }
                        .accessibilityIdentifier("downloads-library-\(entry.library.rawValue)")
                        .removeDownloadControl("Remove download", id: "downloads-remove-library-\(entry.library.rawValue)",
                                               disabled: entry.busy)
                        {
                            remove(entry.library)
                        }
                    }
                }
            }
            if !available.isEmpty {
                Section("Available to download") {
                    ForEach(available) { entry in
                        if entry.library.hasParts {
                            // Hadith books and Quran languages are chosen on the detail screen.
                            NavigationLink {
                                detail(entry.library)
                            } label: {
                                LibraryLabel(library: entry.library) { progress(entry) }
                            }
                            .accessibilityIdentifier("downloads-library-\(entry.library.rawValue)")
                        } else {
                            LibraryLabel(library: entry.library) {
                                if entry.downloading || entry.busy {
                                    progress(entry)
                                } else {
                                    AssetDownloadButton(pack: entry.library.pack, retry: entry.failed) { download(entry.library) }
                                        .controlSize(.small)
                                        .accessibilityIdentifier("downloads-get-\(entry.library.rawValue)")
                                }
                            }
                        }
                    }
                }
            }
            Section("Included with the app") {
                LibraryLabel(title: AppTool.quran.title, symbol: AppTool.quran.symbol) {
                    Text("Included").foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Downloads")
        #if os(iOS)
            .toolbar { EditButton() }
        #endif
            .task { await dictionary.refresh() }
            .task { await dictionary.monitor() }
            .task { await prayerGuide.refresh() }
            .task { await prayerGuide.monitor() }
            .task { await quran.refresh() }
            .task(id: installed.map(\.bytes)) {
                let bytes = await Self.freeSpace()
                if !Task.isCancelled {
                    freeBytes = bytes
                }
            }
            .alert("Unable to finish storage cleanup", isPresented: $quran.storageError) {
                Button("Try again") { Task { await quran.refresh() } }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Some files remain on this device. Please try again.")
            }
    }

    /// Off the main thread: finding the space for important use can mean working out what's purgeable.
    @concurrent private nonisolated static func freeSpace() async -> Int64? {
        let values = try? URL.homeDirectory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage
    }

    @ViewBuilder private func progress(_ entry: LibraryStatus) -> some View {
        if entry.downloading {
            AssetProgressBar(progress: entry.progress).frame(width: 80)
        } else if entry.busy {
            ProgressView()
        } else if let bytes = AssetDownloadSize.bytes(for: entry.library.pack) {
            AssetSizeText(bytes: bytes).foregroundStyle(.secondary)
        }
    }

    /// Libraries whose store isn't in this environment are left out.
    private func status(_ library: DownloadLibrary) -> LibraryStatus? {
        switch library {
        case .hadith: hadith.map { LibraryStatus(library: library, hadith: $0) }
        case .supplications: supplications.map { LibraryStatus(library: library, hadith: $0) }
        case .rulings: rulings.map { LibraryStatus(library: library, pack: $0) }
        case .dictionary: LibraryStatus(library: library, pack: dictionary)
        case .prayerGuide: LibraryStatus(library: library, pack: prayerGuide)
        case .translations:
            LibraryStatus(library: library, bytes: quran.installedSizes.isEmpty ? nil : quran.installedSizes.values.reduce(0, +),
                          downloading: quran.isDownloading, progress: quran.downloadProgress,
                          busy: quran.busy, failed: quran.downloadState == .failed)
        }
    }

    private func detail(_ library: DownloadLibrary) -> some View {
        List {
            switch library {
            case .hadith: if let hadith {
                    HadithDownloadsSection(assets: hadith, title: "Hadith")
                }
            case .supplications: if let supplications {
                    HadithDownloadsSection(assets: supplications, title: "Supplications")
                }
            case .rulings: if let rulings {
                    RulingsDownloadSection(assets: rulings)
                }
            case .dictionary: Section { DictionaryDownloadRow() }
            case .prayerGuide: Section { PrayerGuideDownloadRow() }
            case .translations: QuranTranslationDownloads(quran: quran)
            }
            if let status = status(library), status.bytes != nil {
                Section {
                    RemoveDownloadButton(title: library == .translations ? "Remove all translations" : "Remove download",
                                         id: "downloads-remove-detail-\(library.rawValue)", disabled: status.busy || status.downloading)
                    {
                        remove(library)
                    }
                } footer: {
                    if library.installsWithApp {
                        Text("Installed with the app. If you remove it, you can download it again here.")
                    }
                }
            }
        }
        .navigationTitle(library.title)
    }

    private func download(_ library: DownloadLibrary) {
        Task {
            switch library {
            case .hadith: await hadith?.download()
            case .supplications: await supplications?.download()
            case .rulings: await rulings?.download()
            case .dictionary: await dictionary.download()
            case .prayerGuide: await prayerGuide.download()
            case .translations: break
            }
        }
    }

    private func remove(_ library: DownloadLibrary) {
        Task {
            switch library {
            case .hadith: await hadith?.remove()
            case .supplications: await supplications?.remove()
            case .rulings: await rulings?.remove()
            case .dictionary: await dictionary.remove()
            case .prayerGuide: await prayerGuide.remove()
            case .translations: await quran.remove(QuranTranslation.downloadable.map(\.id))
            }
        }
    }
}

/// A downloadable library as Settings → Downloads lists it.
private enum DownloadLibrary: String, CaseIterable {
    case hadith, supplications, rulings, dictionary, prayerGuide = "prayer-guide", translations

    var tool: AppTool {
        switch self {
        case .hadith: .hadith
        case .supplications: .supplications
        case .rulings: .rulings
        case .dictionary: .dictionary
        case .prayerGuide: .learnPrayer
        case .translations: .quran
        }
    }

    var title: LocalizedStringResource {
        self == .translations ? "Quran translations" : tool.title
    }

    /// The asset pack ID, for download size estimates.
    var pack: String {
        switch self {
        case .rulings: "rulings-v2"
        case .dictionary: "lexicon"
        case .translations: "quran-translations"
        default: rawValue
        }
    }

    /// Books or languages to choose from, so the library opens a detail screen even before it's downloaded.
    var hasParts: Bool {
        self == .hadith || self == .translations
    }

    /// Essential packs: removable, and downloaded again on request.
    var installsWithApp: Bool {
        self == .supplications || self == .prayerGuide
    }
}

private struct LibraryStatus: Identifiable {
    let library: DownloadLibrary
    /// The size on this device, or `nil` when it isn't downloaded.
    var bytes: Int64?
    var downloading = false
    var progress: Progress?
    var busy = false
    var failed = false

    var id: DownloadLibrary {
        library
    }
}

extension LibraryStatus {
    @MainActor init(library: DownloadLibrary, hadith: HadithAssetStore) {
        self.init(library: library, bytes: hadith.hasLocalAsset ? hadith.installedBytes : nil, downloading: hadith.isDownloading,
                  progress: hadith.downloadProgress, busy: hadith.busy || hadith.state == .checking,
                  failed: hadith.state == .failed || hadith.state == .incompatible)
    }

    @MainActor init(library: DownloadLibrary, pack: LibraryPackStore<some LibraryPackReader>) {
        self.init(library: library, bytes: pack.state == .ready ? pack.installedBytes : nil, downloading: pack.state == .downloading,
                  progress: pack.progress, busy: pack.busy || pack.state == .checking,
                  failed: pack.state == .failed || pack.state == .incompatible)
    }
}

private struct LibraryLabel<Accessory: View>: View {
    let title: LocalizedStringResource
    let symbol: String
    @ViewBuilder let accessory: Accessory

    init(title: LocalizedStringResource, symbol: String, @ViewBuilder accessory: () -> Accessory) {
        self.title = title
        self.symbol = symbol
        self.accessory = accessory()
    }

    init(library: DownloadLibrary, @ViewBuilder accessory: () -> Accessory) {
        self.init(title: library.title, symbol: library.tool.symbol, accessory: accessory)
    }

    var body: some View {
        LabeledContent {
            accessory
        } label: {
            Label { Text(title) } icon: { Image(systemName: symbol) }
        }
    }
}

/// The visible way to remove a library, beside the swipe action and Edit mode on the overview.
private struct RemoveDownloadButton: View {
    let title: LocalizedStringKey
    let id: String
    var disabled = false
    let action: () -> Void
    @State private var confirming = false

    var body: some View {
        Button(title, systemImage: "trash", role: .destructive) { confirming = true }
            .accessibilityIdentifier(id)
            .disabled(disabled)
            .confirmationDialog(title, isPresented: $confirming, titleVisibility: .visible) {
                Button(title, role: .destructive, action: action)
            }
    }
}

/// Per-language Quran translation downloads; English ships with the app.
private struct QuranTranslationDownloads: View {
    @Bindable var quran: QuranTranslationStore
    @Environment(\.locale) private var locale
    @State private var requestedTranslation: String?

    var body: some View {
        Section {
            if requestedTranslation == nil {
                translationDownloadStatus
            }
            if !quran.installedSizes.isEmpty {
                LabeledContent {
                    AssetSizeText(bytes: quran.installedSizes.values.reduce(0, +))
                } label: { Text("Total size") }
                    .accessibilityIdentifier("downloads-size-translations")
            }
            LabeledContent("English", value: String(localized: "Included"))
                .accessibilityIdentifier("downloads-bundled-en")
            ForEach(QuranTranslation.downloadable) { translation in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(locale.localizedString(forIdentifier: translation.language) ?? translation.language)
                        Spacer()
                        if let size = quran.installedSizes[translation.id] {
                            AssetSizeText(bytes: size).foregroundStyle(.secondary)
                        } else if requestedTranslation != translation.id || !quran.isDownloading {
                            Button(quran.downloadState == .failed ? LocalizedStringKey("Try again") : LocalizedStringKey("Download"), systemImage: "arrow.down.circle") {
                                requestedTranslation = translation.id
                                Task { await quran.download(requested: translation.id) }
                            }
                            .labelStyle(.iconOnly)
                            .accessibilityIdentifier("downloads-get-\(translation.id)")
                            .disabled(quran.busy || quran.isDownloading)
                        }
                    }
                    if requestedTranslation == translation.id {
                        translationDownloadStatus
                    }
                }
                .removeDownloadControl("Remove download", id: "downloads-remove-\(translation.id)",
                                       isRemovable: quran.installedSizes[translation.id] != nil,
                                       disabled: quran.busy || quran.isDownloading)
                {
                    Task { await quran.remove([translation.id]) }
                }
            }
        } header: { Text("Quran translations") }
            .onChange(of: quran.downloadState) { _, state in
                if state == .idle {
                    requestedTranslation = nil
                }
            }
    }

    @ViewBuilder private var translationDownloadStatus: some View {
        if quran.isDownloading {
            AssetDownloadProgress(progress: quran.downloadProgress, installing: quran.downloadState == .installing,
                                  preparing: quran.preparingDownload)
        } else if quran.downloadState == .failed {
            Text("Unable to download. Please try again.").foregroundStyle(.secondary)
        }
    }
}

/// Keeps the trailing swipe action and, while the list is in edit mode,
/// shows a leading red minus button that performs the same removal.
/// Swiping and tapping is already a deliberate two-step gesture, so only the
/// one-tap minus button asks for confirmation. (A destructive swipe button that
/// doesn't remove its row makes the List animate the row out and crash.)
private struct RemoveDownloadControl: ViewModifier {
    #if os(iOS)
        @Environment(\.editMode) private var editMode
    #endif
    let title: LocalizedStringKey
    let id: String
    let isRemovable: Bool
    let disabled: Bool
    let action: () -> Void
    @State private var confirming = false

    func body(content: Content) -> some View {
        HStack {
            if isRemovable, isEditing {
                Button(role: .destructive) { confirming = true } label: {
                    Image(systemName: "minus.circle.fill")
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.red)
                .accessibilityLabel(Text(title))
                .accessibilityIdentifier(id)
                .disabled(disabled)
            }
            content
        }
        .animation(.default, value: isEditing)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if isRemovable {
                Button(title, systemImage: "trash", role: .destructive, action: action)
                    .accessibilityIdentifier(id)
                    .disabled(disabled)
            }
        }
        #if os(macOS)
        // Mac lists have no edit mode; a context menu is the expected way to remove a row.
        .contextMenu {
            if isRemovable {
                Button(title, systemImage: "trash", role: .destructive) { confirming = true }
                    .disabled(disabled)
            }
        }
        #endif
        .confirmationDialog(title, isPresented: $confirming, titleVisibility: .visible) {
            Button(title, role: .destructive, action: action)
        }
    }

    private var isEditing: Bool {
        #if os(iOS)
            editMode?.wrappedValue.isEditing == true
        #else
            false
        #endif
    }
}

extension View {
    func removeDownloadControl(_ title: LocalizedStringKey, id: String, isRemovable: Bool = true,
                               disabled: Bool = false, action: @escaping () -> Void) -> some View
    {
        modifier(RemoveDownloadControl(title: title, id: id, isRemovable: isRemovable,
                                       disabled: disabled, action: action))
    }
}
