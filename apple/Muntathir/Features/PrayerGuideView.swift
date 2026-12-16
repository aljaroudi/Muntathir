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
}

struct PrayerGuideView: View {
    private let assets = AssetPackUpdates.shared.prayerGuide
    @State private var content: PrayerGuideContent?

    var body: some View {
        Group {
            if assets.state == .ready, let content {
                List(PrayerName.allCases.filter(\.isPrayer)) { prayer in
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
            default: Text("Download the lessons, recitations and 3D guide.")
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

/// Audio session activation and file loading can block. Serialize them off the UI thread.
private actor PrayerAudioSession {
    static let shared = PrayerAudioSession()
    private var owner: UUID?

    func prepare(_ url: URL, id: UUID) throws -> sending AVAudioPlayer {
        try Task.checkCancellation()
        let player = try AVAudioPlayer(contentsOf: url)
        #if os(iOS)
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .spokenAudio)
            try session.setActive(true)
        #endif
        owner = id
        player.prepareToPlay()
        return player
    }

    func deactivate(_ id: UUID) {
        guard owner == id else { return }
        owner = nil
        #if os(iOS)
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
    }
}

@MainActor private final class PrayerSpeech {
    private var player: AVAudioPlayer?
    private var playbackID: UUID?
    var isPlaying: Bool {
        player?.isPlaying == true
    }

    func play(_ url: URL?, shouldPlay: () -> Bool) async -> Bool {
        guard let url else { return false }
        let id = UUID()
        playbackID = id
        do {
            let prepared = try await PrayerAudioSession.shared.prepare(url, id: id)
            guard playbackID == id, !Task.isCancelled else {
                await PrayerAudioSession.shared.deactivate(id)
                return false
            }
            player = prepared
            // The lesson may have paused or moved into the background during preparation.
            if !shouldPlay() {
                pausedDuringSpeech = true
                return true
            }
            if prepared.play() {
                return true
            }
            stop()
            return false
        } catch {
            if playbackID == id {
                playbackID = nil
            }
            return false
        }
    }

    private var pausedDuringSpeech = false

    func pause() {
        guard let player, player.isPlaying || player.currentTime > 0 else { return }
        pausedDuringSpeech = true
        player.pause()
    }

    func resume() -> Bool {
        guard pausedDuringSpeech else { return true }
        guard player?.play() == true else { return false }
        pausedDuringSpeech = false
        return true
    }

    func stop() {
        pausedDuringSpeech = false
        player?.stop()
        player = nil
        guard let id = playbackID else { return }
        playbackID = nil
        Task { await PrayerAudioSession.shared.deactivate(id) }
    }
}

private struct PrayerLessonView: View {
    let prayer: PrayerName
    let steps: [PrayerGuideStep]
    let content: PrayerGuideContent
    @State private var index = 0
    @State private var poseTime = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiate
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var playing = false
    @State private var finished = false
    @State private var speech = PrayerSpeech()
    @State private var missingVoice = false
    private var step: PrayerGuideStep {
        steps[index]
    }

    private static let fatihah = (try? QuranDatabase().verses(surah: 1))?
        .map(\.text).joined(separator: " ۞ ") ?? ""

    private var spoken: [PrayerGuideStep.Phrase] {
        switch step.label {
        case "Recite al-Fātiḥah":
            Self.fatihah.isEmpty ? [] : [.init(text: Self.fatihah, recommended: false)]
        default:
            step.phrases
        }
    }

    /// The figure beside or above the step it demonstrates, whichever suits the window's shape and any fold.
    @ViewBuilder private var lesson: some View {
        if #available(iOS 27.1, macOS 27.1, *) {
            ArrangementView {
                figure
                    .splitArrangementLayoutRatio(minHorizontal: 0.35, idealHorizontal: 0.5, maxHorizontal: 0.6,
                                                 minVertical: 0.3, idealVertical: 0.46, maxVertical: 0.6)
            } secondary: {
                stepText
            }
            .arrangementViewStyle(.split)
        } else {
            GeometryReader { geometry in
                let wide = geometry.size.width > geometry.size.height
                // One layout value keeps the figure's identity, so it doesn't reload on rotation.
                let layout = wide ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
                // A short window keeps more room for the step under the bars.
                let share = verticalSizeClass == .compact ? 0.4 : 0.46
                layout {
                    figure
                        .frame(width: wide ? geometry.size.width * share : nil,
                               height: wide ? nil : geometry.size.height * share)
                    Divider()
                    stepText
                }
                .frame(maxWidth: wide ? nil : 640)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var figure: some View {
        PrayerFigureView(url: content.figureURL, time: poseTime)
    }

    private var stepText: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(LocalizedStringKey(step.label))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(step.recommended ? Color.secondary : .primary)
                    .underline(differentiate && step.recommended)
                    .accessibilityValue(step.recommended ? Text("Recommended") : Text("Obligatory"))
                if !spoken.isEmpty {
                    Text(recitation)
                        .font(.title.weight(.medium))
                        .lineSpacing(6)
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
        .id(index)
        .frame(maxHeight: .infinity)
    }

    @ViewBuilder private var controls: some View {
        Button("Back", systemImage: "chevron.backward") { move(to: index - 1) }
            .disabled(index == 0)
            .accessibilityIdentifier("prayer-step-back")
        Button(playing ? "Pause" as LocalizedStringKey : "Play", systemImage: playing ? "pause.fill" : "play.fill") {
            if finished {
                move(to: 0)
            }
            playing.toggle()
        }
        .accessibilityIdentifier("prayer-playback")
        let last = index == steps.count - 1
        Button(last ? "Done" as LocalizedStringKey : "Next", systemImage: last ? "checkmark" : "chevron.forward") {
            if last {
                dismiss()
            } else {
                move(to: index + 1)
            }
        }
        .accessibilityIdentifier("prayer-step-next")
    }

    var body: some View {
        lesson
            .task(id: index) { await playStep() }
            .onChange(of: playing) { _, active in
                if !active {
                    speech.pause()
                }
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
                speech.stop()
            }
            .alert("Arabic voice unavailable", isPresented: $missingVoice) {}
            // Controls stay under the step they drive, clear of the fold, or join the vertical bar.
            .bottomControls(status: Text("Rakʿah \(step.round) of \(steps.last?.round ?? 1)")) { controls }
            // The lesson is a task, so its controls stay in the vertical bar before the tab bar does.
            .prefersToolbarItems()
            .navigationTitle(prayer.title)
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private func move(to target: Int) {
        speech.stop()
        poseTime = playing ? steps[target].from : (steps[target].speakAt ?? steps[target].to)
        finished = false
        index = target
    }

    @MainActor private func playStep() async {
        do {
            try await waitForPlay()
            let recitationPose = step.speakAt ?? step.to
            try await animate(from: step.from, to: recitationPose)
            if step.from == step.to, spoken.isEmpty {
                try await animate(from: step.to, to: step.to, duration: 1)
            }
            while !spoken.isEmpty {
                let started = await speech.play(content.clipURL(for: step.label)) { playing && scenePhase == .active }
                try Task.checkCancellation()
                if started {
                    break
                }
                playing = false
                missingVoice = true
                try await waitForPlay()
            }
            while true {
                try await waitForPlay()
                guard speech.resume() else {
                    playing = false
                    missingVoice = true
                    continue
                }
                if !speech.isPlaying {
                    break
                }
                try await Task.sleep(for: .milliseconds(25))
            }
            try await animate(from: recitationPose, to: step.to)
            if index + 1 < steps.count {
                move(to: index + 1)
            } else {
                speech.stop()
                finished = true; playing = false
            }
        } catch { return }
    }

    private func waitForPlay() async throws {
        while !playing {
            try await Task.sleep(for: .milliseconds(20))
        }
        try Task.checkCancellation()
    }

    @MainActor private func animate(from: Double, to: Double, duration: Double? = nil) async throws {
        let length = duration ?? abs(to - from)
        var elapsed = 0.0
        while elapsed < length {
            try await waitForPlay()
            poseTime = reduceMotion ? to : from + (to - from) * elapsed / length
            let start = ContinuousClock.now
            try await Task.sleep(for: .milliseconds(16))
            if playing {
                let delta = start.duration(to: .now).components
                elapsed += Double(delta.seconds) + Double(delta.attoseconds) / 1e18
            }
        }
        try await waitForPlay()
        poseTime = to
    }

    private var recitation: AttributedString {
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
