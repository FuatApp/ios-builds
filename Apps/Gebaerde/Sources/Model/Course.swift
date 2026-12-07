import Foundation
import SwiftUI
import GebaerdeCore

extension Alphabet {
    var short: String { self == .dgs ? "DGS" : "ASL" }

    var longName: LocalizedStringKey {
        self == .dgs ? "alphabet.dgs.name" : "alphabet.asl.name"
    }
}

/// Lernpfad: welche Buchstaben sichtbar sind, welche frei, in welche Stationen sie fallen.
struct Course {
    let library: TemplateLibrary

    /// Buchstaben mit `certainty: niedrig` bleiben verborgen, bis eine gehörlose Lehrkraft sie
    /// bestätigt hat (SPEC Abschnitt 2, Betatest Phase A). Bewusst ein Code-Schalter, kein Nutzerschalter.
    static let hidesUnreviewedLetters = true

    /// Kostenlos ohne Zeitlimit: Kamera-Coach für A–I in beiden Alphabeten (SPEC Abschnitt 3).
    static let freeGlyphs: Set<String> = ["A", "B", "C", "D", "E", "F", "G", "H", "I"]

    static let stationSize = 3

    func letters(_ alphabet: Alphabet) -> [LetterTemplate] {
        library.letters(alphabet).filter { !(Course.hidesUnreviewedLetters && $0.certainty == .niedrig) }
    }

    func letter(_ glyph: String, in alphabet: Alphabet) -> LetterTemplate? {
        letters(alphabet).first { $0.glyph == glyph }
    }

    func isFree(_ letter: LetterTemplate) -> Bool { Course.freeGlyphs.contains(letter.glyph) }

    func isOpen(_ letter: LetterTemplate, pro: Bool) -> Bool { pro || isFree(letter) }

    func stations(_ alphabet: Alphabet) -> [[LetterTemplate]] {
        let all = letters(alphabet)
        return stride(from: 0, to: all.count, by: Course.stationSize).map {
            Array(all[$0..<min($0 + Course.stationSize, all.count)])
        }
    }

    // MARK: Wörter

    /// Zerlegt ein Wort in Fingeralphabet-Zeichen. DGS kennt SCH und Ä/Ö/Ü als eigene Zeichen,
    /// ASL buchstabiert Umlaute als Grundbuchstaben. `nil`, wenn ein Zeichen nicht (sichtbar) existiert.
    func tokens(_ word: String, alphabet: Alphabet) -> [String]? {
        let available = Set(letters(alphabet).map(\.glyph))
        var text = word.uppercased(with: Locale(identifier: "de_DE"))
            .replacingOccurrences(of: "ß", with: "SS")
        if alphabet == .asl {
            text = text.replacingOccurrences(of: "Ä", with: "A")
                .replacingOccurrences(of: "Ö", with: "O")
                .replacingOccurrences(of: "Ü", with: "U")
        }
        var out: [String] = []
        var rest = Substring(text)
        while let ch = rest.first {
            if ch == " " || ch == "-" || ch == "'" {
                rest = rest.dropFirst()
                continue
            }
            if alphabet == .dgs, rest.hasPrefix("SCH"), available.contains("SCH") {
                out.append("SCH")
                rest = rest.dropFirst(3)
                continue
            }
            let g = String(ch)
            guard available.contains(g) else { return nil }
            out.append(g)
            rest = rest.dropFirst()
        }
        return out.isEmpty ? nil : out
    }

    /// Übungswörter, nur solche, deren Zeichen alle sichtbar sind.
    func words(_ alphabet: Alphabet) -> [String] {
        let raw = alphabet == .dgs ? Course.wordsDGS : Course.wordsASL
        return raw.filter { tokens($0, alphabet: alphabet) != nil }
    }

    func isFreeWord(_ word: String, alphabet: Alphabet) -> Bool {
        guard let t = tokens(word, alphabet: alphabet) else { return false }
        return t.allSatisfy { Course.freeGlyphs.contains($0) }
    }

    static let wordsDGS = ["ACH", "ICH", "DICH", "BACH", "EICHE", "IDEE", "BIEGE",
                           "HALLO", "DANKE", "JA", "NEIN", "MAMA", "PAPA", "OMA", "OPA",
                           "LIEBE", "KAKAO", "WASSER", "ZOO", "PIZZA", "KUSS", "REGEN"]
    static let wordsASL = ["BAD", "CAB", "BIG", "DIG", "HIDE", "FACE", "BEACH", "CHIEF",
                           "HELLO", "THANKS", "YES", "NO", "MOM", "DAD", "LOVE", "FRIEND",
                           "WATER", "PIZZA", "JAZZ", "QUIZ", "SIGN", "RAIN"]

    /// Lese-Training: Stufe 1 ist frei (kurze Wörter, langsam), 2 und 3 gehören zu Pro.
    struct ReadingStage: Identifiable, Hashable {
        let id: Int
        let secondsPerLetter: Double
        let maxLetters: Int
        var isFree: Bool { id == 1 }
    }

    static let readingStages = [
        ReadingStage(id: 1, secondsPerLetter: 1.6, maxLetters: 4),
        ReadingStage(id: 2, secondsPerLetter: 1.1, maxLetters: 5),
        ReadingStage(id: 3, secondsPerLetter: 0.75, maxLetters: 8),
    ]

    func readingWords(_ alphabet: Alphabet, stage: ReadingStage) -> [String] {
        words(alphabet).filter { word in
            guard let t = tokens(word, alphabet: alphabet), t.count <= stage.maxLetters else { return false }
            return stage.isFree ? isFreeWord(word, alphabet: alphabet) : true
        }
    }
}
