import SwiftUI

/// What one tool's split view has open. Lives above the tab view so it survives layout changes.
@MainActor @Observable final class SplitState {
    private(set) var selection: FigureRoute?
    /// Picked for the person rather than by them; never restored or pushed onto a stack.
    private(set) var automatic = true
    var detailPath: [FigureRoute] = []
    /// The level between the list and the detail in a three-column split, like a book's chapters.
    private(set) var content: FigureRoute?
    /// Screens pushed on the middle column, like a chapter opened from a book's contents.
    var contentPath: [FigureRoute] = []
    /// Whether the list column picked the detail directly, like Saved, so it highlights that rather than the middle column's level.
    private(set) var listPickedDetail = false

    /// The open item as a route a stack can push, when the person opened it.
    var route: FigureRoute? {
        automatic ? nil : selection
    }

    /// Opens `route` on the person's behalf, starting a fresh detail stack.
    func select(_ route: FigureRoute?) {
        guard route != selection else { return }
        selection = route
        automatic = false
        detailPath = []
        listPickedDetail = false
    }

    /// Fills an empty split with a route the person didn't pick.
    func selectAutomatically(_ route: FigureRoute) {
        selection = route
        automatic = true
        detailPath = []
    }

    /// Opens a level in the middle column; the previous level's item no longer matches it, so the detail empties.
    func selectContent(_ route: FigureRoute) {
        guard route != content || listPickedDetail else { return }
        listPickedDetail = false
        guard route != content else { return }
        content = route
        contentPath = []
        selection = nil
        automatic = true
        detailPath = []
    }

    /// What the list column highlights, and where its picks go: levels to the middle column, items to the detail.
    var listSelection: FigureRoute? {
        get { listPickedDetail || content == nil ? selection : content }
        set {
            guard let newValue else { return }
            if newValue.opensInMiddleColumn {
                selectContent(newValue)
            } else {
                select(newValue)
                listPickedDetail = true
            }
        }
    }

    /// Empties the split so the next default fills it.
    func clear() {
        selection = nil
        automatic = true
        detailPath = []
        content = nil
        contentPath = []
        listPickedDetail = false
    }

    /// Takes over a stack's path: leading levels fill the middle column, the next screen becomes the selection,
    /// and the rest stays pushed in the detail.
    func adopt(_ path: [FigureRoute]) {
        var path = path[...]
        if let first = path.first, first.opensInMiddleColumn {
            content = first
            path = path.dropFirst()
            contentPath = Array(path.prefix { $0.opensInMiddleColumn })
            path = path.dropFirst(contentPath.count)
        }
        guard let first = path.first else { return }
        selection = first
        automatic = false
        listPickedDetail = false
        detailPath = Array(path.dropFirst())
    }

    /// Whether the open screen has its own reading options, so a list menu offering the same choices would repeat them.
    var detailHasReadingOptions: Bool {
        var route = selection
        if case let .opened(opened, _, _)? = route {
            route = opened
        }
        switch route {
        case nil, .quran(.saved)?, .hadithSaved?, .supplicationsSaved?:
            return false
        default:
            return true
        }
    }

    /// Gives up what's open, returning the stack path that shows the same thing.
    func handOff() -> [FigureRoute]? {
        defer { clear() }
        let levels = content.map { [$0] + contentPath } ?? []
        let path = levels + (route.map { [$0] + detailPath } ?? [])
        return path.isEmpty ? nil : path
    }
}

extension FigureRoute {
    /// Levels of a three-column split's middle column rather than items for its detail.
    var opensInMiddleColumn: Bool {
        switch self {
        case .hadithBook, .hadithSearch, .rulings(.section):
            true
        default:
            false
        }
    }
}

@MainActor @Observable final class SplitSelections {
    @ObservationIgnored private var states: [AppTool: SplitState] = [:]

    func state(for tool: AppTool) -> SplitState {
        if let state = states[tool] {
            return state
        }
        let state = SplitState()
        states[tool] = state
        return state
    }
}

extension EnvironmentValues {
    /// Set only when the tool should lay out as a split view.
    @Entry var splitState: SplitState?
    /// True inside a split view's list column, where rows select instead of push.
    @Entry var adaptiveSplitActive = false
    /// True in a list column that keeps the sidebar button, like the middle column of a three-column split.
    @Entry var splitListKeepsSidebarToggle = false
    /// True for a split view's detail page, which stays open after a choice; dismissing it would change the selection.
    @Entry var isSplitDetailRoot = false
    /// Set when a split tool fills the Tools tab, so its list column can return to the Tools list.
    @Entry var closeSplitTool: CloseSplitTool?
    /// True in a three-column split's middle column, whose lists select the detail.
    @Entry var splitMiddleColumn = false
}

/// Returns from a split tool to the Tools list it was opened from.
struct CloseSplitTool: Equatable {
    let tool: AppTool
    let action: @MainActor () -> Void

    /// Closures can't be compared; the tool identifies the action.
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.tool == rhs.tool
    }
}

/// A back button to the Tools list on a split tool's list column, when the tool fills the Tools tab.
private struct CloseSplitToolButton: ViewModifier {
    var enabled = true
    @Environment(\.closeSplitTool) private var close

    func body(content: Content) -> some View {
        content.toolbar {
            if enabled, let close {
                ToolbarItem(placement: .navigation) {
                    Button("Tools", systemImage: "chevron.backward") { close.action() }
                        .accessibilityIdentifier("split-close-tool")
                }
            }
        }
    }
}

/// Shows a list beside the route it selects at regular width; otherwise the list pushes as before.
///
/// Rows select the same route a stack would push, so whatever is open carries over when the layout changes.
/// A list with a level between it and the detail, like books and their chapters, uses three columns:
/// rows for that level open in the middle column, which selects the detail in turn.
struct AdaptiveSplit<ListContent: View>: View {
    /// Keys the selection restored on macOS.
    let restorationKey: String
    /// The route opened when nothing is selected yet; nil while the list is still loading.
    var defaultSelection: FigureRoute?
    /// Clears the selection when it changes, for lists whose rows depend on a choice like a religious authority.
    var scope = ""
    /// Gives the list column its own stack, for lists that drill down before reaching the detail.
    var listPushes = false
    /// Restores the last selection on macOS; off for tools that restore what's open from their own session.
    var restoresSelection = true
    /// Shown in the detail when nothing is selected and the list offers no default, instead of a spinner.
    var placeholder: (title: LocalizedStringKey, systemImage: String)?
    /// Routes that read best across the whole width, like facing Mushaf pages; the list hides behind the sidebar button.
    var detailFillsWidth: (FigureRoute) -> Bool = { _ in false }
    /// Adds a middle column for routes that `opensInMiddleColumn`.
    var threeColumn = false
    /// The level the middle column opens with; nil while the list is still loading.
    var defaultContent: FigureRoute?
    @ViewBuilder var list: (Binding<FigureRoute?>) -> ListContent
    @Environment(\.splitState) private var state
    @Environment(\.hadithAssets) private var hadithAssets
    @Environment(\.supplicationAssets) private var supplicationAssets
    @State private var columnVisibility = NavigationSplitViewVisibility.all

    var body: some View {
        if let state {
            split(state)
        } else {
            list(.constant(nil))
        }
    }

    private func split(_ state: SplitState) -> some View {
        @Bindable var state = state
        // A closure binding, since only the list writes through it and those writes are the person's picks.
        let selection = Binding<FigureRoute?> {
            threeColumn ? state.listSelection : state.selection
        } set: { route in
            // A Mac list deselects on a click in empty space or a Command-click. The HIG has split views keep
            // the current selection highlighted, so the detail stays rather than emptying to a spinner.
            guard let route else { return }
            if threeColumn {
                state.listSelection = route
            } else {
                state.select(route)
            }
            save(route)
        }
        // A pushed route counts too, like a family tree opened from a profile.
        let fillsWidth = [state.selection, state.detailPath.last].contains { $0.map(detailFillsWidth) ?? false }
        return Group {
            if threeColumn {
                // The system decides when there's room for the sidebar beside the other two columns.
                NavigationSplitView(columnVisibility: $columnVisibility) {
                    listColumn(selection, closesTool: false).splitListColumn(sidebarToggle: true)
                } content: {
                    NavigationStack(path: $state.contentPath) {
                        Group {
                            if let content = state.content {
                                FigureRouteView(route: content, hadithAssets: hadithAssets, supplicationAssets: supplicationAssets)
                                    .id(content)
                            } else {
                                ProgressView()
                            }
                        }
                        // The sidebar may be hidden, so the way back to the Tools list stays in the column that's always shown.
                        .modifier(CloseSplitToolButton())
                        .modifier(MiddleColumn())
                        .navigationDestination(for: FigureRoute.self) { route in
                            FigureRouteView(route: route, hadithAssets: hadithAssets, supplicationAssets: supplicationAssets)
                                .modifier(MiddleColumn())
                        }
                    }
                } detail: {
                    detail(state)
                }
            } else {
                NavigationSplitView(columnVisibility: $columnVisibility) {
                    listColumn(selection, closesTool: true).splitListColumn(sidebarToggle: fillsWidth)
                } detail: {
                    detail(state)
                }
            }
        }
        .navigationSplitViewStyle(.balanced)
        .onChange(of: fillsWidth, initial: true) { _, fills in
            columnVisibility = fills ? .detailOnly : threeColumn ? .automatic : .all
        }
        // Picking from the revealed list returns a full-width detail to the whole width.
        .onChange(of: state.selection) {
            if fillsWidth {
                columnVisibility = .detailOnly
            }
        }
        .onChange(of: scope) {
            state.clear()
            // Refill at once: the defaults may not change with the scope, like a search cleared back to the same
            // first bookmark. What's restored on macOS belonged to the previous scope, so it isn't used here.
            if let defaultContent {
                state.selectContent(defaultContent)
            }
            if let defaultSelection {
                state.selectAutomatically(defaultSelection)
            }
        }
        .onChange(of: defaultContent, initial: true) { _, route in
            if state.content == nil, let route {
                state.selectContent(route)
            }
        }
        .onChange(of: defaultSelection, initial: true) { _, route in
            guard state.selection == nil else { return }
            if let restored = restored() {
                state.select(restored)
            } else if let route {
                state.selectAutomatically(route)
            }
        }
    }

    @ViewBuilder private func listColumn(_ selection: Binding<FigureRoute?>, closesTool: Bool) -> some View {
        // On the list's root, so screens the list column pushes keep their own back button.
        if listPushes {
            NavigationStack {
                list(selection).modifier(CloseSplitToolButton(enabled: closesTool))
            }
        } else {
            list(selection).modifier(CloseSplitToolButton(enabled: closesTool))
        }
    }

    private func detail(_ state: SplitState) -> some View {
        @Bindable var state = state
        return NavigationStack(path: $state.detailPath) {
            Group {
                if let route = state.selection {
                    FigureRouteView(route: route, hadithAssets: hadithAssets, supplicationAssets: supplicationAssets)
                        .id(route)
                } else if defaultSelection == nil, let placeholder {
                    ContentUnavailableView(placeholder.title, systemImage: placeholder.systemImage)
                        // A title keeps the detail's bar from standing empty.
                        .navigationTitle(placeholder.title)
                        .inlineNavigationTitle()
                } else {
                    ProgressView()
                }
            }
            .figureDestinations(hadithAssets: hadithAssets, supplicationAssets: supplicationAssets)
        }
    }

    private var defaultsKey: String {
        "split.selection." + restorationKey
    }

    private func save(_ route: FigureRoute?) {
        #if os(macOS)
            guard restoresSelection else { return }
            UserDefaults.standard.set(route.flatMap { try? JSONEncoder().encode($0) }, forKey: defaultsKey)
        #endif
    }

    private func restored() -> FigureRoute? {
        #if os(macOS)
            guard restoresSelection else { return nil }
            return UserDefaults.standard.data(forKey: defaultsKey).flatMap { try? JSONDecoder().decode(FigureRoute.self, from: $0) }
        #else
            nil
        #endif
    }
}

/// A row that selects `route` in a split view's list column and pushes it onto the stack's path otherwise.
struct AdaptiveLink<Label: View>: View {
    let route: FigureRoute
    /// The search the row is a result of, recorded in search history once the person opens it.
    var search: (query: String, area: SearchHistory.Area)?
    @ViewBuilder var label: Label
    @Environment(\.adaptiveSplitActive) private var splitActive

    private var value: FigureRoute {
        guard let search, !search.query.isEmpty else { return route }
        return .opened(route, search: search.query, area: search.area)
    }

    var body: some View {
        if splitActive {
            // A tag rather than a value link, which would push in place when the list column has its own stack.
            label.tag(value)
        } else {
            NavigationLink(value: value) { label }
        }
    }
}

/// A list that binds `selection` only in a split view's list column; in a stack, a selection would swallow link taps.
struct AdaptiveList<Content: View>: View {
    /// The list column's selection; lists in a three-column split's middle column select the detail instead.
    var selection: Binding<FigureRoute?>?
    @ViewBuilder var content: Content
    @Environment(\.adaptiveSplitActive) private var splitActive
    @Environment(\.splitMiddleColumn) private var middleColumn
    @Environment(\.splitState) private var state

    private var detailSelection: Binding<FigureRoute?>? {
        guard middleColumn, let state else { return nil }
        return Binding { state.selection } set: { route in
            guard let route else { return }
            // A deeper level, like a sub-section, pushes on the middle column; items open in the detail.
            if route.opensInMiddleColumn {
                state.contentPath.append(route)
            } else {
                state.select(route)
            }
        }
    }

    init(selection: Binding<FigureRoute?>? = nil, @ViewBuilder content: () -> Content) {
        self.selection = selection
        self.content = content()
    }

    var body: some View {
        if splitActive, let selection = selection ?? detailSelection {
            List(selection: selection) { content }
        } else {
            List { content }
        }
    }
}

extension View {
    /// Marks a screen as part of a split view's list column.
    ///
    /// Screens the list column pushes are hosted by the split rather than inside the list's modifiers,
    /// so a list that pushes applies this to each destination it pushes, passing on its own `adaptiveSplitActive`.
    func splitListColumn(_ active: Bool = true, sidebarToggle: Bool = false) -> some View {
        modifier(SplitListColumn(active: active, sidebarToggle: sidebarToggle))
    }

    /// Gives a split-capable tool's placeholder, such as a pending download, the stack the split would otherwise provide.
    func splitFallbackStack() -> some View {
        modifier(SplitFallbackStack())
    }
}

private struct SplitFallbackStack: ViewModifier {
    @Environment(\.splitState) private var state
    @Environment(\.hadithAssets) private var hadithAssets
    @Environment(\.supplicationAssets) private var supplicationAssets

    func body(content: Content) -> some View {
        if state == nil {
            content
        } else {
            NavigationStack {
                content
                    // A tool filling the Tools tab still offers its way back while it downloads.
                    .modifier(CloseSplitToolButton())
                    .figureDestinations(hadithAssets: hadithAssets, supplicationAssets: supplicationAssets)
            }
        }
    }
}

/// A screen in a three-column split's middle column, whose lists select the detail.
private struct MiddleColumn: ViewModifier {
    func body(content: Content) -> some View {
        content
            .splitListColumn(sidebarToggle: true)
            .environment(\.splitMiddleColumn, true)
    }
}

private struct SplitListColumn: ViewModifier {
    let active: Bool
    let sidebarToggle: Bool

    func body(content: Content) -> some View {
        content
            // The list column stays put beside the detail, unless the detail fills the width and the list is a tap away.
            // The tab sidebar, if any, has its own toggle.
            .toolbar(removing: active && !sidebarToggle ? .sidebarToggle : nil)
            // Only the list column selects; lists inside the detail, like a surah's own search, still push.
            .environment(\.adaptiveSplitActive, active)
            .environment(\.splitListKeepsSidebarToggle, sidebarToggle)
    }
}
