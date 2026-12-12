import Foundation
import LotCore
#if canImport(WidgetKit)
import WidgetKit
#endif

/// Eine abgeschlossene Lotung.
struct SoundingRecord: Codable, Identifiable, Equatable {
    let id: UUID
    let day: Int
    let world: WordWorld
    let precise: Bool
    let reading: SoundingReading
    /// Echte Testwörter, die als „Kenne ich“ markiert wurden (kommen nie als Tageswort).
    let knownHeads: [String]
}

/// Ein Duell aus Sicht dieses Geräts.
struct DuelRecord: Codable, Identifiable, Equatable {
    let id: UUID
    let day: Int
    let world: WordWorld
    let seed: UInt32
    let startedByMe: Bool
    var myScore: Int?
    var mySeconds: Int?
    var theirScore: Int?
    var theirSeconds: Int?
}

/// Alles, was Tiefwort speichert. Kein Konto, kein Server.
struct LogbookState: Codable, Equatable {
    var world: WordWorld?
    var salt: UInt64
    var soundings: [SoundingRecord] = []
    var recall: [String: RecallBoxes] = [:]
    var schedule: [String: [SlipDay]] = [:]
    var scheduleEdge: [String: Int] = [:]
    var bookmarks: [String] = []
    var proPerDay: Int = 3
    var reminderOn = false
    var reminderMinute = 19 * 60
    var duels: [DuelRecord] = []
    var adNoticeSeen = false
    var eveningDay: [String: Int] = [:]
    var installDay: Int = 0
}

@MainActor
final class Logbook: ObservableObject {
    static let perDayChoices = [3, 5, 10]
    static let planAhead = 14

    @Published private(set) var state: LogbookState
    let shelf: WordShelf
    private let storeURL: URL?

    init(shelf: WordShelf, inMemory: Bool) {
        self.shelf = shelf
        if inMemory {
            storeURL = nil
            state = LogbookState(salt: 0x57_4F52_544C_4F54)
        } else {
            let folder = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                       appropriateFor: nil, create: true))
                ?? FileManager.default.temporaryDirectory
            let url = folder.appendingPathComponent("tiefwort-logbook.json")
            storeURL = url
            if let data = try? Data(contentsOf: url),
               let saved = try? JSONDecoder().decode(LogbookState.self, from: data) {
                state = saved
            } else {
                var fresh = LogbookState(salt: UInt64.random(in: 1...UInt64.max))
                fresh.installDay = LotDay.number(of: Date())
                state = fresh
            }
        }
    }

    // MARK: Ablage

    private func writeLogbook() {
        guard let storeURL, let data = try? JSONEncoder().encode(state) else { return }
        try? data.write(to: storeURL, options: .atomic)
    }

    func replaceForShowcase(_ prepared: LogbookState) {
        state = prepared
    }

    var today: Int { LotSwitches.showcase ? LotSwitches.showcaseDay : LotDay.number(of: Date()) }

    // MARK: Abgeleitetes

    var world: WordWorld? { state.world }

    func readings(in world: WordWorld) -> [SoundingRecord] {
        state.soundings.filter { $0.world == world }
    }

    /// Letzte gültige Lotung der Welt (ungültige wegen Rateneigung zählen nicht).
    func latestValid(in world: WordWorld) -> SoundingRecord? {
        readings(in: world).last { $0.reading.trust != .void }
    }

    func edge(in world: WordWorld) -> Int? { latestValid(in: world)?.reading.edgeRank }

    func knownHeads(in world: WordWorld) -> Set<String> {
        Set(readings(in: world).flatMap(\.knownHeads))
    }

    func boxes(in world: WordWorld) -> RecallBoxes { state.recall[world.rawValue] ?? RecallBoxes() }

    func perDay(pro: Bool) -> Int { pro ? state.proPerDay : 1 }

    func todayIDs(in world: WordWorld) -> [String] {
        let days = state.schedule[world.rawValue] ?? []
        return days.first(where: { $0.day == today })?.ids ?? []
    }

    func todayEntries(in world: WordWorld) -> [GlossEntry] {
        todayIDs(in: world).compactMap { shelf.entry($0, in: world) }
    }

    func entry(_ id: String) -> GlossEntry? {
        guard let world else { return nil }
        return shelf.entry(id, in: world)
    }

    func isBookmarked(_ id: String) -> Bool {
        guard let world else { return false }
        return state.bookmarks.contains(world.rawValue + ":" + id)
    }

    var bookmarkedEntries: [GlossEntry] {
        guard let world else { return [] }
        let prefix = world.rawValue + ":"
        return state.bookmarks.filter { $0.hasPrefix(prefix) }.compactMap { shelf.entry(String($0.dropFirst(prefix.count)), in: world) }
    }

    func dueCount(in world: WordWorld) -> Int { boxes(in: world).due(on: today).count }

    /// Wörter der Abendrunde: fällige (gratis höchstens drei), aufgefüllt mit den heutigen und zuletzt gelernten bis drei.
    func eveningIDs(in world: WordWorld, pro: Bool) -> [String] {
        let deck = boxes(in: world)
        let due = deck.due(on: today).map(\.id)
        var ids = pro ? due : Array(due.prefix(3))
        let recent = deck.cards.values.sorted { ($0.addedDay, $0.id) > ($1.addedDay, $1.id) }.map(\.id)
        for id in todayIDs(in: world) + recent where ids.count < 3 && !ids.contains(id) { ids.append(id) }
        return ids
    }

    func eveningDone(in world: WordWorld) -> Bool { state.eveningDay[world.rawValue] == today }

    /// Wörter hinter der Kante, die noch warten (für die Pro-Rechnung).
    func pace(in world: WordWorld) -> PaceSum? {
        guard let edge = edge(in: world) else { return nil }
        let waiting = BeyondEdge.aheadCount(shelf.gloss(world), edge: edge, skipping: boxes(in: world).ids,
                                            knownHeads: knownHeads(in: world))
        return PaceSum(ahead: waiting)
    }

    // MARK: Handlungen

    func choose(_ world: WordWorld) {
        state.world = world
        writeLogbook()
    }

    @discardableResult
    func record(answers: [SoundingAnswer], reading: SoundingReading, world: WordWorld, precise: Bool) -> SoundingRecord {
        let known = answers.filter { !$0.item.isPseudo && $0.known }.map { GlossEntry.headKey($0.item.text) }
        let entry = SoundingRecord(id: UUID(), day: today, world: world, precise: precise, reading: reading, knownHeads: known)
        state.soundings.append(entry)
        state.world = world
        writeLogbook()
        return entry
    }

    /// Plant die Tageswörter der nächsten 14 Tage, nimmt die heutigen in die Wiederholung auf, schreibt den Widget-Zettel.
    func refreshPlan(pro: Bool) {
        guard let world, let edge = edge(in: world) else {
            writeSlip(pro: pro)
            return
        }
        let key = world.rawValue
        let count = perDay(pro: pro)
        let entries = shelf.gloss(world)
        guard !entries.isEmpty else { return }
        var deck = boxes(in: world)
        var days = (state.schedule[key] ?? []).filter { $0.day >= today }
        let edgeMoved = state.scheduleEdge[key] != edge
        // Heute bleibt (schon gelernt) und wird nur ergänzt, nie gekürzt: Sonst kämen nach jedem Start neue Wörter, weil der
        // Kaufstatus kurz unbekannt ist. Weniger Wörter am Tag gelten ab morgen. Zukunft wird neu geplant, wenn Kante oder Anzahl sich ändern.
        days = days.filter { $0.day == today || (!edgeMoved && $0.ids.count == count) }
        var skip = deck.ids.union(days.flatMap(\.ids))
        let heads = knownHeads(in: world)
        if let index = days.firstIndex(where: { $0.day == today }), days[index].ids.count < count {
            let extra = BeyondEdge.pick(entries, edge: edge, count: count - days[index].ids.count, day: today, salt: state.salt,
                                        skipping: skip, knownHeads: heads).map(\.id)
            skip.formUnion(extra)
            days[index] = SlipDay(day: today, ids: days[index].ids + extra)
        }
        for day in today..<(today + Logbook.planAhead) where !days.contains(where: { $0.day == day }) {
            let ids = BeyondEdge.pick(entries, edge: edge, count: count, day: day, salt: state.salt,
                                      skipping: skip, knownHeads: heads).map(\.id)
            skip.formUnion(ids)
            days.append(SlipDay(day: day, ids: ids))
        }
        days.sort { $0.day < $1.day }
        for id in days.first(where: { $0.day == today })?.ids ?? [] {
            deck.enroll(id, day: today)
        }
        state.schedule[key] = days
        state.scheduleEdge[key] = edge
        state.recall[key] = deck
        writeLogbook()
        writeSlip(pro: pro)
    }

    func grade(_ id: String, correct: Bool) {
        guard let world else { return }
        var deck = boxes(in: world)
        deck.grade(id, correct: correct, day: today)
        state.recall[world.rawValue] = deck
        writeLogbook()
    }

    func finishEvening() {
        guard let world else { return }
        state.eveningDay[world.rawValue] = today
        writeLogbook()
    }

    /// „Kannte ich schon“: Wort sitzt, kommt nicht mehr als Tageswort.
    func markKnown(_ id: String) {
        guard let world else { return }
        var deck = boxes(in: world)
        deck.shelveAsKnown(id, day: today)
        state.recall[world.rawValue] = deck
        writeLogbook()
    }

    func toggleBookmark(_ id: String) {
        guard let world else { return }
        let key = world.rawValue + ":" + id
        if let index = state.bookmarks.firstIndex(of: key) {
            state.bookmarks.remove(at: index)
        } else {
            state.bookmarks.append(key)
        }
        writeLogbook()
    }

    func setProPerDay(_ count: Int, pro: Bool) {
        state.proPerDay = Logbook.perDayChoices.contains(count) ? count : 3
        writeLogbook()
        refreshPlan(pro: pro)
    }

    func setReminder(on: Bool, minute: Int) {
        state.reminderOn = on
        state.reminderMinute = max(0, min(23 * 60 + 59, minute))
        writeLogbook()
    }

    func noteAdNoticeSeen() {
        state.adNoticeSeen = true
        writeLogbook()
    }

    // MARK: Duell

    func startDuel(seed: UInt32, world: WordWorld, startedByMe: Bool) -> DuelRecord {
        if let existing = state.duels.first(where: { $0.seed == seed && $0.world == world }) { return existing }
        let duel = DuelRecord(id: UUID(), day: today, world: world, seed: seed, startedByMe: startedByMe)
        state.duels.append(duel)
        writeLogbook()
        return duel
    }

    func duel(seed: UInt32, world: WordWorld) -> DuelRecord? {
        state.duels.first { $0.seed == seed && $0.world == world }
    }

    func storeMine(seed: UInt32, world: WordWorld, score: Int, seconds: Int) {
        guard let index = state.duels.firstIndex(where: { $0.seed == seed && $0.world == world }) else { return }
        state.duels[index].myScore = score
        state.duels[index].mySeconds = seconds
        writeLogbook()
    }

    /// Duell zu Ende gespielt. Wer den eigenen Code auf demselben Gerät nachspielt, überschreibt sein Ergebnis nicht;
    /// der Antwort-Code zählt dann wie der eines Freundes.
    func settleDuel(seed: UInt32, world: WordWorld, score: Int, seconds: Int, against rival: (score: Int, seconds: Int)?) {
        if rival != nil, let own = duel(seed: seed, world: world), own.startedByMe, own.myScore != nil { return }
        storeMine(seed: seed, world: world, score: score, seconds: seconds)
        if let rival { storeTheirs(seed: seed, world: world, score: rival.score, seconds: rival.seconds) }
    }

    func storeTheirs(seed: UInt32, world: WordWorld, score: Int, seconds: Int) {
        guard let index = state.duels.firstIndex(where: { $0.seed == seed && $0.world == world }) else { return }
        state.duels[index].theirScore = score
        state.duels[index].theirSeconds = seconds
        writeLogbook()
    }

    // MARK: Widget

    func writeSlip(pro: Bool) {
        guard !LotSwitches.uiTest, let world else { return }
        let slip = LotSlip(world: world, edgeRank: edge(in: world) ?? 0, days: state.schedule[world.rawValue] ?? [],
                           rotates: pro)
        if slip.write() {
            #if canImport(WidgetKit)
            WidgetCenter.shared.reloadAllTimelines()
            #endif
        }
    }
}
