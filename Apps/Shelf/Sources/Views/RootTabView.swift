import SwiftUI
import SwiftData
import StudioKit

struct RootTabView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Environment(SubscriptionManager.self) private var subs
    /// Werbeplatz der Gratisversion (ab 1.1). Lebt erst nach dem Onboarding, also nie im Onboarding.
    @State private var margin = MarginDesk.live()

    var body: some View {
        TabView {
            LibraryView()
                .tabItem { Label("tab.library", systemImage: "books.vertical.fill") }
            StatsView()
                .tabItem { Label("tab.stats", systemImage: "chart.bar.fill") }
            NavigationStack {
                SettingsView {
                    MarginSettingsSection()
                }
            }
            .tabItem { Label("tab.settings", systemImage: "gearshape.fill") }
        }
        .environment(margin)
        // Werbung erst NACH der Kaufprüfung; Pro und wiederhergestellte Käufe starten das SDK nie.
        .task { await margin.verifyPurchasesAndOpen(productIDs: AppConfig.shelf.subscriptionProductIDs,
                                                     knownPro: subs.isPro) }
        .onChange(of: subs.isPro) { _, isPro in margin.proStatusChanged(ownsPro: isPro) }
        .onAppear { WidgetBridge.refresh(context) }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                // Die Werbe-ID-Freigabe kann in den iOS-Einstellungen geändert worden sein.
                margin.syncIDAccess()
            } else {
                // Beim Verlassen der App Widget-Daten aktualisieren.
                WidgetBridge.refresh(context)
            }
        }
    }
}
