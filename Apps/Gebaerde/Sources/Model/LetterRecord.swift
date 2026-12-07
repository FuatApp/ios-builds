import Foundation
import SwiftData
import GebaerdeCore

/// Lernstand eines Buchstabens (lokal, SwiftData). Alle Felder mit Standardwert und ohne
/// Eindeutigkeits-Attribut, damit ein späterer iCloud-Sync (CloudKit) ohne Migration möglich bleibt.
@Model
final class LetterRecord {
    var key: String = ""
    var alphabet: String = ""
    var glyph: String = ""
    var successes: Int = 0
    var misses: Int = 0
    /// Stufe 0…6 der Wiederholung (Recall).
    var level: Int = 0
    var dueAt: Date = Date.distantFuture
    var lastSuccess: Date?
    /// Buchstabe, mit dem dieser zuletzt verwechselt wurde ("" = keiner).
    var confusedWith: String = ""

    init(alphabet: Alphabet, glyph: String) {
        self.key = LetterRecord.key(alphabet, glyph)
        self.alphabet = alphabet.rawValue
        self.glyph = glyph
    }

    static func key(_ alphabet: Alphabet, _ glyph: String) -> String { "\(alphabet.rawValue):\(glyph)" }

    var strength: Double { Double(level) / Double(Recall.maxLevel) }
}

/// Eigene Wiederholungslogik: Leitner-artige Stufen mit wachsenden Abständen. Fehler werfen
/// zwei Stufen zurück, Verwechslungen merken sich das Gegenstück für gezieltes Üben.
enum Recall {
    static let maxLevel = 6
    /// Abstand bis zur nächsten Wiederholung je erreichter Stufe (Stunden).
    static let intervalsHours: [Double] = [0, 6, 24, 72, 168, 336, 720]

    static func afterSuccess(level: Int, now: Date) -> (level: Int, due: Date) {
        let next = min(maxLevel, level + 1)
        return (next, now.addingTimeInterval(intervalsHours[next] * 3600))
    }

    static func afterMiss(level: Int, now: Date) -> (level: Int, due: Date) {
        let next = max(0, level - 2)
        return (next, now.addingTimeInterval(max(intervalsHours[next], 1) * 3600 / 6))
    }
}

/// Schreibzugriffe auf den Lernstand.
@MainActor
enum Ledger {
    static func record(_ letter: LetterTemplate, in context: ModelContext) -> LetterRecord {
        let key = LetterRecord.key(letter.alphabet, letter.glyph)
        var descriptor = FetchDescriptor<LetterRecord>(predicate: #Predicate { $0.key == key })
        descriptor.fetchLimit = 1
        if let found = try? context.fetch(descriptor).first { return found }
        let fresh = LetterRecord(alphabet: letter.alphabet, glyph: letter.glyph)
        context.insert(fresh)
        return fresh
    }

    static func success(_ letter: LetterTemplate, in context: ModelContext, now: Date = Date()) {
        let r = record(letter, in: context)
        let step = Recall.afterSuccess(level: r.level, now: now)
        r.successes += 1
        r.level = step.level
        r.dueAt = step.due
        r.lastSuccess = now
        try? context.save()
    }

    static func miss(_ letter: LetterTemplate, confusedWith: String?, in context: ModelContext, now: Date = Date()) {
        let r = record(letter, in: context)
        let step = Recall.afterMiss(level: r.level, now: now)
        r.misses += 1
        r.level = step.level
        r.dueAt = step.due
        if let c = confusedWith, c != letter.glyph { r.confusedWith = c }
        try? context.save()
    }

    static func confirmedCount(in context: ModelContext) -> Int {
        let descriptor = FetchDescriptor<LetterRecord>(predicate: #Predicate { $0.successes > 0 })
        return (try? context.fetchCount(descriptor)) ?? 0
    }
}

/// Demo-Fortschritt nur für Store-Screenshots (-fingraScreenshots).
@MainActor
enum DemoProgress {
    static func seed(into context: ModelContext, model: FingraModel) {
        guard let course = model.course else { return }
        let now = Date()
        let levels = [6, 5, 5, 4, 4, 3, 3, 2, 1]
        for (i, letter) in course.letters(model.alphabet).prefix(levels.count).enumerated() {
            let r = LetterRecord(alphabet: letter.alphabet, glyph: letter.glyph)
            r.level = levels[i]
            r.successes = levels[i] + 2
            r.misses = i % 3
            r.lastSuccess = now.addingTimeInterval(-Double(i) * 7200)
            r.dueAt = i < 3 ? now.addingTimeInterval(-600) : now.addingTimeInterval(Double(levels[i]) * 86400)
            if letter.glyph == "E" { r.confusedWith = "S" }
            context.insert(r)
        }
        try? context.save()
        model.paywallAfterSuccessShown = true
    }
}
