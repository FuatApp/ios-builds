import SwiftUI

/// Bannerplatz (nur Start und Sammelbuch). Vor dem ersten „Weiter“ steht hier der Werbe-Hinweis,
/// danach das Banner; in Pro nichts. Andere Orte rendern nichts (HoardingSpot.carriesBanner).
struct HoardingSlot: View {
    @EnvironmentObject private var desk: HoardingDesk
    let spot: HoardingSpot

    var body: some View {
        if spot.carriesBanner {
            content
        }
    }

    @ViewBuilder
    private var content: some View {
        switch desk.phase {
        case .hidden:
            EmptyView()
        case .asking:
            question
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("hoarding.ask")
        case .starting:
            Color.clear
                .frame(height: 50)
                .accessibilityHidden(true)
        case .showing(let unit):
            banner(unit: unit)
                .frame(width: 320, height: 50)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(Fleamark.paperDeep)
                .overlay(alignment: .top) { Rectangle().fill(Fleamark.woodDark).frame(height: 2) }
                .accessibilityIdentifier("hoarding.banner")
        case .dummy:
            Text("hoarding.dummy")
                .font(.subheadline)
                .foregroundStyle(Fleamark.inkSoft)
                .frame(width: 320, height: 50)
                .overlay(Rectangle().strokeBorder(Fleamark.inkSoft, style: StrokeStyle(lineWidth: 2, dash: [6, 4])))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(Fleamark.paperDeep)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("hoarding.banner")
        }
    }

    @ViewBuilder
    private func banner(unit: String) -> some View {
        #if canImport(IronSource)
        HoardingBannerHost(unit: unit)
        #else
        Color.clear
        #endif
    }

    /// Neutraler Hinweis genau dort, wo später das Banner sitzt. Keine eigene Ja/Nein-Frage
    /// (Guideline 5.1.1(iv)): ein Knopf „Weiter“, danach fragt iOS selbst (ATT).
    private var question: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("hoarding.ask.title")
                .font(.headline)
            Text("hoarding.ask.body")
                .font(.subheadline)
                .foregroundStyle(Fleamark.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                Task { await desk.acknowledge() }
            } label: {
                Text("hoarding.ask.continue")
            }
            .buttonStyle(.signMoss)
            .accessibilityIdentifier("hoarding.ask.continue")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Fleamark.paperDeep)
        .overlay(alignment: .top) { Rectangle().fill(Fleamark.woodDark).frame(height: 2) }
    }
}

/// Abschnitt „Werbung“ in den Einstellungen: nur in der Gratisversion mit aktiver Einrichtung.
/// Kein eigener Schalter: zeigt den echten ATT-Status; geändert wird er in den iOS-Einstellungen.
struct HoardingPreference: View {
    @EnvironmentObject private var desk: HoardingDesk
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        if desk.offersPreference {
            Section {
                LabeledContent {
                    Text(statusKey)
                        .accessibilityIdentifier("settings.ads.status.value")
                } label: {
                    Text("settings.ads.status")
                }
                .accessibilityIdentifier("settings.ads.status")
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    Link(destination: url) { Text("settings.ads.open") }
                        .accessibilityIdentifier("settings.ads.open")
                }
            } header: {
                Text("settings.ads")
            } footer: {
                Text("settings.ads.footer")
            }
            .onAppear { desk.refreshTracking() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { desk.refreshTracking() }
            }
        }
    }

    private var statusKey: LocalizedStringKey {
        switch desk.tracking {
        case .authorized: return "settings.ads.status.authorized"
        case .denied: return "settings.ads.status.denied"
        case .restricted: return "settings.ads.status.restricted"
        case .notDetermined: return "settings.ads.status.notDetermined"
        }
    }
}
