import SwiftUI

@MainActor @Observable final class VerseActionState {
    var sharedImage: SharedAyah?
    var copied = false
    var bookmarkFailed = false
    var shareFailed = false
}

struct VerseActionHost<Content: View>: View {
    let ayah: Ayah
    let translation: QuranTranslation?
    var contextMenu = true
    @ViewBuilder var content: () -> Content
    @State private var actions = VerseActionState()

    var body: some View {
        Group {
            if contextMenu {
                content().contextMenu { menu }
            } else {
                Menu { menu } label: { content() }
            }
        }
        .modifier(VerseActionPresentation(actions: actions))
    }

    private var menu: some View {
        VerseActionMenu(ayah: ayah, translation: translation, contextMenu: contextMenu, actions: actions)
    }
}

struct VerseActionPresentation: ViewModifier {
    @Bindable var actions: VerseActionState
    /// Where the share popover points; a whole page points at its middle rather than its edges.
    var anchor: PopoverAttachmentAnchor = .rect(.bounds)

    func body(content: Content) -> some View {
        content
            // A popover beside the verse where there's room; a sheet, as before, on iPhone.
            .popover(item: $actions.sharedImage, attachmentAnchor: anchor) {
                AyahShareSheet(image: $0.image).presentationCompactAdaptation(.sheet)
            }
            .alert("Text copied", isPresented: $actions.copied) { Button("OK", role: .cancel) {} }
            .alert("Unable to save bookmark", isPresented: $actions.bookmarkFailed) { Button("OK", role: .cancel) {} }
            message: { Text("Please try again.") }
            .alert("Unable to create image", isPresented: $actions.shareFailed) { Button("OK", role: .cancel) {} }
    }
}

struct VerseActionMenu: View {
    let ayah: Ayah
    let translation: QuranTranslation?
    var contextMenu = true
    @Bindable var actions: VerseActionState
    @Environment(\.locale) private var locale
    @Environment(\.quranUserStore) private var store

    var body: some View {
        Button("Copy text", systemImage: "doc.on.doc") {
            Clipboard.copy(VerseShareContent(ayah: ayah, translation: translation, locale: locale).text)
            if !contextMenu {
                actions.copied = true
            }
        }
        Button("Share as image", systemImage: "square.and.arrow.up") {
            if let image = AyahImageRenderer.image(for: ayah, locale: locale, translation: translation,
                                                   highlights: store?.highlights(for: ayah.id, isHadith: false) ?? [])
            {
                actions.sharedImage = SharedAyah(image: image)
            } else {
                actions.shareFailed = true
            }
        }
        Divider()
        BookmarkButton(source: ayah.id, isHadith: false, excerpt: ayah.text, reference: ayah.id, failed: $actions.bookmarkFailed)
    }
}
