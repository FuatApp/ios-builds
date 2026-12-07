import SwiftUI

/// Bannerplatz (nur Start und Sammelbuch). Vor der ersten Antwort steht hier die Werbe-Frage,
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

    /// Keine Pop-up-Abfrage: die Frage steht genau dort, wo später das Banner sitzt.
    private var question: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("hoarding.ask.title")
                .font(.headline)
            Text("hoarding.ask.body")
                .font(.subheadline)
                .foregroundStyle(Fleamark.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button {
                    Task { await desk.answer(.tailored) }
                } label: {
                    Text("hoarding.ask.tailored")
                }
                .buttonStyle(.signMoss)
                .accessibilityIdentifier("hoarding.ask.tailored")

                Button {
                    Task { await desk.answer(.plain) }
                } label: {
                    Text("hoarding.ask.plain")
                }
                .buttonStyle(.signQuiet)
                .accessibilityIdentifier("hoarding.ask.plain")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Fleamark.paperDeep)
        .overlay(alignment: .top) { Rectangle().fill(Fleamark.woodDark).frame(height: 2) }
    }
}

/// Abschnitt „Werbung“ in den Einstellungen: nur in der Gratisversion mit aktiver Einrichtung.
struct HoardingPreference: View {
    @EnvironmentObject private var desk: HoardingDesk

    var body: some View {
        if desk.offersPreference {
            Section {
                Toggle(isOn: Binding(
                    get: { desk.choice == .tailored },
                    set: { wants in Task { await desk.answer(wants ? .tailored : .plain) } }
                )) {
                    Text("settings.ads.tailored")
                }
                .tint(Fleamark.moss)
                .accessibilityIdentifier("settings.ads.tailored")
            } header: {
                Text("settings.ads")
            } footer: {
                Text("settings.ads.footer")
            }
        }
    }
}
