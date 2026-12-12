import Foundation
import LotCore

/// Ablauf einer Lotung: Hinweis → Runde 1 → Runde 2 (adaptiv) → Ergebnis.
@MainActor
final class SoundingRun: ObservableObject {
    enum Leg: Equatable {
        case briefing
        case asking
        case finished(SoundingRecord)
        case missingData
    }

    /// Erfahrungswert: etwa 1,7 s je Wort.
    static let secondsPerItem = 1.7

    let world: WordWorld
    let precise: Bool
    @Published private(set) var stage: Leg = .briefing
    @Published private(set) var items: [SoundingItem] = []
    @Published private(set) var position = 0
    @Published private(set) var answers: [SoundingAnswer] = []

    private let stock: SoundingStock?
    private var rng: Plumb64
    private var secondRoundQueued = false
    private let plannedTotal: Int

    init(world: WordWorld, precise: Bool, stock: SoundingStock?, seed: UInt64) {
        self.world = world
        self.precise = precise
        self.stock = stock
        rng = Plumb64(seed: seed)
        let factor = precise ? 2 : 1
        let bands = stock?.bands.count ?? 0
        plannedTotal = bands * SoundingPlan.firstWordsPerBand + SoundingPlan.firstPseudo
            + factor * (SoundingPlan.secondWords + SoundingPlan.secondPseudo)
        if stock == nil { stage = .missingData }
    }

    var current: SoundingItem? { position < items.count ? items[position] : nil }

    /// Anteil der beantworteten Wörter (für das sinkende Lot).
    var depth: Double {
        guard plannedTotal > 0 else { return 0 }
        return min(1, Double(answers.count) / Double(plannedTotal))
    }

    var minutesLeft: Int {
        let remaining = max(0, plannedTotal - answers.count)
        return max(1, Int((Double(remaining) * SoundingRun.secondsPerItem / 60).rounded(.up)))
    }

    func begin() {
        guard let stock, stage == .briefing else { return }
        items = SoundingPlan.firstRound(stock: stock, rng: &rng)
        position = 0
        stage = .asking
    }

    func answer(_ known: Bool, logbook: Logbook) {
        guard let item = current, let stock else { return }
        answers.append(SoundingAnswer(item: item, known: known))
        position += 1
        guard position >= items.count else { return }
        if !secondRoundQueued {
            secondRoundQueued = true
            items += SoundingPlan.secondRound(stock: stock, after: answers, precise: precise, rng: &rng)
            if position < items.count { return }
        }
        finish(stock: stock, logbook: logbook)
    }

    /// Nur im UI-Test: beantwortet den Rest wie ein Proband mit Kante ≈ 21.000.
    func autopilot(logbook: Logbook) {
        guard let stock, stage == .asking else { return }
        var helper = Plumb64(seed: 0x4155_544F)
        var guardrail = 0
        while case .asking = stage, let item = current, guardrail < 1_000 {
            answer(Showcase.knows(item, stock: stock, edge: 21_000, rng: &helper), logbook: logbook)
            guardrail += 1
        }
    }

    private func finish(stock: SoundingStock, logbook: Logbook) {
        let reading = SoundingScore.read(answers: answers, stock: stock)
        let record = logbook.record(answers: answers, reading: reading, world: world, precise: precise)
        stage = .finished(record)
    }
}
