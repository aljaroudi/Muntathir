import SwiftUI

/// A generation is relative to the entry profile. A relative can occur on more
/// than one tier when two lines of a family meet at different generations.
private struct TreePerson: Hashable, Identifiable {
    let person: String
    let tier: Int
    var id: Self {
        self
    }
}

private struct TreeFamily: Hashable {
    let parents: [String]
    let tier: Int
}

private struct FamilyChart {
    var rows: [Int: [String]] = [:]
    var families: [TreeFamily] = []
    var children: [TreeFamily: [String]] = [:]

    mutating func add(_ person: TreePerson) {
        if !rows[person.tier, default: []].contains(person.person) {
            rows[person.tier, default: []].append(person.person)
        }
    }

    mutating func add(parents: [String], tier: Int, child: String? = nil) {
        guard !parents.isEmpty else { return }
        let family = TreeFamily(parents: parents.sorted(), tier: tier)
        if !families.contains(family) {
            families.append(family)
        }
        for parent in parents {
            add(TreePerson(person: parent, tier: tier))
        }
        if let child {
            add(TreePerson(person: child, tier: tier + 1))
            if !children[family, default: []].contains(child) {
                children[family, default: []].append(child)
            }
        }
    }

    /// Align each generation to its visible parent families. A narrow descendant
    /// branch then stays under its parents as collateral branches grow beside it.
    var rowOffsets: [Int: CGFloat] {
        var offsets: [Int: CGFloat] = [:]
        for tier in rows.keys.sorted() {
            guard let parents = rows[tier - 1], let people = rows[tier] else { continue }
            var shifts: [CGFloat] = []
            for family in families where family.tier == tier - 1 {
                let from = family.parents.compactMap { parents.firstIndex(of: $0) }
                let to = children[family, default: []].compactMap { people.firstIndex(of: $0) }
                guard !from.isEmpty, !to.isEmpty else { continue }
                let parentCenter = CGFloat(from.reduce(0, +)) / CGFloat(from.count)
                let childCenter = CGFloat(to.reduce(0, +)) / CGFloat(to.count)
                shifts.append(parentCenter - childCenter)
            }
            offsets[tier] = offsets[tier - 1, default: 0] + (shifts.sorted().dropFirst(shifts.count / 2).first ?? 0)
        }
        let minimum = min(offsets.values.min() ?? 0, 0)
        return rows.mapValues { _ in CGFloat.zero }.merging(offsets) { _, new in new }.mapValues { $0 - minimum }
    }
}

struct FigureFamilyTree: View {
    @Environment(\.locale) private var locale
    @ScaledMetric(relativeTo: .body) private var cardWidth = 126.0
    @State private var selected: TreePerson
    @State private var ancestors: [TreePerson]
    @State private var descendants: [TreePerson]
    @State private var spouses: [TreePerson] = []
    @State private var choices: [String: String] = [:]

    let originalID: String
    let library: FigureLibrary

    init(originalID: String, library: FigureLibrary) {
        self.originalID = originalID
        self.library = library
        let origin = TreePerson(person: originalID, tier: 0)
        _selected = State(initialValue: origin)
        let reports = library.parents[originalID, default: []].filter(\.isDefault)
        let parents = reports.count == 1 ? reports[0].parentIDs : []
        _ancestors = State(initialValue: [origin] + parents.map { TreePerson(person: $0, tier: -1) })
        let children = library.childGroups(of: originalID).flatMap(\.self)
        _descendants = State(initialValue: [origin] + children.compactMap {
            library.childGroups(of: $0.childId).isEmpty ? nil : TreePerson(person: $0.childId, tier: 1)
        })
    }

    private var chart: FamilyChart {
        var result = FamilyChart()
        result.add(TreePerson(person: originalID, tier: 0))
        // Only follow requests reachable from the entry figure under the selected accounts.
        var visited: Set<TreePerson> = []
        var queue = [TreePerson(person: originalID, tier: 0)]
        while let node = queue.popLast() {
            guard visited.insert(node).inserted else { continue }
            if ancestors.contains(node) {
                let reports = library.parents[node.person, default: []].filter(\.isDefault)
                if let report = reports.count == 1 ? reports.first : reports.first(where: { $0.id == choices[node.person] }) {
                    result.add(parents: report.parentIDs, tier: node.tier - 1, child: node.person)
                    queue += report.parentIDs.map { TreePerson(person: $0, tier: node.tier - 1) }
                }
            }
            if descendants.contains(node) {
                for claim in library.childGroups(of: node.person, choices: choices).joined() {
                    result.add(parents: claim.parentIDs, tier: node.tier, child: claim.childId)
                    queue.append(TreePerson(person: claim.childId, tier: node.tier + 1))
                    queue += claim.parentIDs.map { TreePerson(person: $0, tier: node.tier) }
                }
            }
            if spouses.contains(node) {
                for union in library.partners[node.person, default: []] where union.status == .accepted {
                    result.add(parents: union.partnerIds, tier: node.tier)
                    queue += union.partnerIds.map { TreePerson(person: $0, tier: node.tier) }
                }
            }
        }
        return result
    }

    var body: some View {
        let graph = chart
        let offsets = graph.rowOffsets
        ScrollViewReader { scroll in
            GeometryReader { viewport in
                ScrollView([.horizontal, .vertical]) {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(graph.rows.keys.sorted(), id: \.self) { tier in
                            HStack(alignment: .center, spacing: 18) {
                                ForEach(graph.rows[tier, default: []], id: \.self) { id in
                                    node(TreePerson(person: id, tier: tier))
                                }
                            }
                            .padding(.leading, offsets[tier, default: 0] * (cardWidth + 34))
                            let count = graph.families.filter { $0.tier == tier }.count
                            if count > 0 {
                                Color.clear.frame(height: 32 + CGFloat(count) * 14)
                            }
                        }
                    }
                    .padding(24)
                    .backgroundPreferenceValue(TreeBounds.self) { anchors in
                        GeometryReader { proxy in
                            connections(graph, anchors: anchors, proxy: proxy)
                                .stroke(.secondary, style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
                        }.accessibilityHidden(true).allowsHitTesting(false)
                    }
                    .frame(minWidth: viewport.size.width, minHeight: viewport.size.height)
                }
                .onAppear { scroll.scrollTo(selected, anchor: .center) }
            }
            .safeAreaInset(edge: .bottom) { controls(scroll) }
        }
        .navigationTitle("Family tree")
        .inlineNavigationTitle()
    }

    private func node(_ node: TreePerson) -> some View {
        let active = node == selected
        let reports = library.parents[node.person, default: []].filter(\.isDefault)
        let report = reports.count == 1 ? reports.first : reports.first { $0.id == choices[node.person] }
        let mother = report?.motherId.flatMap { library.byID[$0]?.title(locale) }
        return Button { selected = node } label: {
            VStack(spacing: 4) {
                Text(verbatim: library.byID[node.person]?.title(locale) ?? node.person)
                    .font(.subheadline.weight(active ? .bold : .semibold))
                if let mother {
                    Text("Mother: \(mother)").font(.caption2).foregroundStyle(.secondary)
                }
            }
            .multilineTextAlignment(.center)
            .frame(width: cardWidth, alignment: .center)
            .padding(.horizontal, 8).frame(minHeight: 44).padding(.vertical, 5)
            .background(active ? Color.accentColor.opacity(0.18) : Color.secondary.opacity(0.08), in: .rect(cornerRadius: 10))
            .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(active ? Color.accentColor : Color.secondary.opacity(0.3)) }
        }
        .buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityIdentifier("family-node-\(node.person)")
        .anchorPreference(key: TreeBounds.self, value: .bounds) { [node: $0] }.id(node)
    }

    private func controls(_ scroll: ScrollViewProxy) -> some View {
        let reports = library.parents[selected.person, default: []].filter(\.isDefault)
        return VStack(spacing: 5) {
            Text(verbatim: library.byID[selected.person]?.title(locale) ?? selected.person).font(.headline)
            HStack {
                if !reports.isEmpty {
                    if reports.count > 1 {
                        Menu("Choose a parentage report") {
                            ForEach(reports) { report in
                                Button(report.parentIDs.compactMap { library.byID[$0]?.title(locale) }.joined(separator: " / ")) {
                                    choices[selected.person] = report.id
                                    expand(&ancestors, scroll: scroll)
                                }
                            }
                        }
                    } else {
                        Button("Parents") { expand(&ancestors, scroll: scroll) }.disabled(ancestors.contains(selected))
                    }
                }
                if !library.childGroups(of: selected.person, choices: choices).isEmpty {
                    Button("Children") { expand(&descendants, scroll: scroll) }.disabled(descendants.contains(selected))
                }
                if library.partners[selected.person, default: []].contains(where: { $0.status == .accepted }) {
                    Button("Spouses") { expand(&spouses, scroll: scroll) }.disabled(spouses.contains(selected))
                }
            }.buttonStyle(.bordered)
            HStack {
                NavigationLink("View profile", value: FigureRoute.profile(selected.person))
                if selected.person != originalID {
                    Button("Back to original figure") {
                        selected = TreePerson(person: originalID, tier: 0)
                        scroll.scrollTo(selected, anchor: .center)
                    }
                }
            }.font(.subheadline)
        }
        .padding(10).frame(maxWidth: .infinity).background(.bar)
    }

    private func expand(_ nodes: inout [TreePerson], scroll: ScrollViewProxy) {
        if !nodes.contains(selected) {
            nodes.append(selected)
        }
        Task { @MainActor in
            await Task.yield()
            scroll.scrollTo(selected, anchor: .center)
        }
    }

    private func connections(_ graph: FamilyChart, anchors: [TreePerson: Anchor<CGRect>], proxy: GeometryProxy) -> Path {
        var path = Path()
        for tier in graph.rows.keys.sorted() {
            let families = graph.families.filter { $0.tier == tier }
            let bounds = graph.rows[tier, default: []].compactMap { anchors[TreePerson(person: $0, tier: tier)].map { proxy[$0] } }
            guard let bottom = bounds.map(\.maxY).max() else { continue }
            for (index, family) in families.enumerated() {
                let parents = family.parents.compactMap { anchors[TreePerson(person: $0, tier: tier)].map { proxy[$0] } }
                guard let first = parents.first, let last = parents.last else { continue }
                let unionY = bottom + 8 + CGFloat(index) * 7
                let junction = CGPoint(x: (first.midX + last.midX) / 2, y: unionY)
                for parent in parents {
                    path.move(to: CGPoint(x: parent.midX, y: parent.maxY))
                    path.addLine(to: CGPoint(x: parent.midX, y: unionY))
                    path.addLine(to: junction)
                }
                let children = graph.children[family, default: []].compactMap {
                    anchors[TreePerson(person: $0, tier: tier + 1)].map { proxy[$0] }
                }
                guard !children.isEmpty else { continue }
                let rail = bottom + 21 + CGFloat(families.count + index) * 7
                path.move(to: junction)
                path.addLine(to: CGPoint(x: junction.x, y: rail))
                for child in children {
                    path.move(to: CGPoint(x: junction.x, y: rail))
                    path.addLine(to: CGPoint(x: child.midX, y: rail))
                    path.addLine(to: CGPoint(x: child.midX, y: child.minY))
                }
            }
        }
        return path
    }
}

private struct TreeBounds: PreferenceKey {
    static var defaultValue: [TreePerson: Anchor<CGRect>] {
        [:]
    }

    static func reduce(value: inout [TreePerson: Anchor<CGRect>], nextValue: () -> [TreePerson: Anchor<CGRect>]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}
