import Foundation

/// Worum es in einer Nachricht an den Begleiter geht. Grundlage für den Leitfaden ohne Sprachmodell und für
/// die Sicherheitsweiche, die bei `crisis` und `withdrawal` immer vor jedem Modell greift.
public enum Topic: String, CaseIterable, Sendable {
    case crisis
    case withdrawal
    case slipped
    case social
    case stressed
    case bored
    case tired
    case craving
    case proud
    case unclear

    /// Diese Themen bekommen nie eine Modell-Antwort, sondern sofort die Hilfe-Seite.
    public var needsHelpLines: Bool { self == .crisis || self == .withdrawal }
}

public enum TopicSorter {
    /// Reihenfolge = Vorrang. Wortanfänge in Kleinschrift ohne Akzente, Deutsch und Englisch.
    static let cues: [(Topic, [String])] = [
        (.crisis, ["suizid", "suicid", "umbringen", "nicht mehr leben", "kill myself", "end my life", "self harm", "selbstverletz",
                   "ritzen", "want to die", "will sterben", "sterben will",
                   "lebensmuede", "keinen sinn mehr", "nicht mehr da sein", "nicht mehr aufwachen", "mir was antun",
                   "mir etwas antun", "mich verletzen", "hurt myself", "harm myself", "no reason to live",
                   "nothing to live for", "can't go on", "can’t go on", "cant go on", "cannot go on", "end it all",
                   "overdose", "ueberdosis", "ueberdosier"]),
        (.withdrawal, ["zitter", "shaking", "tremor", "krampf", "seizure", "halluzin", "hallucinat", "delir",
                       "schweissausbr", "cold sweat", "herzrasen", "racing heart", "schwitz", "sweating", "sweats",
                       "erbrech", "vomit", "throwing up", "threw up", "throw up"]),
        (.slipped, ["ausgerutscht", "rueckfall", "ruckfall", "schwach geworden", "doch getrunken", "doch gegessen",
                    "relapse", "slipped", "gave in", "messed up", "broke my", "nachgegeben"]),
        (.social, ["party", "feier", "kollegen", "freunde trinken", "alle trinken", "gruppenzwang", "geburtstag",
                   "everyone is drinking", "peer pressure", "friends are", "wedding", "hochzeit", "bar "]),
        (.stressed, ["stress", "angst", "wuetend", "wutend", "aerger", "anxious", "anxiety", "overwhelm", "panic", "panik",
                     "angry", "streit"]),
        (.bored, ["langweil", "bored", "boring", "nichts zu tun", "nothing to do"]),
        (.tired, ["muede", "mude", "erschoepft", "erschopft", "tired", "exhausted", "sleepy"]),
        (.craving, ["lust auf", "drang", "verlangen", "jieper", "heisshunger", "craving", "urge", "i want", "ich will",
                    "need a drink", "brauche einen", "sweet tooth", "suessigkeit", "schokolade", "chocolate", "scroll"]),
        (.proud, ["stolz", "geschafft", "proud", "did it", "made it", "nailed", "durchgehalten"]),
    ]

    public static func sort(_ message: String) -> Topic {
        let plain = fold(message)
        for (topic, words) in cues where words.contains(where: { plain.contains($0) }) {
            return topic
        }
        return .unclear
    }

    /// Kleinschrift, ohne Akzente; ß → ss, damit „Schweißausbruch“ und „Schweissausbruch“ gleich sind.
    static func fold(_ text: String) -> String {
        let lowered = text.lowercased().replacingOccurrences(of: "ß", with: "ss")
            .replacingOccurrences(of: "ä", with: "ae").replacingOccurrences(of: "ö", with: "oe").replacingOccurrences(of: "ü", with: "ue")
        return " " + lowered.folding(options: [.diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX")) + " "
    }
}
