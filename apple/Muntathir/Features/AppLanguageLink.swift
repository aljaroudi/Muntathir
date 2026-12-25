import SwiftUI

struct AppLanguageLink: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button("App language", systemImage: "globe") {
            openURL(Self.settingsURL)
        }
        .accessibilityIdentifier("app-language-settings")
    }

    private static var settingsURL: URL {
        URL(string: UIApplication.openSettingsURLString)!
    }
}
