import SwiftUI

@main
struct LumenspurApp: App {
    @State private var bench = Workbench(boot: .live)
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            DeckRoot()
                .environment(bench)
                .environment(bench.lantern)
                .preferredColorScheme(.dark)
                .tint(Look.ember)
                .task {
                    await bench.launch()
                    bench.openScene()
                }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active: bench.lantern.recheckStance()
            case .background: bench.finder?.movedToBackground()
            default: break
            }
        }
    }
}

extension Workbench {
    /// Startbild für Store-Bilder (-lumenspurScene), nur in Testläufen gesetzt.
    func openScene() {
        guard let scene = boot.scene else { return }
        switch scene {
        case "finder": openFinder(.lightPaint)
        case "shelf": pages = [.shelf]
        case "knobs": pages = [.knobs]
        case "leaflet": leaflet = .longerExposure
        case let name where name.hasPrefix("develop-") || name.hasPrefix("clip-"):
            let clip = name.split(separator: "-").last.map(String.init)
            let mode = ShotMode.allCases.first { $0.demoClip == clip } ?? .lightPaint
            selected = mode
            showcaseDevelop(mode, facet: name.hasPrefix("clip-") ? .clip : .photo)
        case let name where name.hasPrefix("home-"):
            selected = ShotMode(rawValue: String(name.dropFirst(5))) ?? .lightPaint
        default: break
        }
    }
}
