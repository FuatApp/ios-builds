import SwiftUI
import SwiftData
import StudioKit

/// 5 Tabs (§6.0 + B1): Fänge · Ausflüge · Gewässer · Statistik · Einstellungen.
struct RootTabView: View {
    var body: some View {
        TabView {
            CatchListView()
                .tabItem { Label("tab.catches", systemImage: "fish.fill") }
            TripListView()
                .tabItem { Label("tab.trips", systemImage: "figure.fishing") }
            WaterListView()
                .tabItem { Label("tab.waters", systemImage: "drop.fill") }
            StatsView()
                .tabItem { Label("tab.stats", systemImage: "chart.bar.fill") }
            AppSettingsView()
                .tabItem { Label("tab.settings", systemImage: "gearshape.fill") }
        }
        // Erst hier (nach dem Onboarding) prüft Fangbuch Käufe und entscheidet über den Werbeplatz.
        .modifier(JettyBoardActivation())
    }
}
