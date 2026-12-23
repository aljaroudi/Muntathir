import AVFoundation
import SwiftUI

struct PrayerGuideStep: Decodable {
    struct Phrase: Decodable {
        let text: String
        let recommended: Bool
    }

    let round: Int
    let label: String
    let recommended: Bool
    let from, to: Double
    let speakAt: Double?
    let phrases: [Phrase]

    /// The pack uses English labels as audio keys. Keep the localized literals visible to Xcode.
    var localizedLabel: LocalizedStringResource? {
        switch label {
        case "Stand": "Stand"
        case "Opening takbīr": "Opening takbīr"
        case "Recite al-Fātiḥah": "Recite al-Fātiḥah"
        case "Example sūrah · Al-Ikhlāṣ (112)": "Example sūrah · Al-Ikhlāṣ (112)"
        case "Takbīr": "Takbīr"
        case "Bow": "Bow"
        case "Stand upright": "Stand upright"
        case "First prostration": "First prostration"
        case "Sit upright": "Sit upright"
        case "Second prostration": "Second prostration"
        case "Sit after prostration": "Sit after prostration"
        case "Rise to stand": "Rise to stand"
        case "Qunūt": "Qunūt"
        case "Final tashahhud": "Final tashahhud"
        case "Salām": "Salām"
        case "Tashahhud": "Tashahhud"
        case "Prepare to rise": "Prepare to rise"
        case "Recite the four tasbīḥāt": "Recite the four tasbīḥāt"
        default: nil
        }
    }

    var labelText: Text {
        if let localizedLabel {
            Text(localizedLabel)
        } else {
            Text(verbatim: label)
        }
    }
}

struct PrayerGuideView: View {
    private let assets = AssetPackUpdates.shared.prayerGuide
    @State private var content: PrayerGuideContent?

    var body: some View {
        List {
            Section {
                NavigationLink {
                    WudhuGuideView()
                } label: {
                    Label("Wudhu", systemImage: "drop")
                }
                .accessibilityIdentifier("wudhu-guide")
            }
            if assets.state == .ready, let content {
                ForEach(PrayerName.allCases.filter(\.isPrayer)) { prayer in
                    if let steps = content.lessons[prayer.rawValue], !steps.isEmpty {
                        NavigationLink {
                            PrayerLessonView(prayer: prayer, steps: steps, content: content)
                        } label: {
                            Label(prayer.title, systemImage: prayer.symbol)
                        }
                    }
                }
            } else {
                download
            }
        }
        .navigationTitle("Learn to Pray")
        .task(id: assets.revision) { content = await assets.reader.content }
        .task { await assets.refresh() }
        .task { await assets.monitor() }
    }

    private var download: some View {
        ContentUnavailableView {
            Label("Learn to Pray", systemImage: AppTool.learnPrayer.symbol)
        } description: {
            switch assets.state {
            case .failed: Text("Unable to download. Please try again.")
            case .incompatible: Text("This download needs an update.")
            case .checking, .downloading, .ready: EmptyView()
            default: Text("Download the prayer lessons and recitations.")
            }
        } actions: {
            if assets.state == .downloading {
                AssetDownloadProgress(progress: assets.progress, preparing: assets.progress == nil)
                    .frame(maxWidth: 300)
            } else if assets.busy || assets.state == .checking || assets.state == .ready {
                ProgressView()
            } else {
                AssetDownloadButton(pack: "prayer-guide", retry: assets.state == .failed || assets.state == .incompatible) {
                    Task { await assets.download() }
                }
                .accessibilityIdentifier("prayer-guide-download")
            }
        }
    }
}

/// Settings → Downloads row for the `prayer-guide` pack, which installs with the app and can be removed.
struct PrayerGuideDownloadRow: View {
    private let assets = AssetPackUpdates.shared.prayerGuide

    var body: some View {
        switch assets.state {
        case .checking: ProgressView()
        case .downloading: AssetProgressBar(progress: assets.progress)
        case .ready:
            LabeledContent { AssetSizeText(bytes: assets.installedBytes) } label: { Text("Learn to Pray") }
                .removeDownloadControl("Remove download", id: "downloads-remove-prayer-guide") { Task { await assets.remove() } }
        default:
            LabeledContent {
                AssetDownloadButton(pack: "prayer-guide", retry: assets.state == .failed || assets.state == .incompatible) {
                    Task { await assets.download() }
                }
            } label: { Text("Learn to Pray") }
        }
    }
}

/// Audio session activation can block. Serialize them off the UI thread.
private actor PrayerAudioSession {
    static let shared = PrayerAudioSession()
    private var owner: UUID?

    func activate(_ id: UUID) throws {
        try Task.checkCancellation()
        #if os(iOS)
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .spokenAudio)
            try session.setActive(true)
        #endif
        owner = id
    }

    func deactivate(_ id: UUID) {
        guard owner == id else { return }
        owner = nil
        #if os(iOS)
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
    }
}

struct GuidePager<Page: View>: View {
    let count: Int
    @Binding var selection: Int
    @ViewBuilder let page: (Int) -> Page

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(0 ..< count, id: \.self) { index in
                    page(index)
                        .containerRelativeFrame([.horizontal, .vertical])
                        .accessibilityHidden(index != selection)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: Binding<Int?>(
            get: { selection },
            set: {
                if let value = $0, value != selection {
                    selection = value
                }
            }
        ))
        .safeAreaInset(edge: .bottom) {
            ProgressView(value: Double(selection + 1), total: Double(count))
                .frame(maxWidth: 240)
                .padding(8)
        }
    }
}

private struct PrayerLessonView: View {
    let prayer: PrayerName
    let steps: [PrayerGuideStep]
    let content: PrayerGuideContent
    @State private var timeline: PrayerTimeline?
    @State private var failed = false

    var body: some View {
        Group {
            if let timeline {
                PrayerPlayer(timeline: timeline)
            } else if failed {
                ContentUnavailableView("Arabic voice unavailable", systemImage: "speaker.slash")
            } else {
                ProgressView()
            }
        }
        .navigationTitle(prayer.title)
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .tabBar)
        #endif
            .task {
                guard timeline == nil else { return }
                do {
                    timeline = try await PrayerTimeline(steps: steps, content: content)
                } catch {
                    if !Task.isCancelled { failed = true }
                }
            }
    }
}

private struct PrayerPlayer: View {
    let timeline: PrayerTimeline
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var player = AVPlayer()
    @State private var playbackID: UUID?
    @State private var playing = false
    @State private var scrubbing = false
    @State private var position = 0.0
    @State private var missingVoice = false

    private var index: Int { timeline.index(at: position) }
    private var rounds: Int { timeline.segments.last?.step.round ?? 1 }
    private var finished: Bool { position >= timeline.duration }

    var body: some View {
        lesson
            .safeAreaInset(edge: .bottom, spacing: 0) { controls }
            .onAppear { player.replaceCurrentItem(with: AVPlayerItem(asset: timeline.audio)) }
            .task(id: playing && !scrubbing) {
                if playing, !scrubbing { await play() }
            }
        #if os(iOS)
            // A call, an alarm or another app's audio stops the voice. Pause the lesson with it, to go on from there.
            .task {
                let began = AVAudioSession.InterruptionType.began.rawValue
                for await type in NotificationCenter.default.notifications(named: AVAudioSession.interruptionNotification)
                    .map({ $0.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt })
                {
                    if type == began {
                        playing = false
                    }
                }
            }
        #endif
            .onChange(of: scenePhase) { _, phase in
                if phase != .active {
                    playing = false
                }
            }
            .onDisappear {
                playing = false
                player.pause()
                player.replaceCurrentItem(with: nil)
            }
            .alert("Arabic voice unavailable", isPresented: $missingVoice) {}
    }

    private var controls: some View {
        HStack(spacing: 12) {
            Button {
                if finished { position = 0 }
                playing.toggle()
            } label: {
                Label(playing ? "Pause" as LocalizedStringKey : "Play",
                      systemImage: playing ? "pause.fill" : finished ? "arrow.counterclockwise" : "play.fill")
                    .labelStyle(.iconOnly)
                    .font(.title2)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.space, modifiers: [])
            .accessibilityIdentifier("prayer-playback")

            Slider(value: $position, in: 0 ... timeline.duration) {
                Text("Prayer posture")
            } onEditingChanged: { editing in
                scrubbing = editing
                if finished, !editing { playing = false }
            }
            .labelsHidden()
            .accessibilityIdentifier("prayer-position")
            .accessibilityValue(timeline.segments[index].step.labelText)

            Text(Duration.seconds((position - timeline.duration).rounded(.down)).formatted(.time(pattern: .minuteSecond)))
                .monospacedDigit()
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .readingColumn()
        .background(.bar)
    }

    private func play() async {
        let id = UUID()
        playbackID = id
        defer {
            // A new seek may already have resumed playback while this task was suspended.
            if playbackID == id {
                player.pause()
                playbackID = nil
            }
            Task { await PrayerAudioSession.shared.deactivate(id) }
        }
        do {
            try await PrayerAudioSession.shared.activate(id)
            try Task.checkCancellation()
            let time = CMTime(seconds: position, preferredTimescale: 600)
            guard await player.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero) else {
                if !Task.isCancelled { playing = false }
                return
            }
            try Task.checkCancellation()
            player.play()
            while playing, !scrubbing {
                try await Task.sleep(for: .seconds(1.0 / 24))
                guard playing, !scrubbing else { return }
                if player.currentItem?.status == .failed { throw HadithDatabaseError.incompatible }
                position = min(timeline.duration, player.currentTime().seconds)
                if finished || player.timeControlStatus == .paused {
                    if timeline.duration - position < 0.05 { position = timeline.duration }
                    playing = false
                }
            }
        } catch {
            if !Task.isCancelled {
                playing = false
                missingVoice = true
            }
        }
    }

    /// The figure beside or above the step it demonstrates, whichever suits the window's shape and any fold.
    @ViewBuilder private var lesson: some View {
        let segment = timeline.segments[index]
        if #available(iOS 27.1, macOS 27.1, *) {
            ArrangementView {
                PrayerFigureView(time: segment.pose(at: position, reduceMotion: reduceMotion))
                    .splitArrangementLayoutRatio(minHorizontal: 0.35, idealHorizontal: 0.5, maxHorizontal: 0.6,
                                                 minVertical: 0.3, idealVertical: 0.53, maxVertical: 0.6)
            } secondary: {
                PrayerCaption(step: segment.step, rounds: rounds).id(index)
            }
            .arrangementViewStyle(.split)
        } else {
            GeometryReader { geometry in
                let wide = geometry.size.width > geometry.size.height
                // One layout value keeps the figure's identity, so it doesn't reload on rotation.
                let layout = wide ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
                // A short window keeps more room for the step under the bars.
                let share = verticalSizeClass == .compact ? 0.4 : 0.53
                layout {
                    PrayerFigureView(time: segment.pose(at: position, reduceMotion: reduceMotion))
                        .frame(width: wide ? geometry.size.width * share : nil,
                               height: wide ? nil : geometry.size.height * share)
                    Divider()
                    PrayerCaption(step: segment.step, rounds: rounds).id(index)
                }
                .frame(maxWidth: wide ? nil : 640)
                .frame(maxWidth: .infinity)
            }
        }
    }
}

private struct PrayerCaption: View {
    let step: PrayerGuideStep
    let rounds: Int
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiate

    private static let fatihah = (try? QuranDatabase().verses(surah: 1))?
        .map(\.text).joined(separator: " ۞ ") ?? ""

    private func phrases(for step: PrayerGuideStep) -> [PrayerGuideStep.Phrase] {
        switch step.label {
        case "Recite al-Fātiḥah":
            Self.fatihah.isEmpty ? [] : [.init(text: Self.fatihah, recommended: false)]
        default:
            step.phrases
        }
    }

    var body: some View {
        let spoken = phrases(for: step)
        return ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text("Rakʿah \(step.round) of \(rounds)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                step.labelText
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(step.recommended ? Color.secondary : .primary)
                    .underline(differentiate && step.recommended)
                    .accessibilityValue(step.recommended ? Text("Recommended") : Text("Obligatory"))
                if !spoken.isEmpty {
                    Text(recitation(spoken))
                        .font(.title.weight(.medium))
                        .lineSpacing(6)
                        .padding(.top, 6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .environment(\.layoutDirection, .rightToLeft)
                        .accessibilityRepresentation {
                            VStack {
                                ForEach(spoken.indices, id: \.self) { i in
                                    Text(verbatim: spoken[i].text)
                                        .accessibilityValue(spoken[i].recommended ? Text("Recommended") : Text("Obligatory"))
                                }
                            }
                        }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .readingColumn()
        }
        .frame(maxHeight: .infinity)
    }

    private func recitation(_ spoken: [PrayerGuideStep.Phrase]) -> AttributedString {
        var quote = AttributedString("«")
        for phrase in spoken {
            var span = AttributedString(phrase.text)
            if phrase.recommended {
                span.foregroundColor = .secondary
                if differentiate {
                    span.underlineStyle = .single
                }
            }
            quote += span
        }
        return quote + AttributedString("»")
    }
}
