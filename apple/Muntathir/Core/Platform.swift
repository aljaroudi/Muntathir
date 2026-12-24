import SwiftUI

// Small bridges so shared views compile for both iOS and native macOS.

#if canImport(UIKit)
    import UIKit

    typealias PlatformColor = UIColor
    typealias PlatformFont = UIFont
    typealias PlatformImage = UIImage
#else
    import AppKit

    typealias PlatformColor = NSColor
    typealias PlatformFont = NSFont
    typealias PlatformImage = NSImage

    extension NSColor {
        static var label: NSColor {
            .labelColor
        }
    }

    extension NSFont {
        var lineHeight: CGFloat {
            ceil(ascender - descender + leading)
        }
    }

    extension EnvironmentValues {
        /// Mac windows always lay out like a regular-width iPad.
        var horizontalSizeClass: UserInterfaceSizeClass? {
            .regular
        }
    }
#endif

extension Color {
    static var groupedBackground: Color {
        #if os(macOS)
            Color(nsColor: .windowBackgroundColor)
        #else
            Color(.systemGroupedBackground)
        #endif
    }

    static var secondaryGroupedBackground: Color {
        #if os(macOS)
            Color(nsColor: .controlBackgroundColor)
        #else
            Color(.secondarySystemGroupedBackground)
        #endif
    }
}

enum Clipboard {
    static func copy(_ string: String) {
        #if os(macOS)
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(string, forType: .string)
        #else
            UIPasteboard.general.string = string
        #endif
    }
}

extension ToolbarItemPlacement {
    /// The iOS navigation bar's trailing edge; the primary toolbar area on macOS.
    static var trailingBar: ToolbarItemPlacement {
        #if os(iOS)
            .topBarTrailing
        #else
            .primaryAction
        #endif
    }

    /// The iOS navigation bar's leading edge; the navigation area on macOS.
    static var leadingBar: ToolbarItemPlacement {
        #if os(iOS)
            .topBarLeading
        #else
            .navigation
        #endif
    }
}

extension ToolbarContent {
    /// Keeps a screen's primary action in the bar longest as it runs short of room, such as in iPhone Duo's vertical bar.
    @ToolbarContentBuilder func primaryVisibility() -> some ToolbarContent {
        if #available(iOS 27, macOS 26.1, *) {
            visibilityPriority(.high)
        } else {
            self
        }
    }
}

extension SearchFieldPlacement {
    /// A search field that stays visible below the navigation bar on iOS, and in the toolbar on macOS.
    /// `.automatic` and `.toolbar` collapse it into a hidden drawer on iPhone, since the tab bar holds the bottom edge.
    static var alwaysVisible: SearchFieldPlacement {
        #if os(iOS)
            .navigationBarDrawer(displayMode: .always)
        #else
            .automatic
        #endif
    }
}

extension View {
    /// Tracks whether the system hosts bars vertically here (iPhone Duo, landscape iPhone). Bottom-bar items move into
    /// that side bar, but in portrait iPhone's floating tab bar covers them, so controls there stay in a bar inset.
    func readsVerticalBar(_ vertical: Binding<Bool>) -> some View {
        background {
            #if os(iOS)
                if #available(iOS 27.1, *) {
                    VerticalBarProbe(vertical: vertical)
                }
            #endif
        }
    }

    /// Controls under the content: system bottom-bar items where bars are vertical, so they join the side bar;
    /// otherwise, and on macOS, a bar inset above the tab bar, with the controls spread across it.
    func bottomControls(isPresented: Bool = true, status: Text? = nil, @ViewBuilder _ controls: () -> some View) -> some View {
        modifier(BottomControls(isPresented: isPresented, status: status, controls: controls()))
    }
}

#if os(iOS)
    @available(iOS 27.1, *)
    private struct VerticalBarProbe: View {
        @Environment(\.toolbarVerticalEdge) private var edge
        @Binding var vertical: Bool

        var body: some View {
            Color.clear.onChange(of: edge != nil, initial: true) { vertical = $1 }
        }
    }
#endif

private struct BottomControls<Controls: View>: ViewModifier {
    let isPresented: Bool
    let status: Text?
    let controls: Controls
    @State private var vertical = false

    func body(content: Content) -> some View {
        // Both stay applied and only their contents change, so the content keeps its identity and scroll position.
        content
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if isPresented, !vertical {
                    VStack(spacing: 8) {
                        HStack {
                            Group(subviews: controls) { subviews in
                                ForEach(subviews.indices, id: \.self) { index in
                                    if index > 0 {
                                        Spacer()
                                    }
                                    subviews[index]
                                }
                            }
                        }
                        status?
                            .monospacedDigit().font(.footnote).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal).padding(.vertical, 8)
                    .frame(maxWidth: 640)
                    .frame(maxWidth: .infinity)
                    .background(.bar)
                }
            }
        #if os(iOS)
            .toolbar {
                if isPresented, vertical {
                    ToolbarItemGroup(placement: .bottomBar) {
                        controls
                    }
                    .primaryVisibility()
                    if let status {
                        ToolbarItem(placement: .status) {
                            status.monospacedDigit().font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        #endif
            .readsVerticalBar($vertical)
    }
}

extension View {
    /// On task screens, keeps toolbar items in the vertical bar before the tab bar when room runs short.
    @ViewBuilder func prefersToolbarItems() -> some View {
        #if os(iOS)
            if #available(iOS 27.1, *) {
                toolbarVerticalCompressionBehavior(.prefersToolbarItems)
            } else {
                self
            }
        #else
            self
        #endif
    }

    /// Inline navigation titles are an iOS concept; macOS shows titles in the window toolbar.
    func inlineNavigationTitle() -> some View {
        #if os(iOS)
            navigationBarTitleDisplayMode(.inline)
        #else
            self
        #endif
    }

    func groupedListStyle() -> some View {
        #if os(iOS)
            listStyle(.insetGrouped)
        #else
            listStyle(.inset)
        #endif
    }
}

extension PlatformFont {
    /// The same face with bold or italic applied, keeping the original face when it has no such variant.
    func with(bold: Bool, italic: Bool = false, size: CGFloat) -> PlatformFont {
        #if os(macOS)
            var traits: NSFontDescriptor.SymbolicTraits = []
            if bold {
                traits.insert(.bold)
            }
            if italic {
                traits.insert(.italic)
            }
            return NSFont(descriptor: fontDescriptor.withSymbolicTraits(traits), size: size) ?? withSize(size)
        #else
            var traits: UIFontDescriptor.SymbolicTraits = []
            if bold {
                traits.insert(.traitBold)
            }
            if italic {
                traits.insert(.traitItalic)
            }
            return UIFont(descriptor: fontDescriptor.withSymbolicTraits(traits) ?? fontDescriptor, size: size)
        #endif
    }
}
