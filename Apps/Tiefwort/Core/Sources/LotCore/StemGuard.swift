import Foundation

/// Erkennt, ob ein Text den Wortstamm des Stichworts verrät („dramatisch“ → „…zum Drama gehörend“).
/// Rein rechnerisch und sprachunabhängig, damit beide Duell-Geräte dieselben Fragen ausschließen.
///
/// Zwei Wörter gelten als verwandt, wenn (ohne Groß-/Kleinschreibung und Akzente)
/// - ihr gemeinsamer Anfang ≥ 4 Buchstaben und ≥ 60 % des kürzeren Wortes lang ist, oder
/// - der Anfang (≥ 5 Buchstaben, ≥ 75 % des kürzeren Wortes) des einen irgendwo im anderen steckt („abgrenzen“ – „Grenze“).
/// Wörter unter 4 Buchstaben zählen nur bei Gleichheit.
public enum StemGuard {
    public static let gap = "…"

    public static func reveals(_ head: String, in text: String) -> Bool {
        let keys = words(in: head)
        return words(in: text).contains { word in keys.contains { related($0, word) } }
    }

    /// Ersetzt jedes verwandte Wort durch „…“ (Abendrunde: die Frage bleibt, der Hinweis verschwindet).
    public static func masked(_ text: String, hiding head: String) -> String {
        let keys = words(in: head)
        var result = ""
        var run = ""
        func flush() {
            guard !run.isEmpty else { return }
            let folded = fold(run)
            result += keys.contains { related($0, folded) } ? gap : run
            run = ""
        }
        for character in text {
            if character.isLetter {
                run.append(character)
            } else {
                flush()
                result.append(character)
            }
        }
        flush()
        return result
    }

    /// Bleibt nach dem Ausblenden noch ein tragendes Wort (≥ 4 Buchstaben)?
    static func hasSubstance(_ text: String) -> Bool {
        words(in: text).contains { $0.count >= 4 }
    }

    static func words(in text: String) -> [[UInt8]] {
        text.split { !$0.isLetter }.map { fold(String($0)) }
    }

    private static func fold(_ word: String) -> [UInt8] {
        Array(word.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX")).utf8)
    }

    static func related(_ first: [UInt8], _ second: [UInt8]) -> Bool {
        let short = min(first.count, second.count)
        guard short >= 4 else { return first == second }
        var common = 0
        while common < short && first[common] == second[common] { common += 1 }
        if common >= 4 && common * 10 >= short * 6 { return true }
        let need = max(5, (short * 3 + 3) / 4)
        return opening(of: first, length: need, isInside: second) || opening(of: second, length: need, isInside: first)
    }

    private static func opening(of word: [UInt8], length: Int, isInside other: [UInt8]) -> Bool {
        guard word.count >= length, other.count >= length else { return false }
        for start in 0...(other.count - length) {
            var offset = 0
            while offset < length && word[offset] == other[start + offset] { offset += 1 }
            if offset == length { return true }
        }
        return false
    }
}
