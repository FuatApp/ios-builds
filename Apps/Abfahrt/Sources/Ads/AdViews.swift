import SwiftUI
import UIKit

// MARK: - Banner

/// Werbefläche unten in der Fahrten-Liste. Erscheint nur, wenn `AdGate` es erlaubt (nie für Pro,
/// nie in Tests, nie vor der Einwilligung). Gekennzeichnet als „Anzeige".
struct AdBannerSlot: View {
    @EnvironmentObject private var ads: AdsManager
    @EnvironmentObject private var pro: ProStore

    var body: some View {
        if !pro.isPro && ads.mayShowBanner(.tripsBanner) {
            VStack(spacing: 4) {
                Text("ads.label")
                    .font(.caption2.weight(.semibold))
                    .tracking(1.2)
                    .foregroundStyle(Palette.inkDim)
                ProviderBanner(ads: ads)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
            }
            .padding(.top, 6)
            .padding(.bottom, 4)
            .background(Palette.panel)
            .accessibilityIdentifier("ads.banner")
        }
    }
}

/// Container für die Banner-Ansicht des aktiven Providers (320×50, unten zentriert).
/// Geladen wird erst, wenn der Container in einem Fenster hängt (LevelPlay braucht einen View-Controller).
private struct ProviderBanner: UIViewRepresentable {
    let ads: AdsManager

    func makeUIView(context: Context) -> BannerContainer {
        let container = BannerContainer()
        container.backgroundColor = .clear
        container.clipsToBounds = true
        guard let banner = ads.makeBanner() else { return container }
        banner.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(banner)
        NSLayoutConstraint.activate([
            banner.widthAnchor.constraint(equalToConstant: 320),
            banner.heightAnchor.constraint(equalToConstant: 50),
            banner.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            banner.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])
        container.banner = banner
        container.onWindow = { [weak ads] banner in
            ads?.loadBanner(banner, presenter: AdPresenter.topViewController())
        }
        container.onDestroy = { [weak ads] banner in
            ads?.destroyBanner(banner)
        }
        return container
    }

    func updateUIView(_ uiView: BannerContainer, context: Context) {}

    static func dismantleUIView(_ uiView: BannerContainer, coordinator: ()) {
        uiView.tearDown()
    }
}

/// Lädt den Banner genau einmal, sobald er sichtbar in einem Fenster hängt.
final class BannerContainer: UIView {
    var banner: UIView?
    var onWindow: (@MainActor (UIView) -> Void)?
    var onDestroy: (@MainActor (UIView) -> Void)?
    private var loaded = false

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil, !loaded, let banner else { return }
        loaded = true
        onWindow?(banner)
    }

    func tearDown() {
        if let banner {
            onDestroy?(banner)
            banner.removeFromSuperview()
        }
        banner = nil
        onWindow = nil
        onDestroy = nil
    }
}

// MARK: - Einwilligung (eigene Abfrage, EWR/UK/CH/unbekannt)

/// Gleichwertige Knöpfe Ja/Nein, Link zur Datenschutzerklärung. Bis zur Antwort keine Werbung.
struct AdConsentView: View {
    @EnvironmentObject private var ads: AdsManager
    @State private var answering = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 16) {
                Text("ads.consent.title")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Palette.ink)
                Text(LF("ads.consent.body", ads.partnerName))
                    .font(.subheadline)
                    .foregroundStyle(Palette.inkDim)
                    .fixedSize(horizontal: false, vertical: true)
                Link(destination: LegalLinks.privacy) {
                    HStack(spacing: 6) {
                        Text("ads.consent.privacy")
                        Image(systemName: "arrow.up.right")
                    }
                    .font(.subheadline)
                    .foregroundStyle(Palette.amber)
                }
                .accessibilityIdentifier("ads.consent.privacy")
                // Beide Antworten gleich groß, gleich gestaltet — keine Vorauswahl, kein Hervorheben.
                HStack(spacing: 12) {
                    Button { answer(.personalized) } label: { Text("ads.consent.yes") }
                        .accessibilityIdentifier("ads.consent.yes")
                    Button { answer(.nonPersonalized) } label: { Text("ads.consent.no") }
                        .accessibilityIdentifier("ads.consent.no")
                }
                .buttonStyle(AmberButtonStyle(filled: false))
                .disabled(answering)
                Text("ads.consent.footer")
                    .font(.caption)
                    .foregroundStyle(Palette.inkDim)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(22)
            .raisedPlate()
            .padding(20)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ads.consent")
    }

    private func answer(_ value: AdConsent) {
        answering = true
        Task {
            await ads.setConsent(value)
            answering = false
        }
    }
}

// MARK: - Einstellungen

/// Abschnitt „Werbe-Einstellungen": Schalter personalisiert/nicht personalisiert.
struct AdSettingsSection: View {
    @EnvironmentObject private var ads: AdsManager
    @EnvironmentObject private var pro: ProStore

    var body: some View {
        if ads.isConfigured && !pro.isPro {
            InstrumentSection(title: L("ads.settings.title")) {
                Toggle(isOn: Binding(
                    get: { ads.personalizedEnabled },
                    set: { on in Task { await ads.setConsent(on ? .personalized : .nonPersonalized) } }
                )) {
                    Text("ads.settings.personalized")
                        .foregroundStyle(Palette.ink)
                }
                .tint(Palette.amber)
                .disabled(ads.trackingRefused)
                .accessibilityIdentifier("ads.settings.personalized")
                if ads.trackingRefused {
                    // iOS-Tracking abgelehnt: personalisierte Werbung ist nur über die iOS-Einstellungen möglich.
                    Text("ads.settings.trackingOff")
                        .font(.subheadline)
                        .foregroundStyle(Palette.inkDim)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(LF("ads.settings.text", ads.partnerName))
                    .font(.subheadline)
                    .foregroundStyle(Palette.inkDim)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
