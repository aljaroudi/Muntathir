import SwiftUI

struct ContentView: View {
    private static var defaults: UserDefaults {
        ProcessInfo.processInfo.arguments.contains("--ui-testing") ? UserDefaults(suiteName: "Muntathir.UITests")! : .standard
    }

    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var hadithSession = HadithSession(defaults: ContentView.defaults)
    @AppStorage("tabViewCustomization") private var tabCustomization = TabViewCustomization()
    @State private var selectedTab: AppTab = .today
    // Driven by `isTabViewSidebarAvailable` rather than size class, which can be regular without a sidebar.
    #if os(macOS)
        /// Mac windows always show the sidebar.
        @State private var isSidebarAvailable = true
        @State private var isRegularWidth = true
    #else
        @State private var isSidebarAvailable = false
        /// Whether the selected tab is regular width, like iPad or an unfolded iPhone Duo, with or without a sidebar.
        @State private var isRegularWidth = false
    #endif
    @State private var toolPaths: [AppTool: [FigureRoute]] = [:]
    @State private var toolsPath: [FigureRoute] = []
    /// Without a sidebar, Settings opens from the Tools toolbar as a sheet.
    @State private var isShowingSettings = false
    @State private var splitSelections = SplitSelections()
    @State private var hadithAssets = AssetPackUpdates.shared.hadith
    @State private var supplicationAssets = AssetPackUpdates.shared.supplications
    @State private var rulingsAssets = AssetPackUpdates.shared.rulings
    @State private var translations = QuranTranslationStore.shared
    @State private var router = IntentRouter.shared
    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("Today", systemImage: "sun.max", value: AppTab.today) {
                shell(.today) { TodayView(referenceDate: skyTestDate) }
            }
            #if os(iOS)
            .customizationBehavior(.disabled, for: .sidebar, .tabBar)
            #endif
            if isSidebarAvailable {
                sidebarTabs
            } else {
                compactTabs
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        .tabViewCustomization($tabCustomization)
        #if os(iOS)
            // On macOS, Settings is its own window (⌘,) instead of a sidebar item.
            .tabViewSidebarBottomBar {
                if isSidebarAvailable {
                    Button {
                        selectedTab = .settings
                    } label: {
                        Label("Settings", systemImage: "gearshape")
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.borderless)
                    .padding()
                    .accessibilityIdentifier("settings-tab")
                }
            }
        #endif
            .environment(\.isShowingTabSidebar, isSidebarAvailable)
            .environment(\.rulingsAssets, rulingsAssets)
            .environment(\.hadithAssets, hadithAssets)
            .environment(\.supplicationAssets, supplicationAssets)
            .environment(\.hadithSession, hadithSession)
            .onChange(of: model.preferences.tabShortcuts) { _, shortcuts in
                if !isSidebarAvailable {
                    selectedTab = selectedTab.available(in: shortcuts)
                }
            }
            .onChange(of: layout) { old, new in adapt(from: old, to: new) }
            .onOpenURL { url in
                if url == WidgetEvent.calendarURL {
                    open(.tool(.calendar, path: []))
                }
            }
            .onChange(of: router.pending, initial: true) { _, destination in
                if let destination {
                    open(destination)
                }
            }
            .tint(.accentColor)
            .sheet(item: $translations.downloadRequest) { translation in
                QuranDownloadView(requested: translation.id)
            }
            .task { model.reschedule() }
            .task { await rulingsAssets.monitor() }
            .task { await hadithAssets.monitor() }
            .task { await supplicationAssets.monitor() }
            .task { await QuranTranslationStore.shared.monitor() }
            .task { await AssetPackUpdates.shared.run(.launch) }
            .task { await MuntathirShortcuts.refresh() }
            .onChange(of: scenePhase, initial: true) { _, phase in
                if phase == .background {
                    hadithSession.save()
                    hadithAssets.cancelIntegrityCheck()
                    supplicationAssets.cancelIntegrityCheck()
                }
                if phase == .active {
                    if model.onboardingCompleted, model.automaticallyUpdateLocation, !ProcessInfo.processInfo.arguments.contains("--ui-testing") {
                        model.locationService.locate(automatically: true)
                    }
                    model.reschedule()
                    Task { await AssetPackUpdates.shared.run(.foreground) }
                }
            }
            // Foundation can post these on a background thread, including at midnight.
            .task { @MainActor in
                for await _ in NotificationCenter.default.notifications(named: .NSCalendarDayChanged).map({ _ in () }) {
                    model.reschedule()
                }
            }
            .task { @MainActor in
                for await _ in NotificationCenter.default.notifications(named: .NSSystemTimeZoneDidChange).map({ _ in () }) {
                    model.reschedule()
                }
            }
            // The Settings sheet shows errors from settings itself, since an alert can't present under it.
            .modifier(AppErrorAlert(isEnabled: !isShowingSettings))
    }

    private var skyTestDate: Date? {
        #if DEBUG
            let arguments = ProcessInfo.processInfo.arguments
            if arguments.contains("--ui-testing"), let index = arguments.firstIndex(of: "--sky-date"),
               arguments.indices.contains(index + 1)
            {
                return ISO8601DateFormatter().date(from: arguments[index + 1])
            }
        #endif
        return nil
    }

    /// Shortcuts start in the tab bar; other tools stay in the sidebar until added via Edit.
    @TabContentBuilder<AppTab> private var sidebarTabs: some TabContent<AppTab> {
        ForEach(model.preferences.tabShortcuts) { tool in
            toolTab(tool)
        }
        ForEach(AppTool.groups) { group in
            TabSection {
                ForEach(group.tools.filter { !model.preferences.tabShortcuts.contains($0) }) { tool in
                    toolTab(tool)
                }
            } header: {
                Text(group.title)
            }
            .customizationID("section.\(group.id)")
            .defaultVisibility(.hidden, for: .tabBar)
        }
        #if os(iOS)
            // Opened from the sidebar's bottom bar.
            Tab(value: AppTab.settings) {
                Group {
                    if splitsActive {
                        SettingsSplitView()
                    } else {
                        NavigationStack { SettingsView() }
                    }
                }
                .reportsTabLayout(sidebar: $isSidebarAvailable, regularWidth: $isRegularWidth, active: selectedTab == .settings)
            } label: {
                Label("Settings", systemImage: "gearshape")
            }
            .tabPlacement(.sidebarOnly)
            .defaultVisibility(.hidden, for: .sidebar)
            .customizationBehavior(.disabled, for: .sidebar, .tabBar)
        #endif
    }

    /// Tab-bar buttons keep the system's symbol identifier so they don't clash with the matching row in Tools.
    private func toolTab(_ tool: AppTool, sidebar: Bool = true) -> some TabContent<AppTab> {
        Tab(value: AppTab.tool(tool)) {
            toolShell(tool)
        } label: {
            Label { Text(tool.title) } icon: { Image(systemName: tool.symbol) }
                .accessibilityIdentifier(sidebar ? tool.accessibilityID : tool.symbol)
        }
        .customizationID(tool.customizationID)
    }

    @TabContentBuilder<AppTab> private var compactTabs: some TabContent<AppTab> {
        ForEach(model.preferences.tabShortcuts) { tool in
            toolTab(tool, sidebar: false)
        }
        Tab("Tools", systemImage: "square.grid.2x2", value: AppTab.tools) {
            Group {
                if let tool = hostedTool {
                    // A split can't sit inside the stack, so it replaces the Tools list until closed.
                    ToolDestination(tool: tool)
                        .environment(\.splitState, splitSelections.state(for: tool))
                        .environment(\.closeSplitTool, CloseSplitTool(tool: tool) { toolsPath = [] })
                        .id(tool)
                } else {
                    toolsStack
                }
            }
            .reportsTabLayout(sidebar: $isSidebarAvailable, regularWidth: $isRegularWidth, active: selectedTab == .tools)
            .sheet(isPresented: $isShowingSettings) {
                NavigationStack {
                    SettingsView()
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { isShowingSettings = false }
                                    .accessibilityIdentifier("settings-done")
                            }
                        }
                }
                .modifier(AppErrorAlert())
            }
        }
    }

    /// The split tool filling the Tools tab at regular width, like Quran opened on an unfolded iPhone Duo.
    private var hostedTool: AppTool? {
        guard splitsActive, case let .tool(tool) = toolsPath.first, tool.isSplitCapable else { return nil }
        return tool
    }

    private var toolsStack: some View {
        NavigationStack(path: $toolsPath) {
            List {
                ForEach(AppTool.groups) { group in
                    let tools = group.tools.filter { !model.preferences.tabShortcuts.contains($0) }
                    if !tools.isEmpty {
                        Section(group.title) {
                            ForEach(tools) { tool in
                                NavigationLink(value: FigureRoute.tool(tool)) {
                                    Label { Text(tool.title) } icon: { Image(systemName: tool.symbol) }
                                }
                                .accessibilityIdentifier(tool.accessibilityID)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Tools")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Settings", systemImage: "gearshape") {
                        isShowingSettings = true
                    }
                    .accessibilityIdentifier("settings")
                }
            }
            .figureDestinations(hadithAssets: hadithAssets, supplicationAssets: supplicationAssets)
        }
    }

    private struct Layout: Equatable {
        var sidebar: Bool
        var splits: Bool
    }

    private var layout: Layout {
        Layout(sidebar: isSidebarAvailable, splits: splitsActive)
    }

    /// Split tools show a list beside its detail at regular width, with or without a sidebar,
    /// like an unfolded iPhone Duo; one opened from the Tools list fills that tab.
    private var splitsActive: Bool {
        isRegularWidth
    }

    /// Whether `tool` has its own tab rather than opening inside the Tools stack.
    private func hasTab(_ tool: AppTool) -> Bool {
        isSidebarAvailable || model.preferences.tabShortcuts.contains(tool)
    }

    /// Carries what's open across layouts: split selections become stack paths before the tabs change, and back after.
    private func adapt(from old: Layout, to new: Layout) {
        let retabbing = old.sidebar != new.sidebar
        if old.splits, !new.splits || retabbing {
            handOffSplits()
        }
        if retabbing {
            adaptSelection(sidebar: new.sidebar)
        }
        if new.splits, !old.splits || retabbing {
            adoptSplits()
        }
    }

    /// Keeps the open tool selected when the sidebar appears or goes away.
    private func adaptSelection(sidebar: Bool) {
        if sidebar {
            let root = toolsPath.first
            selectedTab = selectedTab.withSidebar(toolsRoot: root)
            if case let .tool(tool) = root {
                toolPaths[tool] = Array(toolsPath.dropFirst())
            }
            toolsPath = []
            #if os(iOS)
                // The sidebar has its own Settings page. Left open, the Tools tab's sheet would come back
                // when the sidebar goes away.
                if isShowingSettings {
                    isShowingSettings = false
                    selectedTab = .settings
                }
            #endif
        } else {
            let shortcuts = model.preferences.tabShortcuts
            if case let .tool(tool) = selectedTab, !shortcuts.contains(tool) {
                toolsPath = [.tool(tool)] + (tool.isSplitCapable ? toolPaths.removeValue(forKey: tool) ?? [] : [])
            }
            selectedTab = selectedTab.withoutSidebar(shortcuts: shortcuts)
        }
    }

    /// A split tool hands what the person opened to its stack; automatic picks aren't pushed.
    private func handOffSplits() {
        for tool in AppTool.available where tool.isSplitCapable {
            let state = splitSelections.state(for: tool)
            if tool.restoresOwnSession {
                state.clear()
            } else if toolsPath.first == .tool(tool) {
                // It filled the Tools tab, so it continues on that stack.
                toolsPath = [.tool(tool)] + (state.handOff() ?? [])
            } else {
                toolPaths[tool] = state.handOff()
            }
        }
    }

    /// A split tool shows the first screen pushed in its stack as the selection.
    private func adoptSplits() {
        for tool in AppTool.available where tool.isSplitCapable {
            if toolsPath.first == .tool(tool) {
                splitSelections.state(for: tool).adopt(Array(toolsPath.dropFirst()))
                toolsPath = [.tool(tool)]
            }
            if let path = toolPaths.removeValue(forKey: tool), hasTab(tool) {
                splitSelections.state(for: tool).adopt(path)
            }
        }
    }

    /// Shows what an App Intent asked for, in whichever layout is active.
    private func open(_ destination: IntentRouter.Destination) {
        router.pending = nil
        // What Siri or Spotlight opened would otherwise wait behind Settings.
        isShowingSettings = false
        switch destination {
        case let .tool(tool, path):
            open(tool, path: path)
        case let .hadith(source):
            var state = HadithSessionState()
            state.selection = source
            // The rebuilt list reopens the session's narration, in the split or on the stack.
            splitSelections.state(for: .hadith).clear()
            hadithSession.reset(to: state)
            open(.hadith, path: [])
        case let .search(tool, term):
            // Hadith restores its search from the session; the other tools read the router.
            if tool == .hadith {
                var state = HadithSessionState()
                state.request.query = term
                splitSelections.state(for: .hadith).clear()
                hadithSession.reset(to: state)
            } else {
                router.search = IntentRouter.Search(tool: tool, term: term)
            }
            open(tool, path: [])
        }
    }

    /// Selects `tool` with `path` above its root, the way `adaptSelection(sidebar:)` places tools.
    private func open(_ tool: AppTool, path: [FigureRoute]) {
        guard tool.isAvailable else { return }
        if splitsActive, tool.isSplitCapable {
            splitSelections.state(for: tool).adopt(path)
            if hasTab(tool) {
                selectedTab = .tool(tool)
            } else {
                toolsPath = [.tool(tool)]
                selectedTab = .tools
            }
        } else if hasTab(tool) {
            toolPaths[tool] = path
            selectedTab = .tool(tool)
        } else {
            toolsPath = [.tool(tool)] + path
            selectedTab = .tools
        }
    }

    private func shell(_ tab: AppTab, @ViewBuilder content: () -> some View) -> some View {
        NavigationStack {
            // Screens pushed from here (such as the calendar from Today) link figures and other routes by value.
            content()
                .figureDestinations(hadithAssets: hadithAssets, supplicationAssets: supplicationAssets)
        }
        .reportsTabLayout(sidebar: $isSidebarAvailable, regularWidth: $isRegularWidth, active: selectedTab == tab)
    }

    private func toolShell(_ tool: AppTool) -> some View {
        let path = Binding<[FigureRoute]>(
            get: { toolPaths[tool] ?? [] },
            set: { toolPaths[tool] = $0 }
        )
        return Group {
            // A split view brings its own stacks and can't sit inside another one.
            if splitsActive, tool.isSplitCapable {
                ToolDestination(tool: tool)
                    .environment(\.splitState, splitSelections.state(for: tool))
            } else {
                NavigationStack(path: path) {
                    ToolDestination(tool: tool)
                        .figureDestinations(hadithAssets: hadithAssets, supplicationAssets: supplicationAssets)
                }
            }
        }
        .id(tool)
        .reportsTabLayout(sidebar: $isSidebarAvailable, regularWidth: $isRegularWidth, active: selectedTab == .tool(tool))
    }
}

private extension View {
    /// `isTabViewSidebarAvailable` and the size class are only meaningful inside tab content, so tabs report them upward.
    /// Only the selected tab reports; tabs in the background can hold stale values.
    func reportsTabLayout(sidebar: Binding<Bool>, regularWidth: Binding<Bool>, active: Bool) -> some View {
        modifier(TabLayoutReporter(isSidebarAvailable: sidebar, isRegularWidth: regularWidth, isActive: active))
    }
}

private struct TabLayoutReporter: ViewModifier {
    @Binding var isSidebarAvailable: Bool
    @Binding var isRegularWidth: Bool
    let isActive: Bool

    func body(content: Content) -> some View {
        #if os(macOS)
            content
        #else
            Group {
                if #available(iOS 27, *) {
                    content.modifier(SidebarAvailabilityReader(isAvailable: $isSidebarAvailable, isActive: isActive))
                } else {
                    content.modifier(PlacementSidebarReader(isAvailable: $isSidebarAvailable, isActive: isActive))
                }
            }
            .modifier(RegularWidthReader(isRegular: $isRegularWidth, isActive: isActive))
        #endif
    }
}

#if os(iOS)
    @available(iOS 27, *)
    private struct SidebarAvailabilityReader: ViewModifier {
        @Binding var isAvailable: Bool
        let isActive: Bool
        @Environment(\.isTabViewSidebarAvailable) private var isTabViewSidebarAvailable

        func body(content: Content) -> some View {
            content.modifier(ActiveTabReporter(value: isTabViewSidebarAvailable, isActive: isActive, target: $isAvailable))
        }
    }

    /// Before iOS 27, regular width implies a sidebar unless the tab bar sits at the bottom, like iPhone in landscape.
    private struct PlacementSidebarReader: ViewModifier {
        @Binding var isAvailable: Bool
        let isActive: Bool
        @Environment(\.horizontalSizeClass) private var horizontalSizeClass
        @Environment(\.tabBarPlacement) private var tabBarPlacement

        func body(content: Content) -> some View {
            content.modifier(ActiveTabReporter(value: horizontalSizeClass == .regular && tabBarPlacement != .bottomBar,
                                               isActive: isActive, target: $isAvailable))
        }
    }

    private struct RegularWidthReader: ViewModifier {
        @Binding var isRegular: Bool
        let isActive: Bool
        @Environment(\.horizontalSizeClass) private var horizontalSizeClass

        func body(content: Content) -> some View {
            content.modifier(ActiveTabReporter(value: horizontalSizeClass == .regular, isActive: isActive, target: $isRegular))
        }
    }

    /// Copies `value` into `target` while this tab is selected, including when it becomes selected.
    private struct ActiveTabReporter: ViewModifier {
        let value: Bool
        let isActive: Bool
        @Binding var target: Bool

        private struct Reading: Equatable {
            let value: Bool
            let isActive: Bool
        }

        func body(content: Content) -> some View {
            content.onChange(of: Reading(value: value, isActive: isActive), initial: true) { _, reading in
                if reading.isActive, target != reading.value {
                    target = reading.value
                }
            }
        }
    }
#endif

extension EnvironmentValues {
    @Entry var isShowingTabSidebar = false
}

struct Card<Content: View>: View {
    var skyBackground = false
    var spacing: CGFloat = 16
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: spacing) { content }
            .frame(maxWidth: .infinity, alignment: .leading).padding(20)
            .background {
                if skyBackground {
                    SkyCardSurface().clipShape(.rect(cornerRadius: 24))
                } else {
                    RoundedRectangle(cornerRadius: 24).fill(.background)
                }
            }
    }
}

struct ProvenanceLabel: View {
    let provenance: DateProvenance
    var body: some View {
        switch provenance {
        case .calculated:
            Label("Calculated — Umm al-Qura", systemImage: "function")
        case .confirmed: Label("Confirmed month", systemImage: "checkmark.seal")
        case .manual: Label("Manual month correction", systemImage: "hand.draw")
        }
    }
}

struct HijriHeading: View {
    let day: ResolvedDay
    let engine: CalendarEngine
    @Environment(\.locale) private var locale
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.largeTitle.weight(.semibold))
            ProvenanceLabel(provenance: day.provenance).font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    var title: String {
        Self.title(day: day, engine: engine, locale: locale)
    }

    nonisolated static func title(day: ResolvedDay, engine: CalendarEngine, locale: Locale) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = engine.baseline
        formatter.timeZone = engine.timeZone
        formatter.dateFormat = "MMMM y"
        return day.day.formatted(.number.locale(locale)) + " "
            + formatter.string(from: engine.baselineStart(day.month))
    }
}

struct EventRows: View {
    let events: [IslamicEvent]
    @Environment(\.locale) private var locale
    var body: some View {
        if events.isEmpty {
            Text("No observances today").foregroundStyle(.secondary)
        }
        ForEach(events) { event in
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(event.title(locale: locale))
                    if let year = event.yearText(locale: locale) {
                        Text(year).font(.caption).foregroundStyle(.secondary)
                    }
                }
            } icon: {
                Image(systemName: "sparkle")
            }
        }
    }
}

/// Shows `AppModel.error`. The main window, the Settings sheet and the Mac Settings window each attach it, so an
/// error shows where it happened; `appearsActive`, true only for the focused window on macOS, keeps it to one.
struct AppErrorAlert: ViewModifier {
    @Environment(AppModel.self) private var model
    @Environment(\.appearsActive) private var appearsActive
    var isEnabled = true

    func body(content: Content) -> some View {
        content.alert(
            "Unable to update",
            isPresented: Binding(
                get: { isEnabled && appearsActive && model.error != nil },
                set: {
                    if !$0 {
                        model.error = nil
                    }
                }
            )
        ) {
            Button("OK") { model.error = nil }
        } message: {
            Text(model.error ?? "")
        }
    }
}
