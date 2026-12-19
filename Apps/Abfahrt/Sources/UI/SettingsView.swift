import SwiftUI
import StoreKit

enum LegalLinks {
    static let privacy = URL(string: "https://fuatapp.github.io/appsjedewoche-legal/abfahrt/privacy.html")!
    static let terms = URL(string: "https://fuatapp.github.io/appsjedewoche-legal/abfahrt/terms.html")!
    static let eula = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    static let contactMail = "info@saracai.de"
}

/// Einstellungen: Kauf, Rechtliches, Wetter-Attribution, Kontakt.
struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var pro: ProStore
    @EnvironmentObject private var ads: AdsManager
    @State private var showManageSubscription = false

    var body: some View {
        ScreenFrame(id: "screen.settings") {
            ScrollView {
                VStack(alignment: .leading, spacing: 30) {
                    InstrumentSection(title: L("settings.purchase")) {
                        HStack {
                            Text(pro.isPro ? L("settings.pro.owned") : L("settings.pro.free"))
                                .foregroundStyle(Palette.ink)
                            Spacer()
                            if pro.isPro { ProBadge() }
                        }
                        if !pro.isPro {
                            Button { model.showPaywall = true } label: { Text("settings.pro.show") }
                                .buttonStyle(AmberButtonStyle())
                        }
                        if pro.activePlan?.isSubscription == true {
                            Button { showManageSubscription = true } label: { Text("settings.pro.manage") }
                                .buttonStyle(AmberButtonStyle(filled: false))
                                .accessibilityIdentifier("settings.manageSubscription")
                        }
                        Button {
                            Task { await pro.restore() }
                        } label: {
                            Text(pro.activity == .restoring ? L("paywall.restoring") : L("paywall.restore"))
                        }
                        .buttonStyle(AmberButtonStyle(filled: false))
                        .disabled(pro.activity != nil)
                        .accessibilityIdentifier("settings.restore")
                    }

                    InstrumentSection(title: L("sounds.title")) {
                        Button { model.path.append(.sounds) } label: {
                            HStack {
                                Text("sounds.open").foregroundStyle(Palette.ink)
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(Palette.amberDim)
                            }
                            .padding(.vertical, 6)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("settings.sounds")
                    }

                    InstrumentSection(title: L("settings.weather")) {
                        Text("settings.weather.text")
                            .font(.subheadline)
                            .foregroundStyle(Palette.inkDim)
                            .fixedSize(horizontal: false, vertical: true)
                        WeatherAttributionView()
                    }

                    InstrumentSection(title: L("settings.legal")) {
                        linkRow("settings.privacy", url: LegalLinks.privacy)
                        linkRow("settings.terms", url: LegalLinks.terms)
                        linkRow("settings.eula", url: LegalLinks.eula)
                        if let mail = URL(string: "mailto:\(LegalLinks.contactMail)") {
                            linkRow("settings.contact", url: mail)
                        }
                    }

                    AdSettingsSection()

                    InstrumentSection(title: L("settings.data")) {
                        // Gratis-Version mit Werbung nennt den Partner; das Privacy Label deklariert dort Tracking.
                        Text(ads.isConfigured && !pro.isPro ? LF("ads.settings.data.text", ads.partnerName) : L("settings.data.text"))
                            .font(.subheadline)
                            .foregroundStyle(Palette.inkDim)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Text(LF("settings.version", appVersion))
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(Palette.scaleOff)
                }
                .padding(20)
            }
        }
        .manageSubscriptionsSheet(isPresented: $showManageSubscription)
        .navigationTitle(Text("settings.title"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private var appVersion: String {
        let info = Bundle.main.infoDictionary
        let v = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let b = info?["CFBundleVersion"] as? String ?? "1"
        return "\(v) (\(b))"
    }

    private func linkRow(_ key: String, url: URL) -> some View {
        Link(destination: url) {
            HStack {
                Text(L(key)).foregroundStyle(Palette.ink)
                Spacer()
                Image(systemName: "arrow.up.right").foregroundStyle(Palette.amberDim)
            }
            .padding(.vertical, 6)
        }
    }
}
