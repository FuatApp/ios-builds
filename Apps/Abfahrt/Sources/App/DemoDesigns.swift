import Foundation

/// Studio-Bestand NUR für Testläufe. `-uitest` beginnt wie eine frische Installation (Gratis-Standard),
/// `-uiScreenshots` zeigt die reichen Zifferblätter. Fotos kommen aus `DemoData`.
/// Mit `-uiScreenshotsFree` greift auch hier die echte Pro-Grenze (`DesignGate.resolved`).
enum DemoDesigns {
    static func seed(into store: SharedStore) {
        guard LaunchFlags.isAutomation else { return }
        guard LaunchFlags.screenshots else {
            store.designBook = WidgetDesignBook()
            return
        }
        let designs: [String: WidgetDesign] = [
            WidgetKind.clock: WidgetDesign(face: .nixie, accent: .orange, tone: .black),
            WidgetKind.weather: WidgetDesign(face: .gauge, accent: .ice, tone: .midnight),
            WidgetKind.parking: WidgetDesign(face: .flip, accent: .signal, tone: .oxblood),
            WidgetKind.trips: WidgetDesign(face: .lcd, accent: .green, tone: .forest),
            WidgetKind.countdown: WidgetDesign(face: .splitFlap, accent: .amber, tone: .graphite),
            WidgetKind.photo: WidgetDesign(face: .photoOverlay, accent: .ink, tone: .black,
                                           dim: 0.25, showsInfoOnPhoto: true),
        ]
        store.designBook = WidgetDesignBook(designs: designs, cockpit: [
            // Seite 1 wird Screenshot 1: bewusst ohne Wetter-Kachel und ihre Pflicht-Kennzeichnung.
            WidgetKind.clock, WidgetKind.photo,
            WidgetKind.parking, WidgetKind.trips,
            WidgetKind.weather, WidgetKind.countdown,
        ])
    }
}
