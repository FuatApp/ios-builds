import SwiftUI
import SwiftData
import StoreKit
import StudioKit

struct RootTabView: View {
    @Environment(SubscriptionManager.self) private var subs
    @Environment(WerbeSteuerung.self) private var werbung
    @Environment(\.scenePhase) private var phase

    private enum Reiter: Hashable { case pruefen, wissen, fristen, einstellungen }
    @State private var reiter: Reiter = .pruefen

    var body: some View {
        TabView(selection: $reiter) {
            PruefenView()
                .tabItem { Label("tab.pruefen", systemImage: "checkmark.seal") }
                .tag(Reiter.pruefen)
                .accessibilityIdentifier("tab.pruefen")
            // Einziger Werbeplatz der App: unten auf der Wissens-Übersicht, nur solange dieser Reiter aktiv ist.
            WissenView(werbeplatzAktiv: reiter == .wissen)
                .tabItem { Label("tab.wissen", systemImage: "book") }
                .tag(Reiter.wissen)
                .accessibilityIdentifier("tab.wissen")
            FristenView()
                .tabItem { Label("tab.fristen", systemImage: "calendar.badge.clock") }
                .tag(Reiter.fristen)
                .accessibilityIdentifier("tab.fristen")
            NavigationStack {
                SettingsView {
                    WerbeEinstellungen()
                    NebenkostenCheckSettingsSection()
                }
            }
            .tabItem { Label("tab.settings", systemImage: "gearshape.fill") }
            .tag(Reiter.einstellungen)
            .accessibilityIdentifier("tab.settings")
        }
        .task {
            // Abo ausgelaufen → Pro-Flächen fallen sauber auf Free zurück:
            // bestehende Abrechnungen bleiben vollständig erhalten und lesbar,
            // nur Ampel/§35a/PDF sind wieder gesperrt (Daten nie anfassen).
            // Produkte/Preise laden übers Netz und dürfen Werbeplatz und ATT-Dialog nicht aufhalten
            // (CI 19.12.2026: Platz kam > 20 s nicht). Der Kaufstatus kommt lokal aus StoreKit.
            async let vollstaendig: Void = subs.refresh()
            let abo = await Self.aboAktivLokal()
            // Werbung erst NACH der Kaufprüfung: ein Abonnent gilt nie, auch nicht kurz, als Gratisnutzer.
            await werbung.kaeufeGeprueft(vollversion: abo || subs.isPro)
            // Gratisversion: iOS fragt nach der Tracking-Erlaubnis gleich beim ersten Start.
            await werbung.beimStartFragen(appAktiv: phase == .active)
            await vollstaendig
        }
        .onChange(of: subs.isPro) { _, pro in
            // Kauf oder Wiederherstellen: Werbeplatz sofort weg; Abo-Ende: Gratisregeln gelten wieder.
            Task { await werbung.aboGeaendert(vollversion: pro) }
        }
        .onChange(of: phase) { _, neu in
            // Zurück in der App: Die Werbe-ID-Freigabe kann in den iOS-Einstellungen geändert worden sein.
            if neu == .active {
                werbung.freigabeAbgleichen()
                // Falls der Start-Task lief, bevor die App aktiv war: jetzt fragen (no-op, wenn erledigt).
                Task { await werbung.beimStartFragen(appAktiv: true) }
            }
        }
    }

    /// Aktives Abo laut lokal gespeicherten StoreKit-Transaktionen, ohne Netzabfrage.
    /// Dieselbe Prüfung wie `SubscriptionManager.updateEntitlement`, nur ohne Produkte zu laden.
    private static func aboAktivLokal() async -> Bool {
        let ids = Set(AppConfig.nebenkostenCheck.subscriptionProductIDs)
        for await ergebnis in Transaction.currentEntitlements {
            if case .verified(let t) = ergebnis, ids.contains(t.productID), t.revocationDate == nil {
                return true
            }
        }
        return false
    }
}
