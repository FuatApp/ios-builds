import SwiftUI
import SwiftData
import UIKit
import StudioKit

/// Tab 3 „Fristen" (FREE — der Fristen-Wecker ist Kern-Mehrwert): Countdown je
/// Abrechnung für die Einwendungsfrist des Mieters (C2) + die Vermieter-Frist (C1),
/// optional lokale Erinnerungen (T−90/−30/−7). Alles aus Zugangsdatum + Zeitraum
/// berechnet (FormalCheck — §§ 187, 188 BGB).
struct FristenView: View {
    @Query(sort: \Abrechnung.zugangsdatum, order: .reverse)
    private var abrechnungen: [Abrechnung]

    @AppStorage("nkcheck.fristErinnerung") private var erinnerungAktiv = false
    @State private var notificationDenied = false
    @Environment(\.openURL) private var openURL

    private var calendar: Calendar { .current }

    var body: some View {
        NavigationStack {
            Group {
                if abrechnungen.isEmpty {
                    emptyState
                } else {
                    liste
                }
            }
            .navigationTitle("fristen.title")
        }
    }

    private var emptyState: some View {
        VStack(spacing: StudioSpacing.md) {
            Image(systemName: "calendar.badge.clock")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text("fristen.empty.title")
                .font(.studioTitle)
            Text("fristen.empty.subtitle")
                .font(.studioBody)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(StudioSpacing.lg)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var liste: some View {
        List {
            ForEach(abrechnungen) { abrechnung in
                FristenKarte(abrechnung: abrechnung, calendar: calendar)
            }

            Section {
                Toggle(isOn: erinnerungBinding) {
                    Label("fristen.erinnerung", systemImage: "bell.badge")
                }
                .accessibilityIdentifier("fristen.erinnerung")
                if notificationDenied {
                    VStack(alignment: .leading, spacing: StudioSpacing.xs) {
                        Text("fristen.erinnerung.denied")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Button("common.openSettings") {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                openURL(url)
                            }
                        }
                        .font(.caption.weight(.semibold))
                    }
                }
            } footer: {
                Text("fristen.erinnerung.hinweis")
            }

            Section {
                EmptyView()
            } footer: {
                // Konjunktiv-/Hinweisstil (CONTENT.md 4.3): keine Rechtsfolgen-Zusage.
                Text("fristen.disclaimer")
            }
        }
    }

    private var erinnerungBinding: Binding<Bool> {
        Binding(
            get: { erinnerungAktiv },
            set: { aktiv in
                if aktiv {
                    Task { @MainActor in await aktiviereErinnerungen() }
                } else {
                    erinnerungAktiv = false
                    entferneAlleErinnerungen()
                }
            }
        )
    }

    @MainActor
    private func aktiviereErinnerungen() async {
        let granted = await NotificationManager.requestAuthorization()
        if granted {
            erinnerungAktiv = true
            notificationDenied = false
            planeErinnerungen()
        } else {
            erinnerungAktiv = false
            notificationDenied = true
        }
    }

    /// Erinnerungen T−90/−30/−7 vor Ablauf der Einwendungsfrist jeder Abrechnung —
    /// nur zukünftige Termine. Diskreter Text (Sperrbildschirm!): kein Themenbezug.
    private func planeErinnerungen() {
        entferneAlleErinnerungen()
        for abrechnung in abrechnungen {
            let formal = FormalCheck.pruefe(
                .init(zeitraumBeginn: abrechnung.zeitraumBeginn,
                      zeitraumEnde: abrechnung.zeitraumEnde,
                      zugangsdatum: abrechnung.zugangsdatum),
                calendar: calendar)
            for tageVorher in [90, 30, 7] {
                guard let termin = calendar.date(byAdding: .day, value: -tageVorher,
                                                 to: formal.einwendungsfrist),
                      termin > .now else { continue }
                var components = calendar.dateComponents([.year, .month, .day], from: termin)
                components.hour = 10
                NotificationManager.schedule(
                    id: erinnerungsID(abrechnung: abrechnung, tageVorher: tageVorher),
                    title: String(localized: "notification.title"),
                    body: String(localized: "notification.body"),
                    date: components,
                    repeats: false)
            }
        }
    }

    private func entferneAlleErinnerungen() {
        for abrechnung in abrechnungen {
            for tageVorher in [90, 30, 7] {
                NotificationManager.cancel(
                    id: erinnerungsID(abrechnung: abrechnung, tageVorher: tageVorher))
            }
        }
    }

    private func erinnerungsID(abrechnung: Abrechnung, tageVorher: Int) -> String {
        "nkcheck.frist.\(abrechnung.id.uuidString).\(tageVorher)"
    }
}

/// Countdown-Karte einer Abrechnung: Einwendungsfrist (Hauptzähler) + Vermieter-Frist.
private struct FristenKarte: View {
    let abrechnung: Abrechnung
    let calendar: Calendar

    private var formal: FormalCheck.Ergebnis {
        FormalCheck.pruefe(.init(zeitraumBeginn: abrechnung.zeitraumBeginn,
                                 zeitraumEnde: abrechnung.zeitraumEnde,
                                 zugangsdatum: abrechnung.zugangsdatum),
                           calendar: calendar)
    }

    var body: some View {
        let ergebnis = formal
        let tage = FormalCheck.tageVerbleibend(bis: ergebnis.einwendungsfrist,
                                               heute: .now, calendar: calendar)
        Section {
            VStack(alignment: .leading, spacing: StudioSpacing.sm) {
                Text("fristen.einwendung.titel")
                    .font(.studioHeadline)
                if tage >= 0 {
                    Text("fristen.tage \(tage)")
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                        .foregroundStyle(tage > 30 ? Color.accentColor : .orange)
                        .accessibilityIdentifier("fristen.countdown")
                } else {
                    Text("fristen.abgelaufen")
                        .font(.studioTitle)
                        .foregroundStyle(.red)
                }
                Text("fristen.einwendung.datum \(Format.datum(ergebnis.einwendungsfrist))")
                    .font(.studioCaption)
                    .foregroundStyle(.secondary)

                Divider()

                Label {
                    Text(ergebnis.vermieterFristGewahrt
                         ? "fristen.vermieter.ok \(Format.datum(ergebnis.vermieterFrist))"
                         : "fristen.vermieter.verspaetet \(Format.datum(ergebnis.vermieterFrist))")
                        .font(.studioCaption)
                } icon: {
                    Image(systemName: ergebnis.vermieterFristGewahrt
                          ? "checkmark.circle" : "exclamationmark.triangle")
                        .foregroundStyle(ergebnis.vermieterFristGewahrt ? .green : .orange)
                }
                if !ergebnis.vermieterFristGewahrt {
                    // R3-Doppelhinweis: Nachforderung ↔ Guthaben, neutral.
                    Text("formal.hinweis.verspaetet")
                        .font(.studioCaption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 4)
        } header: {
            Text(abrechnung.titel)
        }
    }
}
