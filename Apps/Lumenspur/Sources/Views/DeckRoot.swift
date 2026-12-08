import SwiftUI

/// Navigationsrahmen: Startbildschirm mit Galerie und Einstellungen als Seiten, Sucher/Rechnung/Ergebnis
/// als Vollbild, Pro-Seite als Blatt.
struct DeckRoot: View {
    @Environment(Workbench.self) private var bench

    var body: some View {
        @Bindable var bench = bench
        NavigationStack(path: $bench.pages) {
            HomeDeck()
                .navigationDestination(for: Workbench.Page.self) { page in
                    switch page {
                    case .shelf: ShelfScreen()
                    case .knobs: KnobsScreen()
                    }
                }
        }
        .fullScreenCover(item: $bench.stage) { stage in
            Group {
                switch stage {
                case .finder:
                    if let model = bench.finder { FinderScreen(model: model) }
                case .processing:
                    ProcessingScreen()
                case .develop:
                    if let session = bench.develop { DevelopScreen(session: session) }
                }
            }
            .environment(bench)
            .environment(bench.lantern)
            .sheet(item: $bench.leaflet) { reason in
                ProLeaflet(reason: reason).environment(bench).environment(bench.lantern)
            }
        }
        .sheet(item: Binding(get: { bench.stage == nil ? bench.leaflet : nil },
                             set: { bench.leaflet = $0 })) { reason in
            ProLeaflet(reason: reason).environment(bench).environment(bench.lantern)
        }
    }
}
