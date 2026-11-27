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
                            ForEach(poems) { poem in
                                AdaptiveLink(route: .poem(poem.id)) {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(verbatim: poem.title).font(.headline)
                                        Text(verbatim: poem.authors.joined(separator: ", ")).font(.subheadline).foregroundStyle(.secondary)
                                    }.padding(.vertical, 4)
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

    private func wording(_ run: Poem.Run) -> String {
        showMarks ? run.text : ArabicDisplay.plain(run.text)
    }

    private struct Fragment {
        let index: Int
        let text: String
    }

    private var stanzas: [[Fragment]] {
        var result: [[Fragment]] = [[]]
        for (index, run) in edition.runs.enumerated() {
            for (part, text) in wording(run).components(separatedBy: "\n\n").enumerated() {
                if part > 0 {
                    result.append([])
                }
                result[result.count - 1].append(Fragment(index: index, text: text))
            }
        }
        return result
    }

    private func verse(_ fragments: [Fragment]) -> AttributedString {
        var verse = AttributedString()
        for fragment in fragments {
            let index = fragment.index
            let run = edition.runs[index]
            var part = AttributedString(fragment.text)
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
                Text(verbatim: poem.authors.joined(separator: ", "))
                    .font(.subheadline).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: verseAlignment)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                let paragraphs = stanzas
                ForEach(paragraphs.indices, id: \.self) { stanza in
                    let text = verse(paragraphs[stanza])
                    Group {
                        #if os(iOS)
                            PoemPassage(text: text, language: edition.language) { index in
                                selected = Selection(stanza: stanza, id: index)
                            }
                        #else
                            Text(text)
                                .readingText(arabic: Locale.Language(identifier: edition.language).languageCode?.identifier == "ar", hadith: true)
                                .multilineTextAlignment(verseAlignment == .leading ? .leading : .trailing)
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
                            Text(verbatim: note.body)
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

#if os(iOS)
    private struct PoemPassage: UIViewRepresentable {
        let text: AttributedString
        let language: String
        let select: (Int) -> Void
        @AppStorage("readingSizePercent") private var percent = 100
        @ScaledMetric(relativeTo: .body) private var bodySize = 17
        @ScaledMetric(relativeTo: .title2) private var arabicSize = 28

        func makeUIView(context: Context) -> UITextView {
            let view = UITextView()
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
            if view.attributedText != value {
                view.attributedText = value
            }
        }

        func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context _: Context) -> CGSize? {
            guard let width = proposal.width else { return nil }
            return uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        }

        func makeCoordinator() -> Coordinator {
            Coordinator(select: select)
        }

        final class Coordinator: NSObject, UITextViewDelegate {
            var select: (Int) -> Void
            init(select: @escaping (Int) -> Void) {
                self.select = select
            }

            func textView(_: UITextView, primaryActionFor textItem: UITextItem, defaultAction: UIAction) -> UIAction? {
                guard case let .link(url) = textItem.content, let index = Int(url.lastPathComponent) else { return defaultAction }
                return UIAction { _ in self.select(index) }
            }
        }
    }
#endif
