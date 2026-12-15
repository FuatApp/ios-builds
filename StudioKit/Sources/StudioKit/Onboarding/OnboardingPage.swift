import SwiftUI

/// Eine Onboarding-Seite, rein daten-getrieben — pro App in `AppConfig.onboardingPages` definiert.
public struct OnboardingPage: Identifiable, Sendable {
    public let id = UUID()
    public let systemImage: String
    public let title: LocalizedStringResource
    public let subtitle: LocalizedStringResource

    public init(systemImage: String, title: LocalizedStringResource, subtitle: LocalizedStringResource) {
        self.systemImage = systemImage
        self.title = title
        self.subtitle = subtitle
    }
}

public extension OnboardingPage {
    static let previewPages: [OnboardingPage] = [
        .init(systemImage: "sparkles", title: "Welcome", subtitle: "A short benefit-driven subtitle."),
        .init(systemImage: "chart.bar.fill", title: "Insights", subtitle: "See your patterns over time."),
        .init(systemImage: "lock.open.fill", title: "Get started", subtitle: "Free to try, no account needed.")
    ]
}
