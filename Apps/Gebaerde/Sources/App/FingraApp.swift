import SwiftUI
import SwiftData

@main
struct FingraApp: App {
    @StateObject private var model: FingraModel
    @StateObject private var store: FingraPurchases
    /// Werbung der Gratisversion (LevelPlay-Banner auf der Startseite, Pro werbefrei).
    @StateObject private var placard: PlacardBoard
    @Environment(\.scenePhase) private var scenePhase
    private let container: ModelContainer

    init() {
        let launch = LaunchOptions.current
        if launch.resetsState, let id = Bundle.main.bundleIdentifier {
            // UI-Tests und Screenshots starten immer mit leerem Zustand. Bewusst nicht über
            // Launch-Argumente pro Schlüssel: die würden spätere Schreibzugriffe überdecken.
            UserDefaults.standard.removePersistentDomain(forName: id)
        }
        let inMemory = launch.resetsState
        let config = ModelConfiguration(isStoredInMemoryOnly: inMemory)
        if let c = try? ModelContainer(for: LetterRecord.self, configurations: config) {
            container = c
        } else {
            // Letzter Ausweg statt Absturz: Fortschritt nur für diese Sitzung.
            container = try! ModelContainer(for: LetterRecord.self,
                                            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        }
        let m = FingraModel(launch: launch)
        if launch.screenshots {
            m.onboarded = true
            DemoProgress.seed(into: container.mainContext, model: m)
        }
        _model = StateObject(wrappedValue: m)
        _store = StateObject(wrappedValue: FingraPurchases())
        _placard = StateObject(wrappedValue: PlacardBoard.live())
    }

    var body: some Scene {
        WindowGroup {
            FingraShell()
                .environmentObject(model)
                .environmentObject(store)
                .environmentObject(placard)
                .task {
                    await store.reconcileEntitlements()
                    // Erst nach der Kaufprüfung: ein Pro-Kunde sieht nie einen Werbeplatz.
                    placard.purchasesVerified(hasPro: store.isPro)
                    await store.load()
                }
                .onChange(of: store.isPro) { _, pro in
                    placard.tierMoved(toPro: pro)
                }
                .onChange(of: scenePhase) { _, phase in
                    // Tracking-Erlaubnis kann in den iOS-Einstellungen geändert worden sein.
                    if phase == .active { placard.resyncConsentGrant() }
                }
        }
        .modelContainer(container)
    }
}

/// Schalter aus den Launch-Argumenten (nur Tests und Screenshots setzen sie).
struct LaunchOptions {
    /// Leerer Zustand, Fortschritt nur im Speicher.
    let uiTest: Bool
    /// Synthetische Handpunkte statt Kamera (immer im Simulator).
    let syntheticHands: Bool
    /// Demo-Fortschritt für Store-Screenshots.
    let screenshots: Bool

    var resetsState: Bool { uiTest || screenshots }

    static let current: LaunchOptions = {
        let args = ProcessInfo.processInfo.arguments
        #if targetEnvironment(simulator)
        let simulator = true
        #else
        let simulator = false
        #endif
        return LaunchOptions(uiTest: args.contains("-fingraUITest"),
                             syntheticHands: simulator || args.contains("-fingraSyntheticHands"),
                             screenshots: args.contains("-fingraScreenshots"))
    }()
}
