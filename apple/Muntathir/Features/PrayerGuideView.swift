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
        case .downloading: ProgressView(value: assets.progress?.fractionCompleted)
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

private final class PrayerSpeech {
    private var player: AVAudioPlayer?
    var isPlaying: Bool {
        player?.isPlaying == true
    }

    func play(_ url: URL?) -> Bool {
        guard let url else { return false }
        do {
            #if os(iOS)
                let session = AVAudioSession.sharedInstance()
                try session.setCategory(.playback, mode: .spokenAudio)
                try session.setActive(true)
            #endif
            player = try AVAudioPlayer(contentsOf: url)
            return player?.play() == true
        } catch {
            return false
        }
    }

    private var pausedDuringSpeech = false

    func pause() {
        pausedDuringSpeech = isPlaying
        player?.pause()
    }

    func resume() {
        if pausedDuringSpeech {
            player?.play()
        }
        pausedDuringSpeech = false
    }

    func stop() {
        pausedDuringSpeech = false
        guard let player else { return }
        player.stop()
        self.player = nil
        #if os(iOS)
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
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

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                PrayerFigureView(url: content.figureURL, time: poseTime)
                    .frame(height: geometry.size.height * 0.46)
                Divider()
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
                }
                .id(index)
                .frame(maxHeight: .infinity)
            }
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 8) {
                HStack {
                    Button("Back") { move(to: index - 1) }
                        .disabled(index == 0)
                        .accessibilityIdentifier("prayer-step-back")
                    Spacer()
                    Button {
                        if finished {
                            move(to: 0)
                        }
                        playing.toggle()
                    } label: {
                        Image(systemName: playing ? "pause.fill" : "play.fill")
                            .frame(width: 44, height: 44)
                            .background(.tint.opacity(0.14), in: Circle())
                    }
                    .accessibilityLabel(playing ? Text("Pause") : Text("Play"))
                    .accessibilityIdentifier("prayer-playback")
                    Spacer()
                    Button {
                        if index == steps.count - 1 {
                            dismiss()
                        } else {
                            move(to: index + 1)
                        }
                    } label: {
                        Text(index == steps.count - 1 ? "Done" : "Next")
                    }
                }
                .controlSize(.large)
                Text("Rakʿah \(step.round) of \(steps.last?.round ?? 1)")
                    .monospacedDigit().font(.footnote).foregroundStyle(.secondary)
            }
            .padding(.horizontal).padding(.vertical, 8)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
            .background(.bar)
        }
        .task(id: index) { await playStep() }
        .onChange(of: playing) { _, active in
            if active {
                speech.resume()
            } else {
                speech.pause()
            }
        }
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
            if step.from == step.to && spoken.isEmpty {
                try await animate(from: step.to, to: step.to, duration: 1)
            }
            while !spoken.isEmpty && !speech.play(content.clipURL(for: step.label)) {
                playing = false
                missingVoice = true
                repeat {
                    try await Task.sleep(for: .milliseconds(150))
                } while !playing
            }
            while speech.isPlaying || !playing {
                try await Task.sleep(for: .milliseconds(25))
            }
            try await animate(from: recitationPose, to: step.to)
            if index + 1 < steps.count {
                move(to: index + 1)
            } else {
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
