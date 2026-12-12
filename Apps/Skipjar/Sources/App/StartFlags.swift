import Foundation
import JarCore

/// Startschalter für UI-Tests und Store-Bilder. Im normalen Start ist alles aus.
struct StartFlags {
    /// Testlauf: Speicher nur im RAM, Leitfaden statt Sprachmodell, kein Store, kein Werbe-SDK.
    let rehearsal: Bool
    /// Testlauf mit freigeschaltetem Pro.
    let fakePro: Bool
    /// Vorbefüllte Runde mit Freunden (Store-Bilder).
    let showcase: Bool
    /// Testlauf, in dem der Store nichts liefert (Hinweis „Store nicht erreichbar“ + Erneut versuchen).
    let emptyShelf: Bool
    /// Fester Kalendertag statt heute.
    let pinnedDay: DayStamp?

    init(arguments: [String] = ProcessInfo.processInfo.arguments) {
        rehearsal = arguments.contains("-skipjarUITest")
        fakePro = arguments.contains("-skipjarPro")
        emptyShelf = rehearsal && arguments.contains("-skipjarEmptyShelf")
        showcase = arguments.contains("-skipjarShowcase")
        if let slot = arguments.firstIndex(of: "-skipjarDay"), slot + 1 < arguments.count {
            pinnedDay = DayStamp(iso: arguments[slot + 1])
        } else {
            pinnedDay = nil
        }
    }
}
