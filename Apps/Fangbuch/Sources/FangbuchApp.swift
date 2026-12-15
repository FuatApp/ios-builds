import SwiftUI
import SwiftData
import StudioKit

@main
struct FangbuchApp: App {
    private let container: ModelContainer
    /// Werbeplatz der Gratisversion (ab 1.2). Startet erst nach der Kaufprüfung, siehe `JettyBoardKeeper`.
    @State private var jetty: JettyBoardKeeper

    init() {
        _jetty = State(initialValue: JettyBoardKeeper.live())
        // Kaputter Store → In-Memory-Fallback statt Launch-Crash (Studio-Lektion aus dem Audit 07/2026).
        container = Self.makeContainer()
        DemoData.seedIfRequested(into: container)
    }

    private static func makeContainer() -> ModelContainer {
        do {
            return try ModelContainer(for: Catch.self, Water.self, Trip.self, SpeciesRule.self)
        } catch {
            // Persistenter Store defekt (Migration/Korruption): volatiler Container,
            // damit die App startet statt zu crashen.
            let volatile = ModelConfiguration(isStoredInMemoryOnly: true)
            do {
                return try ModelContainer(for: Catch.self, Water.self, Trip.self,
                                          SpeciesRule.self, configurations: volatile)
            } catch {
                fatalError("ModelContainer nicht erstellbar: \(error)")
            }
        }
    }

    var body: some Scene {
        WindowGroup {
            StudioRoot(config: .fangbuch) {
                RootTabView()
                    .environment(jetty)
            }
        }
        .modelContainer(container)
    }
}
