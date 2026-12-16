import SwiftUI
import SwiftData
import StudioKit

enum AppTab: Hashable {
    case income
    case reserve
    case settings
}

struct RootTabView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Environment(SubscriptionManager.self) private var subs
    @Environment(BannerSlotModel.self) private var ads
    @State private var settings = TaxSettings()
    @State private var selectedTab: AppTab = .income

    var body: some View {
        TabView(selection: $selectedTab) {
            IncomeListView()
                .tabItem { Label("tab.income", systemImage: "list.bullet.rectangle.fill") }
                .tag(AppTab.income)
            ReserveDashboardView(selectedTab: $selectedTab)
                .tabItem { Label("tab.reserve", systemImage: "chart.pie.fill") }
                .tag(AppTab.reserve)
            AppSettingsView()
                .tabItem { Label("tab.settings", systemImage: "gearshape.fill") }
                .tag(AppTab.settings)
        }
        .environment(settings)
        .onAppear { WidgetBridge.refresh(context, settings: settings.snapshot) }
        // Werbung erst nach der Kaufprüfung (läuft erst nach dem Onboarding, hier im Tab-Root).
        .task { await ads.verifyPurchases() }
        .onChange(of: subs.isPro) { _, isPro in
            Task { await ads.proStatusChanged(isPro: isPro) }
        }
        .onChange(of: scenePhase) { _, phase in
            // Zurück in der App: Die Werbe-ID-Freigabe kann in den iOS-Einstellungen geändert worden sein.
            if phase == .active { ads.syncAdIDStatus() }
            // Beim Verlassen der App Widget-Daten aktualisieren.
            if phase != .active { WidgetBridge.refresh(context, settings: settings.snapshot) }
        }
    }
}
