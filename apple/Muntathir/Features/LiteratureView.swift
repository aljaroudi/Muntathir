import SwiftUI

struct LiteratureView: View {
    @State private var poems: [Poem]?
    @State private var failed = false

    var body: some View {
        Group {
            if failed {
                ContentUnavailableView("Literature unavailable", systemImage: "exclamationmark.triangle")
            } else if let poems {
                if poems.isEmpty {
                    ContentUnavailableView("No poems yet", systemImage: "text.book.closed")
                } else {
                    AdaptiveSplit(restorationKey: "literature", defaultSelection: poems.first.map { .poem($0.id) }) { selection in
                        AdaptiveList(selection: selection) {
                            ForEach(Poem.byAuthor(poems), id: \.byline) { group in
                                Section {
                                    ForEach(group.poems) { poem in
                                        AdaptiveLink(route: .poem(poem.id)) { Text(verbatim: poem.title) }
                                    }
                                } header: {
                                    Text(verbatim: group.byline)
                                }
                            }
                        }
                    }
                }
            } else {
                ProgressView()
            }
        }
        .navigationTitle("Literature")
        .task {
            do { poems = try await Poem.collection() }
            catch { failed = true }
        }
    }
}

struct PoemDestination: View {
    let id: String
    @State private var poem: Poem?
    @State private var failed = false

    var body: some View {
        Group {
            if let poem {
                PoemReader(poem: poem)
            } else if failed {
                ContentUnavailableView("Literature unavailable", systemImage: "exclamationmark.triangle")
            } else {
                ProgressView()
            }
        }
        .task(id: id) {
            poem = try? await Poem.collection().first { $0.id == id }
            failed = poem == nil
        }
    }
}

struct PoemReader: View {
    let poem: Poem
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var textSizePresented = false
    @State private var language = 0
    private struct Selection: Identifiable {
        let stanza: Int
        let id: Int
    }

    @State private var selected: Selection?
    @State private var figures: FigureLibrary?
    @State private var profile: String?
    @AppStorage("showArabicDiacritics") private var showMarks = true
    @Environment(\.locale) private var locale
    @Environment(\.layoutDirection) private var layoutDirection
    private var edition: Poem.Edition {
        poem.editions[language]
    }

    private var verseAlignment: Alignment {
        let rightToLeft = Locale.Language(identifier: edition.language).characterDirection == .rightToLeft
        return rightToLeft == (layoutDirection == .rightToLeft) ? .leading : .trailing
    }

    /// Room for the rule beside a speaker's lines.
    private func speakerInset(_ speaker: String?) -> CGFloat {
        speaker == nil ? 0 : 12
    }

    private var arabic: Bool {
        Locale.Language(identifier: edition.language).languageCode?.identifier == "ar"
    }

    #if !os(iOS)
        @State private var columnWidth: CGFloat?
        @AppStorage("readingSizePercent") private var percent = 100
        @ScaledMetric(relativeTo: .title2) private var arabicSize = 28

        /// Stretches each Arabic line with tatweel to the poem's widest line, as `readingText(arabic:hadith:)` sets it.
        private func justified(_ text: AttributedString, lines: [(text: String, inset: CGFloat)], inset: CGFloat) -> AttributedString {
            let size = arabicSize * CGFloat(min(160, max(80, percent))) / 100
            guard arabic, let columnWidth, let font = PlatformFont(name: "Lateef-Light", size: size) else { return text }
            let measure: (String) -> CGFloat = { NSAttributedString(string: $0, attributes: [.font: font]).size().width }
            let tiers = KashidaTiers.tiers(for: lines, width: columnWidth - 1, size: size, measure: measure)
            var result = text
            for insertion in Kashida.justify(String(text.characters), tiers: tiers, inset: inset, measure: measure).reversed() {
                let index = result.unicodeScalars.index(result.startIndex, offsetBy: insertion.offset)
                // The tatweel takes the attributes of the letter before it, so note links span the stretched word.
                result.unicodeScalars.insert(contentsOf: repeatElement(Kashida.tatweel, count: insertion.count), at: index)
            }
            return result
        }
    #endif

    private func wording(_ run: Poem.Run) -> String {
        showMarks ? run.text : ArabicDisplay.plain(run.text)
    }

    private struct Fragment {
        let index: Int
        let text: String
    }

    /// A paragraph of the poem, in one voice: the poet's, or a speaker's (لسان الحال).
    private struct Stanza {
        var speakerID: String?
        var fragments: [Fragment] = []

        var isBlank: Bool {
            fragments.allSatisfy { $0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        }
    }

    private var stanzas: [Stanza] {
        var result = [Stanza()]
        for (index, run) in edition.runs.enumerated() {
            for (part, text) in wording(run).components(separatedBy: "\n\n").enumerated() {
                if part > 0 {
                    result.append(Stanza(speakerID: run.speakerID))
                }
                // A new voice starts a new paragraph. Line breaks between voices stay with the one before.
                if run.speakerID != result[result.count - 1].speakerID,
                   !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                {
                    if result[result.count - 1].isBlank {
                        result[result.count - 1].speakerID = run.speakerID
                    } else {
                        result.append(Stanza(speakerID: run.speakerID))
                    }
                }
                result[result.count - 1].fragments.append(Fragment(index: index, text: text))
            }
        }
        return result
    }

    private func verse(_ fragments: [Fragment]) -> AttributedString {
        var verse = AttributedString()
        for (position, fragment) in fragments.enumerated() {
            let index = fragment.index
            let run = edition.runs[index]
            var text = Substring(fragment.text)
            // Paragraphs split at a change of voice; drop the line break left at either edge.
            if position == 0 {
                text = text.drop { $0.isNewline }
            }
            if position == fragments.count - 1 {
                while text.last?.isNewline == true {
                    text = text.dropLast()
                }
            }
            var part = AttributedString(text)
            if let first = edition.notes(for: run).first {
                part.link = URL(string: "poem-note:///\(index)")
                part.underlineStyle = .single
                part.foregroundColor = NoteInk.color(for: first, in: poem)
            }
            verse += part
        }
        return verse
    }

    var body: some View {
        List {
            Section {
                Text(verbatim: poem.byline)
                    .font(.subheadline).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: verseAlignment)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                if let description = edition.description {
                    Text(verbatim: description)
                        .font(.callout).foregroundStyle(.secondary)
                        .multilineTextAlignment(verseAlignment == .leading ? .leading : .trailing)
                        .frame(maxWidth: .infinity, alignment: verseAlignment)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
                let paragraphs = stanzas
                let verses = paragraphs.map { verse($0.fragments) }
                // Every line of the poem, so each stanza stretches to the same width.
                let lines = paragraphs.indices.flatMap { stanza in
                    String(verses[stanza].characters).components(separatedBy: "\n").map { line in
                        (text: line, inset: speakerInset(paragraphs[stanza].speakerID))
                    }
                }
                ForEach(paragraphs.indices, id: \.self) { stanza in
                    let text = verses[stanza]
                    let speaker = paragraphs[stanza].speakerID
                    let inset = speakerInset(speaker)
                    let opensPart = speaker != nil && (stanza == 0 || paragraphs[stanza - 1].speakerID != speaker)
                    VStack(alignment: verseAlignment.horizontal, spacing: 4) {
                        if opensPart, let person = poem.people.first(where: { $0.id == speaker }) {
                            speakerCaption(person)
                        }
                        Group {
                            #if os(iOS)
                                PoemPassage(text: text, language: edition.language, lines: lines, inset: inset) { index in
                                    selected = Selection(stanza: stanza, id: index)
                                }
                            #else
                                Text(justified(text, lines: lines, inset: inset))
                                    .readingText(arabic: arabic, hadith: true)
                                    .multilineTextAlignment(verseAlignment == .leading ? .leading : .trailing)
                                    .frame(maxWidth: .infinity, alignment: verseAlignment)
                                    .onGeometryChange(for: CGFloat.self) { $0.size.width + inset } action: { columnWidth = $0 }
                                    .environment(\.openURL, OpenURLAction { url in
                                        guard let index = Int(url.lastPathComponent) else { return .discarded }
                                        selected = Selection(stanza: stanza, id: index)
                                        return .handled
                                    })
                            #endif
                        }
                        .popover(item: Binding(get: {
                            selected?.stanza == stanza ? selected : nil
                        }, set: { value in
                            if selected?.stanza == stanza {
                                selected = value
                            }
                        })) { selection in
                            notes(at: selection.id)
                        }
                        .padding(verseAlignment == .leading ? .leading : .trailing, inset)
                        .overlay(alignment: verseAlignment) {
                            if let speaker {
                                // A quiet rule on the side the verse starts from marks the speaker's lines.
                                Rectangle().fill(speakerInk(speaker).opacity(0.5)).frame(width: 2)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: verseAlignment)
                }
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }

            if !poem.mentions.isEmpty {
                Section("People mentioned") {
                    ForEach(poem.mentions) { person in personView(person) }
                }
            }
            if let reciters = poem.reciters, !reciters.isEmpty {
                Section("Reciters") {
                    ForEach(reciters, id: \.self) { reciter in
                        if let url = reciter.url {
                            Link(destination: url) {
                                Label { Text(verbatim: reciter.name) } icon: { Image(systemName: "play.circle") }
                            }
                        } else {
                            Text(verbatim: reciter.name)
                        }
                    }
                }
            }
            if !edition.translator.isEmpty || !edition.source.isEmpty {
                Section {
                    if !edition.translator.isEmpty {
                        Text(verbatim: edition.translator)
                    }
//                    if !edition.source.isEmpty {
//                        Text(verbatim: edition.source)
//                    }
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
        }
        .readingBackground()
        .navigationTitle(poem.title)
        .task { figures = try? await FigureStore.shared.load().get() }
        .toolbar {
            ToolbarItemGroup(placement: .trailingBar) {
                if poem.editions.count > 1 {
                    Picker("Translation", selection: $language) {
                        ForEach(poem.editions.indices, id: \.self) { index in
                            let code = poem.editions[index].language
                            Text(verbatim: locale.localizedString(forIdentifier: code) ?? code).tag(index)
                        }
                    }
                    .pickerStyle(.menu)
                    .accessibilityIdentifier("poem-edition")
                }
                Menu {
                    ReadingSizeMenu(isPresented: $textSizePresented)
                    ArabicDiacriticsToggle()
                } label: {
                    Label("Reading options", systemImage: "textformat")
                }
                .accessibilityIdentifier("reading-options")
                .readingSizePresentation(isPresented: $textSizePresented, compact: sizeClass != .regular)
            }
        }
        .navigationDestination(item: $profile) { FigureDestination(id: $0) }
    }

    private func notes(at index: Int) -> some View {
        let run = edition.runs[index]
        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(verbatim: wording(run)).font(.headline)
                    Spacer()
                    Button("Done", systemImage: "xmark", role: .close) { selected = nil }
                        .labelStyle(.iconOnly)
                        .accessibilityIdentifier("close-poem-note")
                }
                ForEach(run.noteIDs ?? [], id: \.self) { id in
                    if let note = edition.notes[id] {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(note.kind.label).font(.caption).foregroundStyle(.secondary)
                            if !note.body.isEmpty {
                                Text(verbatim: note.body)
                            }
                            if let person = poem.people.first(where: { $0.id == note.personID }) {
                                personView(person, inNote: true)
                            }
                        }
                    }
                }
            }.frame(maxWidth: .infinity, alignment: .leading).padding()
        }
        .frame(idealWidth: 320, idealHeight: 240)
        .presentationDetents([.height(200), .medium, .large])
        .presentationDragIndicator(.visible)
        .presentationCompactAdaptation(.sheet)
    }

    private func speakerInk(_ personID: String) -> Color {
        poem.people.first { $0.id == personID }?.figureID == "husayn-ibn-ali" ? NoteInk.husayn : NoteInk.person
    }

    /// «بلسان حال …» above a part of the poem spoken in someone's voice.
    @ViewBuilder private func speakerCaption(_ person: Poem.Person) -> some View {
        let name = person.figureID.map { figures?.byID[$0]?.title(locale) ?? $0 } ?? person.name ?? person.id
        let caption = Text("In the voice of \(name)").font(.caption.weight(.medium)).foregroundStyle(speakerInk(person.id))
        if let id = person.figureID {
            Button { profile = id } label: { caption }
                .buttonStyle(.plain)
                .accessibilityIdentifier("poem-speaker-" + id)
        } else {
            caption
        }
    }

    @ViewBuilder private func personView(_ person: Poem.Person, inNote: Bool = false) -> some View {
        if let id = person.figureID {
            let title = figures?.byID[id]?.title(locale) ?? id
            if !inNote {
                NavigationLink(value: FigureRoute.profile(id)) { Text(verbatim: title) }
                    .accessibilityIdentifier("poem-mentioned-" + id)
            } else {
                Button(title) {
                    selected = nil
                    profile = id
                }
                .accessibilityIdentifier("poem-figure-" + id)
            }
        } else {
            Text(verbatim: person.name ?? person.id)
        }
    }
}

/// Note text colors: low-chroma inks close to the text color, so a noted phrase never reads as a highlight.
/// Notes about Imam al-Husayn are red. The literature editor uses the same values.
private enum NoteInk {
    static let person = ink(light: 0x1F4E79, dark: 0xA9C8EA)
    static let meaning = ink(light: 0x6B4E16, dark: 0xE6CC94)
    static let general = ink(light: 0x4B5563, dark: 0xBAC2CC)
    static let husayn = ink(light: 0xB3261E, dark: 0xF28B82)

    static func color(for note: Poem.Note, in poem: Poem) -> Color {
        if poem.figureID(of: note) == "husayn-ibn-ali" {
            return husayn
        }
        switch note.kind {
        case .person: return person
        case .meaning: return meaning
        case .general: return general
        }
    }

    /// Built once so unchanged attributed text compares equal across view updates.
    private static func ink(light: UInt32, dark: UInt32) -> Color {
        func rgb(_ value: UInt32) -> PlatformColor {
            PlatformColor(red: CGFloat(value >> 16 & 0xFF) / 255, green: CGFloat(value >> 8 & 0xFF) / 255,
                          blue: CGFloat(value & 0xFF) / 255, alpha: 1)
        }
        #if os(macOS)
            return Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? rgb(dark) : rgb(light) })
        #else
            return Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? rgb(dark) : rgb(light) })
        #endif
    }
}

private extension Poem.Note.Kind {
    var label: LocalizedStringKey {
        switch self {
        case .person: "Person"
        case .meaning: "Word meaning"
        case .general: "General note"
        }
    }
}

/// Every stanza of a poem shares its tiers; work them out once per width and text size.
@MainActor private enum KashidaTiers {
    private static var last: (key: String, tiers: [CGFloat])?

    static func tiers(for lines: [(text: String, inset: CGFloat)], width: CGFloat, size: CGFloat, measure: (String) -> CGFloat) -> [CGFloat] {
        let key = "\(width) \(size) " + lines.map { "\($0.inset) \($0.text)" }.joined(separator: "\n")
        if let last, last.key == key {
            return last.tiers
        }
        let tiers = Kashida.tiers(for: lines, width: width, measure: measure)
        last = (key, tiers)
        return tiers
    }
}

#if os(iOS)
    private extension NSAttributedString.Key {
        /// Marks tatweels added to justify a line, so copying leaves them out.
        static let kashida = NSAttributedString.Key("MuntathirKashida")
    }

    private struct PoemPassage: UIViewRepresentable {
        let text: AttributedString
        let language: String
        /// Every line of the poem; the widest that fits sets the width each line stretches to.
        let lines: [(text: String, inset: CGFloat)]
        /// How far a speaker's rule indents this passage from the column's edge.
        let inset: CGFloat
        let select: (Int) -> Void
        @AppStorage("readingSizePercent") private var percent = 100
        @ScaledMetric(relativeTo: .body) private var bodySize = 17
        @ScaledMetric(relativeTo: .title2) private var arabicSize = 28

        func makeUIView(context: Context) -> UITextView {
            let view = PoemTextView()
            view.isEditable = false
            view.isScrollEnabled = false
            view.backgroundColor = .clear
            view.textContainerInset = .zero
            view.textContainer.lineFragmentPadding = 0
            view.linkTextAttributes = [:]
            view.delegate = context.coordinator
            return view
        }

        func updateUIView(_ view: UITextView, context: Context) {
            context.coordinator.select = select
            render(view, context.coordinator)
        }

        private func render(_ view: UITextView, _ coordinator: Coordinator) {
            let locale = Locale.Language(identifier: language)
            let arabic = locale.languageCode?.identifier == "ar"
            let size = (arabic ? arabicSize : bodySize) * CGFloat(min(160, max(80, percent))) / 100
            let font = (arabic ? UIFont(name: "Lateef-Light", size: size) : nil) ?? .systemFont(ofSize: size)
            let paragraph = NSMutableParagraphStyle()
            paragraph.baseWritingDirection = locale.characterDirection == .rightToLeft ? .rightToLeft : .leftToRight
            paragraph.alignment = locale.characterDirection == .rightToLeft ? .right : .left
            paragraph.lineSpacing = max(0, size * 1.75 - font.lineHeight)
            var styled = text
            for run in text.runs {
                styled[run.range].uiKit.foregroundColor = run.foregroundColor.map { UIColor($0) } ?? .label
                if run.link != nil {
                    styled[run.range].uiKit.underlineStyle = .single
                }
            }
            let value = NSMutableAttributedString(attributedString: NSAttributedString(styled))
            value.addAttributes([.font: font, .paragraphStyle: paragraph], range: NSRange(location: 0, length: value.length))
            if arabic, let width = coordinator.width {
                if coordinator.source != value || coordinator.justifiedWidth != width {
                    coordinator.source = value.copy() as? NSAttributedString
                    coordinator.justifiedWidth = width
                    coordinator.justified = justify(value, font: font, width: width)
                }
                if let justified = coordinator.justified, view.attributedText != justified {
                    view.attributedText = justified
                }
            } else if view.attributedText != value {
                view.attributedText = value
            }
        }

        /// Stretches each line with tatweel to the poem's widest line that fits the column.
        private func justify(_ value: NSAttributedString, font: UIFont, width: CGFloat) -> NSAttributedString {
            let measure: (String) -> CGFloat = { NSAttributedString(string: $0, attributes: [.font: font]).size().width }
            // A point of slack, so rounding never pushes a stretched line onto a second row.
            let tiers = KashidaTiers.tiers(for: lines, width: width + inset - 1, size: font.pointSize, measure: measure)
            let string = value.string
            let result = NSMutableAttributedString(attributedString: value)
            for insertion in Kashida.justify(string, tiers: tiers, inset: inset, measure: measure).reversed() {
                let index = string.unicodeScalars.index(string.unicodeScalars.startIndex, offsetBy: insertion.offset)
                let location = index.utf16Offset(in: string)
                // The tatweel takes the attributes of the letter before it, so note links span the stretched word.
                var attributes = value.attributes(at: max(0, location - 1), effectiveRange: nil)
                attributes[.kashida] = true
                let tatweels = String(repeating: Character(Kashida.tatweel), count: insertion.count)
                result.insert(NSAttributedString(string: tatweels, attributes: attributes), at: location)
            }
            return result
        }

        func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
            guard let width = proposal.width else { return nil }
            if width.isFinite, context.coordinator.width != width {
                context.coordinator.width = width
                render(uiView, context.coordinator)
            }
            return uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        }

        func makeCoordinator() -> Coordinator {
            Coordinator(select: select)
        }

        final class Coordinator: NSObject, UITextViewDelegate {
            var select: (Int) -> Void
            /// The width SwiftUI last laid the passage out at, and the justified text cached for it.
            var width: CGFloat?
            var source: NSAttributedString?
            var justifiedWidth: CGFloat?
            var justified: NSAttributedString?
            init(select: @escaping (Int) -> Void) {
                self.select = select
            }

            func textView(_: UITextView, primaryActionFor textItem: UITextItem, defaultAction: UIAction) -> UIAction? {
                guard case let .link(url) = textItem.content, let index = Int(url.lastPathComponent) else { return defaultAction }
                return UIAction { _ in self.select(index) }
            }
        }
    }

    /// Copies the verse as written, without the tatweels added to justify it.
    private final class PoemTextView: UITextView {
        override func copy(_: Any?) {
            guard let attributedText, selectedRange.length > 0 else { return }
            let selection = attributedText.attributedSubstring(from: selectedRange)
            var text = ""
            selection.enumerateAttribute(.kashida, in: NSRange(location: 0, length: selection.length)) { value, range, _ in
                if value == nil {
                    text += (selection.string as NSString).substring(with: range)
                }
            }
            UIPasteboard.general.string = text
        }
    }
#endif
