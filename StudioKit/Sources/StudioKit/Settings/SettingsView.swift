import SwiftUI
import StoreKit

/// Standard-Einstellungen jeder App: Pro-Status, Restore, Abo verwalten, Bewerten, Terms/Privacy, Support.
/// Erfüllt zusammen mit der Paywall die Pflicht-Links aus App Review 3.1.2.
public struct SettingsView: View {
    @Environment(\.appConfig) private var config
    @Environment(SubscriptionManager.self) private var subs
    @Environment(\.openURL) private var openURL
    @Environment(\.requestReview) private var requestReview

    @State private var showPaywall = false
    /// Optionaler app-spezifischer Abschnitt (z.B. Einheiten, Erinnerungen).
    private let extraContent: AnyView?

    public init() { self.extraContent = nil }
    public init<Extra: View>(@ViewBuilder extra: () -> Extra) {
        self.extraContent = AnyView(extra())
    }

    public var body: some View {
        List {
            subscriptionSection
            if let extraContent { extraContent }
            if !config.crossPromo.isEmpty {
                CrossPromoSection()
            }
            aboutSection
        }
        .navigationTitle("settings.title")
        .paywall(isPresented: $showPaywall)
    }

    private var subscriptionSection: some View {
        Section {
            if subs.isPro {
                Label("settings.pro.active", systemImage: "checkmark.seal.fill")
                    .foregroundStyle(config.accent)
            } else {
                Button {
                    showPaywall = true
                } label: {
                    Label("settings.unlockPro", systemImage: "sparkles")
                }
            }
            Button("settings.restore") { Task { await subs.restore() } }
            Button("settings.manage") { openManageSubscriptions() }
        } header: {
            Text("settings.section.subscription")
        }
    }

    private var aboutSection: some View {
        Section {
            Button("settings.rate") {
                if let url = writeReviewURL {
                    openURL(url)
                } else {
                    requestReview()
                }
            }
            Button("settings.contact") { openURL(mailURL) }
            Button("settings.terms") { openURL(config.termsURL) }
            Button("settings.privacy") { openURL(config.privacyURL) }
            LabeledContent("settings.version", value: appVersion)
        } header: {
            Text("settings.section.about")
        }
    }

    /// Direktlink zum Bewertungsformular: öffnet immer, zählt nicht gegen das
    /// 3x/Jahr-Limit des System-Prompts. Ohne bekannte Store-ID Fallback auf requestReview().
    private var writeReviewURL: URL? {
        guard let id = config.appStoreID else { return nil }
        return URL(string: "https://apps.apple.com/app/id\(id)?action=write-review")
    }

    private func openManageSubscriptions() {
        // Apple-Standard-URL zum Verwalten von Abos.
        if let url = URL(string: "https://apps.apple.com/account/subscriptions") {
            openURL(url)
        }
    }

    private var mailURL: URL {
        URL(string: "mailto:\(config.supportEmail)?subject=\(config.appName)%20Support")
            ?? URL(string: "mailto:\(config.supportEmail)")!
    }

    private var appVersion: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(v) (\(b))"
    }
}
