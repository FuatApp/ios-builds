import SwiftUI
import SwiftData
import StudioKit

@main
struct NebenkostenCheckApp: App {
    private let container: ModelContainer
    /// Werbeplatz der Gratisversion (ab 1.2). Startet nichts, bevor RootTabView die Käufe geprüft hat.
    @State private var werbung = WerbeSteuerung.fuerDieseApp()

    init() {
        // UI-Smoke-Tests laufen deterministisch: in-memory Store + Onboarding
        // zurückgesetzt (bekannte Falle — Muster SkinDiary/Belegtresor).
        let isUITest = CommandLine.arguments.contains("-uitest")
        if isUITest {
            UserDefaults.standard.set(false, forKey: "studio.onboarding.completed")
        }
        // Screenshot-Läufe ebenfalls in-memory: Demo-Seed verschmutzt nie echte Daten.
        let isScreenshots = CommandLine.arguments.contains("-uiScreenshots")
        container = Self.makeContainer(inMemory: isUITest || isScreenshots)
        DemoData.seedIfRequested(into: container)
    }

    var body: some Scene {
        WindowGroup {
            StudioRoot(config: .nebenkostenCheck) {
                RootTabView()
            }
            .environment(werbung)
        }
        .modelContainer(container)
    }

    private static func makeContainer(inMemory: Bool) -> ModelContainer {
        let schema = Schema([Abrechnung.self, Kostenposition.self])
        do {
            let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory)
            return try ModelContainer(for: schema, configurations: [config])
        } catch {
            // Letzter Ausweg: flüchtiger Store statt Crash beim Start.
            do {
                let fallback = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
                return try ModelContainer(for: schema, configurations: [fallback])
            } catch {
                fatalError("ModelContainer konnte nicht erzeugt werden: \(error)")
            }
        }
    }
}
