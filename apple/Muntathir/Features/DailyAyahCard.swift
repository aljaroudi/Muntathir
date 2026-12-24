import SwiftUI

struct DailyAyahCard: View {
    let ayah: Ayah
    var skyBackground = false
    @Environment(\.locale) private var locale

    private var dailyTranslation: QuranTranslation? {
        guard ayah.selectedTranslationText != nil else { return nil }
        return QuranTranslation.catalog.first { ayah.translations[$0.id] != nil }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Label("Daily ayah", systemImage: "book.closed")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                Spacer()
                VerseActions(ayah: ayah, translation: dailyTranslation, identifier: "share-daily-ayah")
            }
            HighlightText(text: ayah.text, source: ayah.id, block: "arabic", arabic: true, centered: true)
                .accessibilityIdentifier("daily-ayah-text")
                .textSelection(.enabled)
            if let translation = ayah.selectedTranslationText {
                HighlightText(text: translation, source: ayah.id, block: dailyTranslation?.id ?? "", centered: true)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .environment(\.layoutDirection, dailyTranslation.map { Locale(identifier: $0.language).language.characterDirection == .rightToLeft } == true ? .rightToLeft : .leftToRight)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("daily-ayah-translation")
            }
            Text(QuranReference.display(ayah.id, locale: locale))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .readingColumn()
        .padding(20)
        .background {
            if skyBackground {
                SkyCardSurface()
            } else {
                AyahBackground()
            }
        }
        .clipShape(.rect(cornerRadius: 28))
        .overlay {
            RoundedRectangle(cornerRadius: 28)
                .strokeBorder(Color.accentColor.opacity(0.15), lineWidth: 1)
                .allowsHitTesting(false)
        }
    }
}

struct AyahText: View {
    let ayah: Ayah
    @AppStorage("showArabicDiacritics") private var showMarks = true
    var alignment: TextAlignment = .leading
    var adjustable = true
    var body: some View {
        Text(showMarks ? ayah.text : ArabicDisplay.plain(ayah.text))
            .readingText(arabic: true, adjustable: adjustable)
            .multilineTextAlignment(alignment)
            .frame(maxWidth: .infinity, alignment: alignment == .center ? .center : .leading)
            .fixedSize(horizontal: false, vertical: true)
            .environment(\.layoutDirection, .rightToLeft)
    }
}

struct AyahShareArtwork: View {
    let ayah: Ayah
    var translation: QuranTranslation?
    var highlights: [ReadingHighlight] = []
    @Environment(\.locale) private var locale
    var body: some View {
        ShareArtwork(reference: VerseShareContent(ayah: ayah, translation: translation, locale: locale).imageReference) {
            ShareHighlightText(text: AttributedString(ayah.text), highlights: highlights, block: "arabic")
                .readingText(arabic: true, adjustable: false)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .fixedSize(horizontal: false, vertical: true)
                .environment(\.layoutDirection, .rightToLeft)
            if let translation, let text = ayah.translations[translation.id] {
                ShareRule()
                ShareHighlightText(text: AttributedString(text), highlights: highlights, block: translation.id)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(ShareArtworkColors.secondary)
                    .frame(maxWidth: .infinity)
                    .fixedSize(horizontal: false, vertical: true)
                    .environment(\.layoutDirection, Locale(identifier: translation.language).language.characterDirection == .rightToLeft ? .rightToLeft : .leftToRight)
            }
        }
    }
}

/// The shared image palette; Android's `ShareArtworkColors` uses the same values.
enum ShareArtworkColors {
    static let paper = Color(red: 0xFA / 255, green: 0xF6 / 255, blue: 0xEC / 255)
    static let ink = Color(red: 0x1F / 255, green: 0x2A / 255, blue: 0x26 / 255)
    static let secondary = Color(red: 0x4A / 255, green: 0x55 / 255, blue: 0x4F / 255)
    static let tertiary = Color(red: 0x6B / 255, green: 0x74 / 255, blue: 0x6F / 255)
    static let hairline = Color(red: 0xD9 / 255, green: 0xD2 / 255, blue: 0xC0 / 255)
    static let accent = Color(red: 0x0D / 255, green: 0x66 / 255, blue: 0x4F / 255)
}

/// The short accent line between the Arabic and its translation.
struct ShareRule: View {
    var body: some View {
        Rectangle().fill(ShareArtworkColors.accent).frame(width: 28, height: 1)
    }
}

/// A flat paper card at least 4:3, with the text centered above a reference and app footer.
struct ShareArtwork<Content: View>: View {
    let reference: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            VStack(spacing: 24) { content }
                .foregroundStyle(ShareArtworkColors.ink)
            Spacer(minLength: 40)
            ShareFooter(reference: reference)
        }
        .padding(.horizontal, 40)
        .padding(.top, 48)
        .padding(.bottom, 28)
        .frame(width: ShareImageRenderer.width)
        .frame(minHeight: ShareImageRenderer.minimumHeight)
        .background(ShareArtworkColors.paper)
    }
}

private struct ShareFooter: View {
    let reference: String

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            Text(reference)
                .font(.footnote.monospacedDigit())
                .foregroundStyle(ShareArtworkColors.tertiary)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 8) {
                Image("ShareMark")
                    .resizable()
                    .frame(width: 28, height: 28)
                    .clipShape(.rect(cornerRadius: 7))
                VStack(alignment: .leading, spacing: 0) {
                    Text("Muntathir")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(ShareArtworkColors.accent)
                    // The left-to-right mark keeps ".com" after the Arabic name.
                    Text(verbatim: "\u{200E}منتظر.com")
                        .font(.caption2)
                        .foregroundStyle(ShareArtworkColors.tertiary)
                }
            }
            .fixedSize()
        }
        .padding(.top, 14)
        .overlay(alignment: .top) {
            Rectangle().fill(ShareArtworkColors.hairline).frame(height: 1)
        }
    }
}

@MainActor enum ShareImageRenderer {
    static let width: CGFloat = 540
    /// 4:3, so short verses get some air without a mostly empty card.
    static let minimumHeight: CGFloat = 405
    static let maximumHeight: CGFloat = 960

    private static func prepared(_ artwork: some View, locale: Locale) -> some View {
        artwork.environment(\.locale, locale)
            .environment(\.layoutDirection, locale.language.characterDirection == .rightToLeft ? .rightToLeft : .leftToRight)
            .environment(\.colorScheme, .light)
            .dynamicTypeSize(.large)
            .fixedSize(horizontal: false, vertical: true)
    }

    static func fits(height: CGFloat) -> Bool {
        height.isFinite && height > 0 && ceil(height) <= maximumHeight
    }

    static func canShare(_ artwork: some View, locale: Locale) -> Bool {
        #if os(macOS)
            let host = NSHostingController(rootView: prepared(artwork, locale: locale))
        #else
            let host = UIHostingController(rootView: prepared(artwork, locale: locale))
        #endif
        return fits(height: host.sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude)).height)
    }

    static func image(_ artwork: some View, locale: Locale) -> PlatformImage? {
        guard canShare(artwork, locale: locale) else { return nil }
        let renderer = ImageRenderer(content: prepared(artwork, locale: locale))
        renderer.scale = 2
        renderer.isOpaque = true
        #if os(macOS)
            guard let image = renderer.nsImage, image.size.height * renderer.scale <= 1920 else { return nil }
        #else
            guard let image = renderer.uiImage, image.size.height * image.scale <= 1920 else { return nil }
        #endif
        return image
    }
}

@MainActor enum AyahImageRenderer {
    static func canShare(_ ayah: Ayah, locale: Locale, translation: QuranTranslation? = nil, highlights: [ReadingHighlight] = []) -> Bool {
        ShareImageRenderer.canShare(AyahShareArtwork(ayah: ayah, translation: translation, highlights: highlights), locale: locale)
    }

    static func image(for ayah: Ayah, locale: Locale, translation: QuranTranslation? = nil, highlights: [ReadingHighlight] = []) -> PlatformImage? {
        ShareImageRenderer.image(AyahShareArtwork(ayah: ayah, translation: translation, highlights: highlights), locale: locale)
    }
}

struct SharedAyah: Identifiable {
    let id = UUID()
    let image: PlatformImage
}

#if os(macOS)
    /// macOS has no activity sheet; show what's being shared with a standard share button.
    struct AyahShareSheet: View {
        let items: [Any]
        @Environment(\.dismiss) private var dismiss

        init(items: [Any]) {
            self.items = items
        }

        init(image: NSImage) {
            self.init(items: [image])
        }

        var body: some View {
            VStack(spacing: 16) {
                if let image = items.first(where: { $0 is NSImage }) as? NSImage {
                    let preview = Image(nsImage: image)
                    preview.resizable().scaledToFit().frame(maxWidth: 360, maxHeight: 480)
                    ShareLink(item: preview, preview: SharePreview(Text("Muntathir"), image: preview))
                } else if let text = items.first(where: { $0 is String }) as? String {
                    ScrollView { DictionarySelectableText(text: text).frame(maxWidth: .infinity, alignment: .leading) }
                        .frame(width: 360, height: 240)
                    ShareLink(item: text)
                }
            }
            .padding(24)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
#else
    struct AyahShareSheet: UIViewControllerRepresentable {
        let items: [Any]
        init(items: [Any]) {
            self.items = items
        }

        init(image: UIImage) {
            self.init(items: [image])
        }

        func makeUIViewController(context _: Context) -> UIActivityViewController {
            UIActivityViewController(activityItems: items, applicationActivities: nil)
        }

        func updateUIViewController(_: UIActivityViewController, context _: Context) {}

        /// Fills a sheet; a popover proposes no size, so it gets the activity sheet's usual one.
        func sizeThatFits(_ proposal: ProposedViewSize, uiViewController _: UIActivityViewController, context _: Context) -> CGSize? {
            CGSize(width: proposal.width ?? 375, height: proposal.height ?? 540)
        }
    }
#endif

#if DEBUG
    let exampleAyah = Ayah(
        surah: 26,
        number: 114,
        text: "وَمَآ أَنَا۠ بِطَارِدِ ٱلْمُؤْمِنِينَ"
    )

    #Preview("Daily ayah") {
        DailyAyahCard(ayah: exampleAyah)
            .padding()
    }

    #Preview("Daily ayah — dark Arabic") {
        DailyAyahCard(ayah: exampleAyah)
            .padding().preferredColorScheme(.dark)
            .environment(\.locale, Locale(identifier: "ar"))
            .environment(\.layoutDirection, .rightToLeft)
    }

    #Preview("Shared image") {
        AyahShareArtwork(ayah: exampleAyah)
    }
#endif
