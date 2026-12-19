import SwiftUI
import SwiftData
import StudioKit

@main
struct DoughyApp: App {
    private let container: ModelContainer
    /// Werbestreifen der Gratisversion (ab 1.1). Prüft die Käufe selbst, bevor er etwas zeigt.
    @State private var crumb: CrumbController

    init() {
        _crumb = State(initialValue: CrumbController.live(
            productIDs: AppConfig.doughy.subscriptionProductIDs))
        // UI-Smoke-Tests laufen deterministisch: in-memory Store + Onboarding zurückgesetzt.
        let isUITest = CommandLine.arguments.contains("-uitest")
        if isUITest {
            UserDefaults.standard.set(false, forKey: "studio.onboarding.completed")
        }
        // Kaputter Store → In-Memory-Fallback statt Launch-Crash (Studio-Lektion Audit 07/2026).
        container = Self.makeContainer(inMemory: isUITest)
        DemoData.seedIfRequested(into: container)
        #if DOUGHY_MARKETING
        // Reel-Aufnahme-Modus — existiert nur in der Marketing-Konfiguration, nie im Store-Build.
        MarketingMode.configure(container)
        #endif
    }

    private static func makeContainer(inMemory: Bool) -> ModelContainer {
        // Screenshot-Läufe + UI-Tests IMMER in-memory: ein persistierter EN-Seed würde
        // sonst den DE-Lauf überleben (Screenshot-Falle aus den Konventionen).
        if inMemory || CommandLine.arguments.contains("-uiScreenshots") {
            let volatile = ModelConfiguration(isStoredInMemoryOnly: true)
            if let container = try? ModelContainer(for: Starter.self, Feeding.self, Bake.self,
                                                   configurations: volatile) {
                return container
            }
        }
        do {
            return try ModelContainer(for: Starter.self, Feeding.self, Bake.self)
        } catch {
            // Persistenter Store defekt (Migration/Korruption): volatiler Container,
            // damit die App startet statt zu crashen.
            let volatile = ModelConfiguration(isStoredInMemoryOnly: true)
            do {
                return try ModelContainer(for: Starter.self, Feeding.self, Bake.self,
                                          configurations: volatile)
            } catch {
                fatalError("ModelContainer nicht erstellbar: \(error)")
            }
        }
    }

    var body: some Scene {
        WindowGroup {
            StudioRoot(config: .doughy) {
                RootTabView()
            }
            .environment(crumb)
        }
        .modelContainer(container)
    }
}
