import SwiftUI

struct ReadingSizeMenu: View {
    @Binding var isPresented: Bool

    var body: some View {
        Button("Text size", systemImage: "textformat.size") { isPresented = true }
            .accessibilityIdentifier("reading-size")
    }
}

/// A menu toggle, placed next to `ReadingSizeMenu` in each reader's toolbar menu.
struct ArabicDiacriticsToggle: View {
    @AppStorage("showArabicDiacritics") private var showMarks = true

    var body: some View {
        Toggle("Show Arabic diacritics", isOn: $showMarks)
            .accessibilityIdentifier("reading-diacritics")
    }
}

struct ReadingSizeControls: View {
    @AppStorage("readingSizePercent") private var percent = 100

    var body: some View {
        VStack(spacing: 16) {
            Text("Text size").font(.headline)
            HStack(spacing: 0) {
                Button { percent = max(80, percent - 10) } label: {
                    Text(verbatim: "A").font(.system(size: 18))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .disabled(percent <= 80)
                .accessibilityLabel("Decrease text size")
                .accessibilityIdentifier("reading-size-decrease")
                .accessibilityValue((Double(percent) / 100).formatted(.percent))
                Text((Double(percent) / 100).formatted(.percent))
                    .monospacedDigit()
                Button { percent = min(160, percent + 10) } label: {
                    Text(verbatim: "A").font(.system(size: 30))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .disabled(percent >= 160)
                .accessibilityLabel("Increase text size")
                .accessibilityIdentifier("reading-size-increase")
                .accessibilityValue((Double(percent) / 100).formatted(.percent))
            }
            .buttonStyle(.borderless)
            .background(.quaternary, in: .rect(cornerRadius: 12))
            .accessibilityValue((Double(percent) / 100).formatted(.percent))
            Button("Reset") { percent = 100 }
                .disabled(percent == 100)
                .accessibilityIdentifier("reading-size-reset")
        }
        .padding(.vertical, 8)
    }
}

extension View {
    /// `compact` is no longer used: the system turns the popover into a sheet wherever a size class is compact.
    func readingSizePresentation(isPresented: Binding<Bool>, compact _: Bool = false) -> some View {
        modifier(ReadingSizePresentation(isPresented: isPresented))
    }
}

private struct ReadingSizePresentation: ViewModifier {
    @Binding var isPresented: Bool

    func body(content: Content) -> some View {
        // A popover the system adapts, so a wide iPhone in landscape or an unfolded iPhone Duo gets the right one.
        content.popover(isPresented: $isPresented) {
            // Scrolls only when it doesn't fit, as in a short sheet at the largest text sizes.
            ViewThatFits(in: .vertical) {
                panel
                ScrollView { panel }
            }
            .presentationCompactAdaptation(.sheet)
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }

    private var panel: some View {
        ReadingSizeControls()
            .padding(24)
            .frame(minWidth: 280)
            .fixedSize(horizontal: false, vertical: true)
    }
}
