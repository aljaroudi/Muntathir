import SwiftUI
import UIKit

extension Color {
    static var groupedBackground: Color {
        Color(.systemGroupedBackground)
    }

    static var secondaryGroupedBackground: Color {
        Color(.secondarySystemGroupedBackground)
    }
}

enum Clipboard {
    static func copy(_ string: String) {
        UIPasteboard.general.string = string
    }
}

extension ToolbarItemPlacement {
    static var trailingBar: ToolbarItemPlacement {
        .topBarTrailing
    }

    static var leadingBar: ToolbarItemPlacement {
        .topBarLeading
    }
}

extension ToolbarContent {
    /// Keeps a screen's primary action in the bar longest as it runs short of room, such as in iPhone Duo's vertical bar.
    @ToolbarContentBuilder func primaryVisibility() -> some ToolbarContent {
        if #available(iOS 27, *) {
            visibilityPriority(.high)
        } else {
            self
        }
    }
}

extension SearchFieldPlacement {
    /// A search field that stays visible below the navigation bar on iOS.
    /// `.automatic` and `.toolbar` collapse it into a hidden drawer on iPhone, since the tab bar holds the bottom edge.
    static var alwaysVisible: SearchFieldPlacement {
        .navigationBarDrawer(displayMode: .always)
    }
}

extension View {
    /// Tracks whether the system hosts bars vertically here (iPhone Duo, landscape iPhone). Bottom-bar items move into
    /// that side bar, but in portrait iPhone's floating tab bar covers them, so controls there stay in a bar inset.
    func readsVerticalBar(_ vertical: Binding<Bool>) -> some View {
        background {
            if #available(iOS 27.1, *) {
                VerticalBarProbe(vertical: vertical)
            }
        }
    }

    /// Controls under the content: system bottom-bar items where bars are vertical, so they join the side bar;
    /// otherwise, a bar inset above the tab bar, with the controls spread across it.
    func bottomControls(isPresented: Bool = true, status: Text? = nil, @ViewBuilder _ controls: () -> some View) -> some View {
        modifier(BottomControls(isPresented: isPresented, status: status, controls: controls()))
    }
}

@available(iOS 27.1, *)
private struct VerticalBarProbe: View {
    @Environment(\.toolbarVerticalEdge) private var edge
    @Binding var vertical: Bool

    var body: some View {
        Color.clear.onChange(of: edge != nil, initial: true) { vertical = $1 }
    }
}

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
            .readsVerticalBar($vertical)
    }
}

extension View {
    /// On task screens, keeps toolbar items in the vertical bar before the tab bar when room runs short.
    @ViewBuilder func prefersToolbarItems() -> some View {
        if #available(iOS 27.1, *) {
            toolbarVerticalCompressionBehavior(.prefersToolbarItems)
        } else {
            self
        }
    }

    func inlineNavigationTitle() -> some View {
        navigationBarTitleDisplayMode(.inline)
    }

    func groupedListStyle() -> some View {
        listStyle(.insetGrouped)
    }
}

extension UIFont {
    /// The same face with bold or italic applied, keeping the original face when it has no such variant.
    func with(bold: Bool, italic: Bool = false, size: CGFloat) -> UIFont {
        var traits: UIFontDescriptor.SymbolicTraits = []
        if bold {
            traits.insert(.traitBold)
        }
        if italic {
            traits.insert(.traitItalic)
        }
        return UIFont(descriptor: fontDescriptor.withSymbolicTraits(traits) ?? fontDescriptor, size: size)
    }
}
