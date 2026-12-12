import SwiftUI
import KrempelCore

@main
struct KrempelApp: App {
    @StateObject private var prefs: KrempelPrefs
    @StateObject private var session: GameSession
    @StateObject private var shop: ProShop
    /// Marktschreier: Werbung der Gratisversion (LevelPlay; Pro werbefrei, Tests ohne SDK).
    @State private var crier: Crier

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
        let p = KrempelPrefs(store: defaults)
        _prefs = StateObject(wrappedValue: p)
        let feedback = Feedback(prefs: p, silent: switches.automated)
        _session = StateObject(wrappedValue: GameSession(catalog: Catalog.shared, switches: switches, feedback: feedback))
        _shop = StateObject(wrappedValue: ProShop(switches: switches))
        _crier = State(initialValue: Crier.live())
    }

    var body: some Scene {
        WindowGroup {
            MarketRoot()
                .environmentObject(prefs)
                .environmentObject(session)
                .environmentObject(shop)
                .environment(crier)
                .dynamicTypeSize(prefs.textSize.range)
                .tint(Fleamark.awning)
                .task {
                    await shop.recount()
                    session.setPro(shop.proInHand)
                    // Erst nach der Kaufprüfung: ein Pro-Kunde sieht nie einen Werbeplatz.
                    crier.verdict(pro: shop.proInHand)
                    await shop.stockShelf()
                }
                .onChange(of: shop.proInHand) { _, pro in
                    session.setPro(pro)
                    crier.tierFlip(pro: pro)
                }
                // 1.1 Herausforderung per Link (krempel://challenge?…); wird nur auf dem Gerät gelesen.
                .onOpenURL { url in
                    session.receive(url)
                }
        }
    }
}

/// Wurzel: Start, Händlerwahl, Lauf, Sammelbuch; Einstellungen und Paywall als Blätter.
struct MarketRoot: View {
    @EnvironmentObject private var session: GameSession
    @EnvironmentObject private var prefs: KrempelPrefs
    @EnvironmentObject private var shop: ProShop
    @Environment(Crier.self) private var crier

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
            BackroomView()
                .environmentObject(session)
                .environmentObject(prefs)
                .environmentObject(shop)
                .environment(crier)
                .dynamicTypeSize(prefs.textSize.range)
        }
        .sheet(isPresented: Binding(get: { session.invitation != nil },
                                    set: { if !$0 { session.dismissInvitation() } })) {
            InviteView()
                .environmentObject(session)
                .environmentObject(prefs)
                .environmentObject(shop)
                .environment(crier)
                .dynamicTypeSize(prefs.textSize.range)
        }
        .sheet(isPresented: $session.showPaywall) {
            ProTicketView()
                .environmentObject(session)
                .environmentObject(prefs)
                .environmentObject(shop)
                .environment(crier)
                .dynamicTypeSize(prefs.textSize.range)
        }
    }
}
