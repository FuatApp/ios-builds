import SwiftUI
import SwiftData
import StudioKit

struct RootTabView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Environment(SubscriptionManager.self) private var subs
    @Environment(ShowcaseCoordinator.self) private var showcase

    var body: some View {
        TabView {
            VaultListView()
                .tabItem { Label("tab.vault", systemImage: "archivebox.fill") }
                .accessibilityIdentifier("tab.vault")
            ExpiringView()
                .tabItem { Label("tab.expiring", systemImage: "clock.badge.exclamationmark") }
                .accessibilityIdentifier("tab.expiring")
            AppSettingsView()
                .tabItem { Label("tab.settings", systemImage: "gearshape.fill") }
                .accessibilityIdentifier("tab.settings")
        }
        // App-Start: Erinnerungen komplett neu planen (nach abgefeuerten/abgelaufenen Terminen
        // rutschen so die nächsten 60 nach) + Widget-Daten aktualisieren.
        .task { await refreshAll() }
        // Werbung: erst die eigene Kaufprüfung, dann (nur Gratis) Erklärung bzw. Banner. RootTabView
        // erscheint erst nach dem Onboarding, dort gibt es also nie Werbung.
        // Ab 1.3 fragt iOS (App-Tracking-Transparenz) gleich danach, sobald die App aktiv ist.
        .task {
            await showcase.ownershipChecked()
            await showcase.greetOnForeground(sceneActive: scenePhase == .active)
        }
        .onChange(of: subs.isPro) { _, isPro in
            showcase.storeSignal(isPro: isPro)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                // Werbe-ID-Freigabe kann in den iOS-Einstellungen geändert worden sein.
                showcase.resyncPermission()
                // Lief der Start-Task, bevor die App aktiv war, oder blieb iOS still: jetzt fragen
                // (tut nichts, wenn schon erledigt).
                Task { await showcase.greetOnForeground(sceneActive: true) }
                Task { await refreshAll() }
            }
        }
    }

    @MainActor
    private func refreshAll() async {
        let items = (try? context.fetch(FetchDescriptor<PurchaseItem>())) ?? []
        WidgetBridge.update(items: items)
        await NotificationScheduler.rescheduleAll(items: items)
    }
}
