import SwiftUI
import SwiftData
import StudioKit

/// 4 Tabs: Starter (Charakter-Home) · Backen · Rechner · Einstellungen.
struct RootTabView: View {
    @Environment(SubscriptionManager.self) private var subs
    @Environment(CrumbController.self) private var crumb
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView {
            StarterHomeView()
                .tabItem { Label("tab.starter", systemImage: "face.smiling") }
            BakeListView()
                .tabItem { Label("tab.bakes", systemImage: "birthday.cake.fill") }
            CalculatorView()
                .tabItem { Label("tab.calculator", systemImage: "percent") }
            AppSettingsView()
                .tabItem { Label("tab.settings", systemImage: "gearshape.fill") }
        }
        // Erst hier (nach dem Onboarding) entscheidet der Werbestreifen: eigene, lokale Kaufprüfung
        // zuerst, danach (nur Gratisversion) sofort der iOS-Dialog zur Tracking-Erlaubnis (ab 1.2).
        .task {
            await crumb.prepare()
            await crumb.ovenWarm(appActive: scenePhase == .active)
        }
        // Zurück im Vordergrund: Dialog nachholen, falls iOS ihn noch nicht gezeigt hat, und eine in
        // den iOS-Einstellungen geänderte Antwort übernehmen.
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await crumb.ovenWarm(appActive: true) }
        }
        // Kauf, Wiederherstellen oder Ablauf: Streifen sofort anpassen.
        .onChange(of: subs.isPro) { _, isPro in
            Task { await crumb.purchaseStateChanged(isPro: isPro) }
        }
    }
}
