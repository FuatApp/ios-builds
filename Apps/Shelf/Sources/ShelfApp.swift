import SwiftUI
import SwiftData
import StudioKit

@main
struct ShelfApp: App {
    private let container: ModelContainer

    init() {
        // Kaputter Store → In-Memory-Fallback statt Launch-Crash (Studio-Lektion aus dem Audit 07/2026).
        container = Self.makeContainer()
        DemoData.seedIfRequested(into: container)
    }

    private static func makeContainer() -> ModelContainer {
        do {
            return try ModelContainer(for: Book.self, ReadingSession.self)
        } catch {
            // Persistenter Store defekt (Migration/Korruption): volatiler Container,
            // damit die App startet statt zu crashen.
            let volatile = ModelConfiguration(isStoredInMemoryOnly: true)
            do {
                return try ModelContainer(for: Book.self, ReadingSession.self, configurations: volatile)
            } catch {
                fatalError("ModelContainer nicht erstellbar: \(error)")
            }
        }
    }

    var body: some Scene {
        WindowGroup {
            StudioRoot(config: .shelf) {
                RootTabView()
            }
        }
        .modelContainer(container)
    }
}
