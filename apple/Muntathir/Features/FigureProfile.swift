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

struct FigureProfile: View {
    @Environment(\.locale) private var locale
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
                if let age = figure.age {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Estimated age").font(.subheadline).foregroundStyle(.secondary)
                        Text(verbatim: formattedAge(age))
                    }
                    .accessibilityIdentifier("figure-age")
                }
            }
            NavigationLink(value: FigureRoute.tree(id)) {
                Label("Family tree", systemImage: "person.3")
            }
            .accessibilityIdentifier("figure-family-tree")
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
                                    Text("Show fewer laqabs")
                                } else {
                                    Text("Show more laqabs")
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
                Section("Parents") {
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
        .navigationTitle("Figures")
        .inlineNavigationTitle()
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
            // A route in the stack's path, like the family tree's, so the profile stays open when the window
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
