import ImageIO
import SwiftUI

extension Figure.NameKind {
    var label: LocalizedStringKey {
        switch self {
        case .personal: "Personal names"
        case .full: "Name"
        case .surname: "Surnames"
        case .kunya: "Kunyas"
        case .laqab: "Laqabs"
        case .nisba: "Nisbas"
        case .nickname: "Nicknames"
        case .title: "Titles"
        }
    }
}

extension FigureLibrary.SiblingDegree {
    var label: LocalizedStringKey {
        switch self {
        case .full: "Full siblings"
        case .half: "Half-siblings"
        case .unknown: "Siblings"
        }
    }
}

enum FigureArtwork {
    private static let filenames: [String: String] = {
        guard let url = Bundle.main.url(forResource: "figure-artwork", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([String: String].self, from: data)) ?? [:]
    }()

    static func url(for id: String) -> URL? {
        filenames[id].flatMap { Bundle.main.url(forResource: $0, withExtension: nil) }
    }

    @concurrent static func load(_ url: URL, thumbnail: Bool = false) async -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        if thumbnail {
            return CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: 240,
                kCGImageSourceShouldCacheImmediately: true,
            ] as CFDictionary)
        }
        return CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
    }
}

private struct FigureHeader: ViewModifier {
    let id: String
    @State private var offset: CGFloat = 0
    @State private var image: CGImage?
    @State private var artworkWidth: CGFloat?

    func body(content: Content) -> some View {
        if let url = FigureArtwork.url(for: id) {
            GeometryReader { pane in
                let height = (artworkWidth ?? pane.size.width) * 9 / 16
                let titleTop = max(pane.safeAreaInsets.top, height - min(88, height * 0.38))
                content
                    .scrollContentBackground(.hidden)
                    .contentMargins(.top, image == nil ? pane.safeAreaInsets.top : titleTop, for: .scrollContent)
                    .onScrollGeometryChange(for: CGFloat.self) {
                        min(height, $0.contentOffset.y + $0.contentInsets.top)
                    } action: { _, value in offset = value }
                    .background(alignment: .top) {
                        if let image {
                            Image(decorative: image, scale: 1)
                                .resizable()
                                .frame(height: height)
                                .mask {
                                    LinearGradient(stops: [
                                        .init(color: .black, location: 0.48),
                                        .init(color: .black.opacity(0.22), location: 0.8),
                                        .init(color: .clear, location: 1),
                                    ], startPoint: .top, endPoint: .bottom)
                                }
                                .offset(y: -offset)
                                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { artworkWidth = $0 }
                                .ignoresSafeArea(.container, edges: .horizontal)
                                .allowsHitTesting(false)
                        }
                    }
                    .background(Color.groupedBackground)
                    .overlay(alignment: .top) {
                        if image != nil, offset < height {
                            LinearGradient(colors: [.groupedBackground.opacity(0.8), .clear],
                                           startPoint: .top, endPoint: .bottom)
                                .frame(height: pane.safeAreaInsets.top)
                                .ignoresSafeArea(.container, edges: .horizontal)
                                .allowsHitTesting(false)
                        }
                    }
                    .ignoresSafeArea(.container, edges: .top)
                    .navigationTitle(image == nil || offset >= height ? LocalizedStringKey("Figures") : "")
                    .task(id: url) {
                        image = await FigureArtwork.load(url)
                    }
            }
        } else {
            content.navigationTitle("Figures")
        }
    }
}

struct FigureProfile: View {
    @Environment(\.locale) private var locale
    @Environment(AppModel.self) private var model
    @State private var laqabsExpanded = false
    let figure: Figure
    let library: FigureLibrary

    var body: some View {
        let id = figure.id
        let parents = library.parents[id, default: []]
        let primary = parents.filter(\.isDefault)
        let siblings = library.siblings(of: id, account: primary.count == 1 ? primary.first : nil)
        let title = figure.title(locale)
        let fullName = figure.names(.full, locale: locale).first { !$0.isEmpty && $0 != title }
        let birthplace = figure.birthPlace.flatMap { Figure.localized($0, locale) }
        let deathplace = figure.deathPlace.flatMap { Figure.localized($0, locale) }
        List {
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: title).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                if let fullName {
                    Text(verbatim: fullName).font(.title3).foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 8)
            .listRowBackground(Color.clear)
            Section {
                lifeEvent("Birth", dates: figure.birthDates, place: birthplace)
                lifeEvent("Death", dates: figure.deathDates, place: deathplace)
                if figure.id == "muhammad-al-mahdi" {
                    TimelineView(.everyMinute) { context in
                        let day = model.engine.resolve(context.date)
                        ageRow(figure.age(on: DateComponents(year: day.month.year, month: day.month.month, day: day.day)))
                    }
                } else {
                    ageRow(figure.age)
                }
            }
            ForEach(Figure.NameKind.allCases.filter { $0 != .personal }, id: \.self) { kind in
                let names = Array(Set(figure.names(kind, locale: locale).filter { kind != .full || ($0 != title && $0 != fullName) })).sorted()
                let hasMoreLaqabs = kind == .laqab && names.count > 3
                if !names.isEmpty {
                    Section(kind.label) {
                        ForEach(names.prefix(hasMoreLaqabs && !laqabsExpanded ? 3 : names.count), id: \.self) { name in
                            Text(verbatim: name)
                        }
                        if hasMoreLaqabs {
                            Button {
                                withAnimation { laqabsExpanded.toggle() }
                            } label: {
                                if laqabsExpanded {
                                    Text("Show less")
                                } else {
                                    Text("Show more")
                                }
                            }
                        }
                    }
                }
            }
            if let notes = figure.notes.flatMap({ Figure.localized($0, locale) }) {
                Section("Notes") { Text(verbatim: notes) }
            }
            if !parents.isEmpty {
                Section("Lineage") {
                    if !primary.isEmpty {
                        NavigationLink(value: FigureRoute.ancestors(id)) {
                            Text(library.lineage(of: id, locale: locale) ?? String(localized: "Ancestors"))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .accessibilityIdentifier("figure-ancestors")
                    }
                    ForEach(parents) { claim in
                        relative(claim.fatherId, role: "Father")
                        relative(claim.motherId, role: "Mother")
                    }
                }
            }
            let unions = library.partners[id, default: []]
            if !unions.isEmpty {
                Section("Spouses") {
                    ForEach(unions) { union in
                        relative(union.partnerIds.first { $0 != id })
                    }
                }
            }
            ForEach(FigureLibrary.SiblingDegree.allCases, id: \.self) { degree in
                if let people = siblings[degree] {
                    Section(degree.label) {
                        ForEach(people) { person in relative(person.id) }
                    }
                }
            }
            ForEach(library.childGroups(of: id), id: \.firstID) { claims in
                Section {
                    ForEach(claims) { claim in relative(claim.childId) }
                } header: {
                    if let other = claims.first?.otherParent(of: id), let person = library.byID[other] {
                        Text("Children with \(person.title(locale))")
                    } else {
                        Text("Children")
                    }
                }
            }
            let defaultChildIDs = Set(library.childGroups(of: id).flatMap { $0.map(\.id) })
            let otherClaims = library.children[id, default: []].filter { !defaultChildIDs.contains($0.id) }
            if !otherClaims.isEmpty {
                Section("Other parentage reports") {
                    ForEach(otherClaims) { claim in
                        VStack(alignment: .leading, spacing: 6) {
                            relative(claim.childId)
                            relative(claim.otherParent(of: id), role: "Other parent")
                        }
                    }
                }
            }
            if let events = library.events[id] {
                Section("Related observances") {
                    ForEach(events) { event in
                        VStack(alignment: .leading) {
                            Text(verbatim: event.title(locale: locale))
                            Text(verbatim: FigureDateView.hijriDay(event.day, month: event.month, locale: locale))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .accessibilityIdentifier("figure-profile-\(id)")
        .readingListColumn()
        .modifier(FigureHeader(id: id))
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func ageRow(_ age: DateComponents?) -> some View {
        if let age {
            VStack(alignment: .leading, spacing: 4) {
                Text("Estimated age").font(.subheadline).foregroundStyle(.secondary)
                Text(verbatim: formattedAge(age))
            }
            .accessibilityIdentifier("figure-age")
        }
    }

    private func formattedAge(_ age: DateComponents) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        let formatter = DateComponentsFormatter()
        formatter.calendar = calendar
        formatter.allowedUnits = (age.month ?? 0) == 0 ? [.year] : [.year, .month]
        formatter.maximumUnitCount = 2
        formatter.unitsStyle = .full
        return formatter.string(from: age) ?? (age.year ?? 0).formatted(.number.locale(locale))
    }

    @ViewBuilder
    private func relative(_ id: String?, role: LocalizedStringKey? = nil) -> some View {
        if let id, let person = library.byID[id] {
            // A route in the stack's path, so the profile stays open when the window
            // changes size and the split hands its path over.
            NavigationLink(value: FigureRoute.profile(id)) {
                if let role {
                    VStack(alignment: .leading) {
                        Text(role).font(.subheadline).foregroundStyle(.secondary)
                        Text(verbatim: person.title(locale))
                    }
                } else {
                    Text(verbatim: person.title(locale))
                }
            }
            .accessibilityIdentifier("figure-relative-\(id)")
        }
    }

    @ViewBuilder
    private func lifeEvent(_ label: LocalizedStringKey, dates: [FigureDate], place: String?) -> some View {
        if !dates.isEmpty || place != nil {
            VStack(alignment: .leading, spacing: 6) {
                Text(label).font(.headline)
                ForEach(Array(dates.enumerated()), id: \.offset) { _, date in FigureDateView(date: date) }
                if let place {
                    Text(verbatim: place).foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 4)
        }
    }
}

extension [FigureParentage] {
    var firstID: String? {
        first?.id
    }
}

struct FigureAncestors: View {
    @Environment(\.locale) private var locale
    @ScaledMetric(relativeTo: .body) private var cardWidth: CGFloat = 154
    private let gap: CGFloat = 16
    let id: String
    let library: FigureLibrary

    var body: some View {
        let rows = library.ancestors(of: id)
        GeometryReader { geometry in
            ScrollView([.horizontal, .vertical]) {
                VStack(alignment: .leading, spacing: 0) {
                    if let root = library.byID[id] {
                        Text(verbatim: root.title(locale))
                            .font(.headline).multilineTextAlignment(.center)
                            .padding(12).frame(width: cardWidth)
                            .background(.tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                            .accessibilityAddTraits(.isHeader)
                    }
                    ForEach(rows.indices, id: \.self) { depth in
                        generation(rows[depth])
                    }
                }
                .padding()
                .frame(minWidth: geometry.size.width)
            }
        }
        .navigationTitle("Ancestors")
    }

    private func generation(_ row: [FigureLibrary.Ancestor]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Path { path in
                for ancestor in row {
                    let from = CGFloat(ancestor.childColumn) * (cardWidth + gap) + cardWidth / 2
                    let to = CGFloat(ancestor.column) * (cardWidth + gap) + cardWidth / 2
                    path.move(to: CGPoint(x: from, y: 0))
                    path.addLine(to: CGPoint(x: from, y: 14))
                    path.addLine(to: CGPoint(x: to, y: 14))
                    path.addLine(to: CGPoint(x: to, y: 28))
                }
            }
            .stroke(.secondary.opacity(0.5), lineWidth: 2)
            .flipsForRightToLeftLayoutDirection(true)
            .frame(width: cardWidth + CGFloat(row.last?.column ?? 0) * (cardWidth + gap), height: 28)
            HStack(spacing: gap) {
                ForEach(row.indices, id: \.self) { index in
                    let ancestor = row[index]
                    let previous = index == 0 ? -1 : row[index - 1].column
                    node(ancestor.person, role: ancestor.isMother ? "Mother" : "Father")
                        .frame(width: cardWidth)
                        .padding(.leading, CGFloat(ancestor.column - previous - 1) * (cardWidth + gap))
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func node(_ person: Figure, role: LocalizedStringKey) -> some View {
        NavigationLink(value: FigureRoute.profile(person.id)) {
            VStack(alignment: .leading, spacing: 4) {
                Text(role).font(.caption).foregroundStyle(.secondary)
                Text(verbatim: person.title(locale)).font(.body.weight(.medium))
                    .foregroundStyle(.tint).multilineTextAlignment(.leading)
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 14))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("ancestor-\(person.id)")
    }
}
