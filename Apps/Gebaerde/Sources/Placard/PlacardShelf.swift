import SwiftUI
import UIKit

/// Bannerplatz unten auf der Startseite (Gratisversion). Zuerst steht hier eine Info-Karte mit
/// „Weiter“ (danach die iOS-Tracking-Abfrage), dann das Banner; in Pro nichts. `suspended` = über der Startseite liegt gerade
/// eine Übung, ein Werkzeug, die Paywall oder die Einstellungen: dann wird das Banner abgebaut,
/// damit nie eine Anzeige unsichtbar im Hintergrund lädt.
struct PlacardShelf: View {
    @EnvironmentObject private var board: PlacardBoard
    let suspended: Bool

    var body: some View {
        if !suspended {
            content
        }
    }

    @ViewBuilder
    private var content: some View {
        switch board.phase {
        case .hidden:
            EmptyView()
        case .informing:
            notice
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("placard.shelf")
        case .starting:
            Color.clear
                .frame(height: 50)
                .accessibilityHidden(true)
        case .showing(let unit):
            adView(for: unit)
                .frame(width: 320, height: 50)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(PetrolPaper.paperDeep)
                .overlay(alignment: .top) { Rectangle().fill(PetrolPaper.hairline).frame(height: 1) }
                .accessibilityIdentifier("placard.shelf")
        case .dummy:
            Text("placard.dummy")
                .font(.caption)
                .foregroundStyle(PetrolPaper.graphiteSoft)
                .frame(width: 320, height: 50)
                .overlay(Rectangle().strokeBorder(PetrolPaper.graphiteSoft.opacity(0.4),
                                                  style: StrokeStyle(lineWidth: 1, dash: [5, 3])))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(PetrolPaper.paperDeep)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("placard.banner")
        }
    }

    @ViewBuilder
    private func adView(for unit: String) -> some View {
        #if canImport(IronSource)
        PlacardBannerHost(unit: unit)
        #else
        Color.clear
        #endif
    }

    /// Reine Info-Karte genau dort, wo später das Banner sitzt. Keine Auswahl, kein Abbrechen:
    /// ein einziger Knopf „Weiter“, der immer die iOS-Abfrage (ATT) auslöst (Guideline 5.1.1(iv)).
    private var notice: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("placard.info.title")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PetrolPaper.graphite)
            Text("placard.info.body")
                .font(.caption)
                .foregroundStyle(PetrolPaper.graphiteSoft)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                Task { await board.proceed() }
            } label: {
                Text("placard.info.next")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)
            .font(.caption.weight(.semibold))
            .tint(PetrolPaper.petrol)
            .accessibilityIdentifier("placard.info.next")
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PetrolPaper.paperDeep)
        .overlay(alignment: .top) { Rectangle().fill(PetrolPaper.hairline).frame(height: 1) }
    }
}

/// Abschnitt „Werbung“ in den Einstellungen: nur in der Gratisversion mit aktiver Einrichtung.
/// Zeigt den ECHTEN iOS-Status der Tracking-Erlaubnis. Kein eigener Schalter: ändern lässt sich
/// die Erlaubnis nur über iOS (vor der ersten Abfrage: „Erlauben“ löst die System-Abfrage aus).
struct PlacardPreference: View {
    @EnvironmentObject private var board: PlacardBoard

    var body: some View {
        if board.offersPreference {
            Section {
                LabeledContent {
                    Text(statusKey)
                } label: {
                    Text("prefs.placard.tailored")
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("prefs.placard.tailored")

                if board.tracking == .undetermined {
                    Button {
                        Task { await board.askTracking() }
                    } label: {
                        Text("prefs.placard.ask")
                    }
                    .accessibilityIdentifier("prefs.placard.ask")
                } else {
                    Link(destination: Self.systemSettings) { Text("prefs.placard.settings") }
                        .accessibilityIdentifier("prefs.placard.settings")
                }
            } header: {
                Text("prefs.placard")
            } footer: {
                Text(footerKey)
            }
            .onAppear { board.resyncConsentGrant() }
        }
    }

    /// Eigene Seite der App in den iOS-Einstellungen (dort liegt der Schalter „Tracking erlauben“).
    static let systemSettings = URL(string: UIApplication.openSettingsURLString)!

    private var statusKey: LocalizedStringKey {
        board.tracking == .authorized ? "prefs.placard.on" : "prefs.placard.off"
    }

    private var footerKey: LocalizedStringKey {
        switch board.tracking {
        case .authorized: return "prefs.placard.footer.on"
        case .denied, .restricted: return "prefs.placard.footer.denied"
        case .undetermined: return "prefs.placard.footer.open"
        }
    }
}
