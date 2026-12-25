import SwiftUI

struct OnboardingView: View {
    @Environment(AppModel.self) private var model
    private var step: Int {
        model.onboardingStep
    }

    @State private var requestingNotifications = false
    @State private var notificationsDenied = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    stepContent
                }
                .frame(maxWidth: 560, alignment: .leading)
                .padding(24)
                .clearOfFold()
            }
            .background(Color.groupedBackground)
            .navigationTitle("Set up Muntathir")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if step > 0 {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Back", systemImage: "chevron.backward") { model.moveOnboarding(by: -1) }
                            .disabled(requestingNotifications)
                            .accessibilityIdentifier("onboarding-back")
                    }
                }
            }
        }
        .tint(.accentColor)
    }

    /// Welcome (with the app language), then prayer reminders. The location is asked for on Today,
    /// and the calculation method keeps its default until changed in Settings.
    @ViewBuilder private var stepContent: some View {
        if step == 0 {
            Image(systemName: "moon.stars")
                .font(.largeTitle)
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            Text("Welcome to Muntathir")
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
            Text("A companion for your daily worship.")
            Label("Prayer times for your location", systemImage: "sun.max")
            Label("Hijri calendar and observances", systemImage: "calendar")
            Label("Find the direction of Qibla", systemImage: "location.north.circle")
            VStack(spacing: 12) {
                Button { model.moveOnboarding(by: 1) } label: {
                    Text("Get started").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .accessibilityIdentifier("onboarding-continue")
                AppLanguageLink()
                    .frame(maxWidth: .infinity)
                    .buttonStyle(.bordered)
                    .controlSize(.large)
            }
        } else {
            Text("Prayer reminders")
                .font(.title.bold())
                .accessibilityAddTraits(.isHeader)
            Text("Enable notifications for your selected prayers. You can adjust reminders in Settings.")
            Text("Alerts are scheduled for up to 10 days. Open the app regularly to refresh them.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            if notificationsDenied {
                Text("Notifications are disabled. Enable them in system Settings.")
                Button("Finish setup") { model.completeOnboarding() }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("onboarding-finish")
            } else {
                Button("Enable notifications") {
                    requestingNotifications = true
                    Task {
                        let allowed = await model.notifications.authorize()
                        requestingNotifications = false
                        if allowed {
                            model.completeOnboarding()
                        } else {
                            notificationsDenied = true
                        }
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(requestingNotifications)
                Button("Not now") { model.completeOnboarding() }
                    .disabled(requestingNotifications)
                    .accessibilityIdentifier("onboarding-finish")
                if requestingNotifications {
                    ProgressView()
                }
            }
        }
    }
}
