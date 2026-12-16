import SwiftUI
import SwiftData
import StudioKit

@main
struct SideLedgerApp: App {
    private let container: ModelContainer
    /// Der eine Werbeplatz der Gratisversion. Startet nichts, bevor RootTabView die Käufe prüft.
    @State private var ads = BannerSlotModel.live()

    init() {
        // Kaputter Store → In-Memory-Fallback statt Launch-Crash (Studio-Lektion aus dem Audit 07/2026).
        container = Self.makeContainer()
        DemoData.seedIfRequested(into: container)
    }

    private static func makeContainer() -> ModelContainer {
        do {
            return try ModelContainer(for: IncomeEntry.self)
        } catch {
            // Persistenter Store defekt (Migration/Korruption): volatiler Container,
            // damit die App startet statt zu crashen.
            let volatile = ModelConfiguration(isStoredInMemoryOnly: true)
            do {
                return try ModelContainer(for: IncomeEntry.self, configurations: volatile)
            } catch {
                fatalError("ModelContainer nicht erstellbar: \(error)")
            }
        }
    }

    var body: some Scene {
        WindowGroup {
            StudioRoot(config: .sideLedger) {
                RootTabView()
                    .environment(ads)
            }
        }
        .modelContainer(container)
    }
}
