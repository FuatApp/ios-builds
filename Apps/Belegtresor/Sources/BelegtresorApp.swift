import SwiftUI
import SwiftData
import StudioKit

@main
struct BelegtresorApp: App {
    private let container: ModelContainer
    /// Werbeplatz der Gratisversion (ab 1.2). Startet nichts, bevor RootTabView die Käufe geprüft hat.
    @State private var showcase: ShowcaseCoordinator

    init() {
        // UI-Smoke-Tests laufen deterministisch: in-memory Store + Onboarding zurückgesetzt.
        let isUITest = CommandLine.arguments.contains("-uitest")
        if isUITest {
            UserDefaults.standard.set(false, forKey: "studio.onboarding.completed")
        }
        container = Self.makeContainer(inMemory: isUITest)
        DemoData.seedIfRequested(into: container)
        _showcase = State(initialValue: ShowcaseCoordinator.live(productIDs: AppConfig.belegtresor.subscriptionProductIDs))
    }

    var body: some Scene {
        WindowGroup {
            StudioRoot(config: .belegtresor) {
                RootTabView()
            }
            .environment(showcase)
        }
        .modelContainer(container)
    }

    private static func makeContainer(inMemory: Bool) -> ModelContainer {
        let schema = Schema([PurchaseItem.self, ReceiptPhoto.self])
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
