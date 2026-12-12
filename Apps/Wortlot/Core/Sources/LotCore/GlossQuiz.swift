import Foundation

/// Eine Mehrfachauswahl-Frage mit vier Antworten.
public struct GlossQuestion: Sendable, Equatable, Identifiable {
    public enum Direction: String, Sendable {
        /// Bedeutung gegeben, Wort gesucht (Abendrunde).
        case meaningToWord
        /// Wort gegeben, Bedeutung gesucht (Duell).
        case wordToMeaning
    }

    public let entryID: String
    public let mode: Direction
    public let prompt: String
    public let options: [String]
    public let answerIndex: Int

    public var id: String { entryID }
}

public enum GlossQuiz {
    public static let optionCount = 4

    /// Frage zu `target`; Ablenker bevorzugt aus derselben Wortart.
    public static func question(for target: GlossEntry, mode: GlossQuestion.Direction, pool: [GlossEntry],
                                rng: inout Plumb64) -> GlossQuestion {
        func face(_ entry: GlossEntry) -> String { mode == .meaningToWord ? entry.w : entry.def }
        let targetFace = face(target)
        var seen: Set<String> = [targetFace.lowercased(), target.headKey]
        var others: [GlossEntry] = []
        let ordered = pool.filter { $0.safe && $0.id != target.id }.sorted { ($0.rank, $0.id) < ($1.rank, $1.id) }
        let sameKind = ordered.filter { $0.pos == target.pos }
        let otherKind = ordered.filter { $0.pos != target.pos }
        for group in [rng.shuffled(sameKind), rng.shuffled(otherKind)] {
            for entry in group where others.count < optionCount - 1 {
                let key = face(entry).lowercased()
                guard !seen.contains(key), !seen.contains(entry.headKey) else { continue }
                seen.insert(key)
                seen.insert(entry.headKey)
                others.append(entry)
            }
        }
        var options = others.map(face)
        let slot = rng.below(options.count + 1)
        options.insert(targetFace, at: slot)
        let prompt = mode == .meaningToWord ? target.def : target.w
        return GlossQuestion(entryID: target.id, mode: mode, prompt: prompt, options: options, answerIndex: slot)
    }

    /// Abendrunde: Fragen zu den angegebenen Einträgen, Bedeutung → Wort.
    public static func evening(_ targets: [GlossEntry], pool: [GlossEntry], seed: UInt64) -> [GlossQuestion] {
        var rng = Plumb64(seed: seed)
        return targets.map { question(for: $0, mode: .meaningToWord, pool: pool, rng: &rng) }
    }
}

/// Wort-Duell ohne Server: beide Geräte bauen aus demselben Startwert dieselben zehn Fragen.
public enum DuelDeck {
    public static let questionCount = 10
    public static let secondsPerQuestion = 12

    public static func questions(seed: UInt32, world: WordWorld, entries: [GlossEntry]) -> [GlossQuestion] {
        let pool = entries.filter(\.safe).sorted { ($0.rank, $0.id) < ($1.rank, $1.id) }
        guard pool.count >= questionCount + GlossQuiz.optionCount else { return [] }
        var rng = Plumb64(seed: Plumb64.blend(UInt64(seed), world.codeBit &+ 0x5753_4C54))
        // Gemischte Ränge: je eine Frage aus zehn gleich großen Rang-Schichten, leicht → schwer.
        var picks: [GlossEntry] = []
        for layer in 0..<questionCount {
            let from = layer * pool.count / questionCount
            let to = (layer + 1) * pool.count / questionCount
            guard to > from else { continue }
            picks.append(pool[from + rng.below(to - from)])
        }
        return picks.map { GlossQuiz.question(for: $0, mode: .wordToMeaning, pool: pool, rng: &rng) }
    }
}
