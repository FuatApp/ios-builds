import SwiftUI
import KrempelCore

@main
struct KrempelApp: App {
    @StateObject private var prefs: Prefs
    @StateObject private var session: GameSession
    @StateObject private var shop: ProShop
    /// Werbung der Gratisversion (LevelPlay; Pro werbefrei, Tests ohne SDK).
    @StateObject private var hoarding: HoardingDesk

    init() {
        let switches = LaunchSwitches.current
        let defaults: UserDefaults
        if switches.automated {
            // UI-Tests und Screenshots starten immer mit frischen Einstellungen.
            defaults = UserDefaults(suiteName: "krempel.automation") ?? .standard
            defaults.removePersistentDomain(forName: "krempel.automation")
        } else {
            defaults = .standard
        }
        let p = Prefs(store: defaults)
        _prefs = StateObject(wrappedValue: p)
        let feedback = Feedback(prefs: p, silent: switches.automated)
        _session = StateObject(wrappedValue: GameSession(catalog: Catalog.shared, switches: switches, feedback: feedback))
        _shop = StateObject(wrappedValue: ProShop(switches: switches))
        _hoarding = StateObject(wrappedValue: HoardingDesk.live())
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(prefs)
                .environmentObject(session)
                .environmentObject(shop)
                .environmentObject(hoarding)
                .dynamicTypeSize(prefs.textSize.range)
                .tint(Fleamark.awning)
                .task {
                    await shop.syncOwnership()
                    session.setPro(shop.isPro)
                    // Erst nach der Kaufprüfung: ein Pro-Kunde sieht nie einen Werbeplatz.
                    hoarding.ownershipChecked(pro: shop.isPro)
                    await shop.load()
                }
                .onChange(of: shop.isPro) { _, pro in
                    session.setPro(pro)
                    hoarding.proChanged(pro)
                }
        }
    }
}

/// Wurzel: Start, Händlerwahl, Lauf, Sammelbuch; Einstellungen und Paywall als Blätter.
struct RootView: View {
    @EnvironmentObject private var session: GameSession
    @EnvironmentObject private var prefs: Prefs
    @EnvironmentObject private var shop: ProShop
    @EnvironmentObject private var hoarding: HoardingDesk

    var body: some View {
        ZStack {
            PaperBackground()
            switch session.route {
            case .start:
                StartView()
                    .transition(.opacity)
            case .merchants:
                MerchantPickView()
                    .transition(.move(edge: .trailing))
            case .run:
                RunView()
                    .transition(.opacity)
            case .book:
                BookView()
                    .transition(.move(edge: .bottom))
            }
        }
        .foregroundStyle(Fleamark.ink)
        .animation(.easeOut(duration: 0.2), value: session.route)
        .sheet(isPresented: $session.showSettings) {
            SettingsView()
                .environmentObject(session)
                .environmentObject(prefs)
                .environmentObject(shop)
                .environmentObject(hoarding)
                .dynamicTypeSize(prefs.textSize.range)
        }
        .sheet(isPresented: $session.showPaywall) {
            PaywallView()
                .environmentObject(session)
                .environmentObject(prefs)
                .environmentObject(shop)
                .environmentObject(hoarding)
                .dynamicTypeSize(prefs.textSize.range)
        }
    }
}
