import Foundation

/// Startparameter für Tests und Store-Bilder. In der normalen App ist keiner gesetzt.
///  -lumenspurUITest       leere Galerie in einem Temp-Ordner, Attrappe statt „Fotos“, kein Werbe-SDK
///  -lumenspurScreens      wie UITest, zusätzlich Galerie mit Beispielen aus der eigenen Pipeline
///  -lumenspurScene <name> Startbild für Store-Bilder: home, finder, develop-writing, develop-trails,
///                         develop-silk, develop-sparks, shelf, leaflet
///  -lumenspurPro          tut so, als wäre Pro gekauft (nur zusammen mit einem der beiden oberen)
///  -lumenspurNoLens       verhält sich wie ein Gerät ohne Kamera (UI-Test des Ausweichwegs)
struct BootArgs: Equatable {
    let scripted: Bool
    let lensless: Bool
    let showcase: Bool
    let pretendPro: Bool
    let scene: String?

    init(_ arguments: [String]) {
        let tests = arguments.contains("-lumenspurUITest")
        showcase = arguments.contains("-lumenspurScreens")
        scripted = tests || showcase
        pretendPro = scripted && arguments.contains("-lumenspurPro")
        lensless = scripted && arguments.contains("-lumenspurNoLens")
        if scripted, let at = arguments.firstIndex(of: "-lumenspurScene"), at + 1 < arguments.count {
            scene = arguments[at + 1]
        } else {
            scene = nil
        }
    }

    static let live = BootArgs(ProcessInfo.processInfo.arguments)
}
