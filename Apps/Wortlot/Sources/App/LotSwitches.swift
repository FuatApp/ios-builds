import Foundation

/// Startschalter für UI-Tests und Store-Bilder.
/// -wortlotUITest   Speicher nur im RAM, festes Salz, ohne Werbe-SDK, Schnelldurchlauf-Knopf in der Lotung.
/// -wortlotShowcase Vorführzustand (abgeschlossene Lotung, Tageswörter, Wiederholungen).
/// -wortlotWorld de|en  Wortwelt für den Vorführzustand.
/// -wortlotSlowClock Duell-Uhr 120 s statt 12 s je Frage (langsame CI-Simulatoren; nur mit -wortlotUITest).
/// -wortlotPro      Pro freigeschaltet (nur zusammen mit -wortlotUITest).
enum LotSwitches {
    static let arguments = ProcessInfo.processInfo.arguments

    static var uiTest: Bool { arguments.contains("-wortlotUITest") }
    static var showcase: Bool { uiTest && arguments.contains("-wortlotShowcase") }
    static var forcePro: Bool { uiTest && arguments.contains("-wortlotPro") }

    static var slowClock: Bool { uiTest && arguments.contains("-wortlotSlowClock") }

    static var showcaseWorld: String? {
        guard let index = arguments.firstIndex(of: "-wortlotWorld"), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }

    /// Fester Vorführtag, damit Store-Bilder auf jedem Lauf dieselben Wörter zeigen.
    static let showcaseDay = 20_820
}
