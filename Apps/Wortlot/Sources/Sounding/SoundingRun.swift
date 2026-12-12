import Foundation
import LotCore

/// Ablauf einer Lotung: Hinweis → Wörter, die sich nach jeder Antwort anpassen → Ergebnis.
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
    @Published private var pilot: SoundingPilot?

    private let stock: SoundingStock?
    private var rng: Plumb64

    init(world: WordWorld, precise: Bool, stock: SoundingStock?, seed: UInt64) {
        self.world = world
        self.precise = precise
        self.stock = stock
        rng = Plumb64(seed: seed)
        if stock == nil { stage = .missingData }
    }

    var position: Int { pilot?.answers.count ?? 0 }

    var current: SoundingItem? {
        if LotSwitches.showcase, position == Showcase.starPosition, let stock, let star = Showcase.starItem(world, stock: stock) {
            return star
        }
        return pilot?.current
    }

    private var plannedTotal: Int { pilot?.total ?? SoundingPlan.total(precise: precise) }

    /// Anteil der beantworteten Wörter (für das sinkende Lot).
    var depth: Double { min(1, Double(position) / Double(max(1, plannedTotal))) }

    var minutesLeft: Int {
        let remaining = max(0, plannedTotal - position)
        return max(1, Int((Double(remaining) * SoundingRun.secondsPerItem / 60).rounded(.up)))
    }

    func begin() {
        guard let stock, stage == .briefing else { return }
        pilot = SoundingPilot(stock: stock, precise: precise, rng: &rng)
        stage = .asking
    }

    func answer(_ known: Bool, logbook: Logbook) {
        guard let stock, stage == .asking, pilot?.current != nil else { return }
        pilot?.answer(known)
        if pilot?.current == nil { finish(stock: stock, logbook: logbook) }
    }

    /// Nur im UI-Test: beantwortet den Rest wie ein Proband mit Kante ≈ 21.000.
    func autopilot(logbook: Logbook) {
        guard let stock, stage == .asking, var sailing = pilot else { return }
        var helper = Plumb64(seed: 0x4155_544F)
        while let item = sailing.current {
            sailing.answer(Showcase.knows(item, stock: stock, edge: 21_000, rng: &helper))
        }
        pilot = sailing
        finish(stock: stock, logbook: logbook)
    }

    private func finish(stock: SoundingStock, logbook: Logbook) {
        let answers = pilot?.answers ?? []
        let reading = SoundingScore.read(answers: answers, stock: stock)
        let record = logbook.record(answers: answers, reading: reading, world: world, precise: precise)
        stage = .finished(record)
    }
}
