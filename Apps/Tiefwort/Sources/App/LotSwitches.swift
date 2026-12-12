import Foundation

/// Startschalter für UI-Tests und Store-Bilder.
/// -tiefwortUITest   Speicher nur im RAM, festes Salz, ohne Werbe-SDK, Schnelldurchlauf-Knopf in der Lotung.
/// -tiefwortShowcase Vorführzustand (abgeschlossene Lotung, Tageswörter, Wiederholungen).
/// -tiefwortWorld de|en  Wortwelt für den Vorführzustand.
/// -tiefwortSlowClock Duell-Uhr 120 s statt 12 s je Frage (langsame CI-Simulatoren; nur mit -tiefwortUITest).
/// -tiefwortPro      Pro freigeschaltet (nur zusammen mit -tiefwortUITest).
enum LotSwitches {
    static let arguments = ProcessInfo.processInfo.arguments

    static var uiTest: Bool { arguments.contains("-tiefwortUITest") }
    static var showcase: Bool { uiTest && arguments.contains("-tiefwortShowcase") }
    static var forcePro: Bool { uiTest && arguments.contains("-tiefwortPro") }

    static var slowClock: Bool { uiTest && arguments.contains("-tiefwortSlowClock") }

    static var showcaseWorld: String? {
        guard let index = arguments.firstIndex(of: "-tiefwortWorld"), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }

    /// Fester Vorführtag, damit Store-Bilder auf jedem Lauf dieselben Wörter zeigen.
    static let showcaseDay = 20_820
}
