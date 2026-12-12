import Foundation
import JarCore
import Observation

/// Alles, was Skipjar sich merkt. Liegt als eine JSON-Datei in Application Support, nie in iCloud.
struct JarLedger: Codable, Equatable {
    var nickname = ""
    var habits = Habits()
    var pledges: [Pledge] = []
    var huddles: [String: Huddle] = [:]
    var focusID: String?
    /// Tag (ISO) → Nachrichten an den Begleiter
    var buddyUsed: [String: Int] = [:]
    /// Tag (ISO) → zusätzliche Nachrichten durch ein freiwilliges Video
    var buddyBonus: [String: Int] = [:]
    var setupDone = false
}

/// Grenzen der Gratisversion. Reine Regeln, damit Tests sie ohne UI prüfen.
enum GratisLimits {
    static let buddyPerDay = 6
    static let bonusPerVideo = 3

    /// Gratis: eine laufende oder anstehende Runde. Pro: beliebig viele.
    static func mayOpenRound(openRounds: Int, pro: Bool) -> Bool { pro || openRounds == 0 }

    /// Verbleibende Begleiter-Nachrichten heute; nil = ohne Grenze.
    static func buddyLeft(used: Int, bonus: Int, pro: Bool) -> Int? {
        pro ? nil : max(0, buddyPerDay + bonus - used)
    }

    /// Eigene Runde mit freiem Namen und freier Dauer gibt es nur mit Pro.
    static func allows(_ stretch: Stretch, vice: Vice, pro: Bool) -> Bool {
        pro || (stretch != .open && vice != .custom)
    }
}

@MainActor
@Observable
final class Pantry {
    private(set) var ledger: JarLedger
    @ObservationIgnored private let flags: StartFlags
    @ObservationIgnored private let file: URL?

    init(flags: StartFlags) {
        self.flags = flags
        if flags.rehearsal {
            file = nil
            ledger = flags.showcase ? Pantry.showcaseLedger(today: flags.pinnedDay ?? DayStamp.of(Date())) : JarLedger()
        } else {
            let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory())
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let target = folder.appendingPathComponent("skipjar-ledger.json")
            file = target
            if let data = try? Data(contentsOf: target), let stored = try? JSONDecoder().decode(JarLedger.self, from: data) {
                ledger = stored
            } else {
                ledger = JarLedger()
            }
        }
    }

    // MARK: Lesen

    var today: DayStamp { flags.pinnedDay ?? DayStamp.of(Date()) }
    var nickname: String { ledger.nickname }
    var habits: Habits { ledger.habits }
    var setupDone: Bool { ledger.setupDone }

    /// Runden, die laufen oder noch kommen.
    var openRounds: [Pledge] { ledger.pledges.filter { $0.phase(on: today) != .finished } }

    /// Die Runde im Glas: gewählt, sonst die erste offene, sonst die zuletzt beendete.
    var focus: Pledge? {
        if let id = ledger.focusID, let chosen = ledger.pledges.first(where: { $0.id == id }) { return chosen }
        return openRounds.first ?? ledger.pledges.last
    }

    func huddle(for pledge: Pledge) -> Huddle { ledger.huddles[pledge.id] ?? Huddle(roundID: pledge.id) }

    /// Rangliste inklusive einem selbst.
    func standings(for pledge: Pledge) -> [Mate] {
        let me = myStanding(for: pledge)
        let selfRow = Mate(nickname: me.nickname, dayNumber: me.dayNumber, kept: me.kept, slips: me.slips, isSelf: true)
        return Huddle.ranking(huddle(for: pledge).mates + [selfRow])
    }

    func myStanding(for pledge: Pledge) -> Standing {
        let dayNumber: Int
        switch pledge.phase(on: today) {
        case .upcoming: dayNumber = 0
        case .running(let number): dayNumber = number
        case .finished: dayNumber = pledge.length
        }
        let shownKept = min(pledge.keptDays, dayNumber)
        return Standing(roundID: pledge.id, nickname: ledger.nickname.isEmpty ? "Me" : ledger.nickname,
                        dayNumber: dayNumber, kept: shownKept, slips: min(pledge.slips, max(0, dayNumber - shownKept)))
    }

    func tally(for pledge: Pledge) -> Tally { Thrift.tally(pledge.vice, days: pledge.keptDays, habits: ledger.habits) }

    func buddyLeft(pro: Bool) -> Int? {
        let key = today.description
        return GratisLimits.buddyLeft(used: ledger.buddyUsed[key] ?? 0, bonus: ledger.buddyBonus[key] ?? 0, pro: pro)
    }

    // MARK: Ändern

    func finishSetup(nickname: String, habits: Habits) {
        ledger.nickname = String(nickname.trimmingCharacters(in: .whitespacesAndNewlines).prefix(20))
        ledger.habits = habits.clamped
        ledger.setupDone = true
        writeLedgerFile()
    }

    func updateHabits(_ habits: Habits) {
        ledger.habits = habits.clamped
        writeLedgerFile()
    }

    func rename(_ nickname: String) {
        let trimmed = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        ledger.nickname = String(trimmed.prefix(20))
        writeLedgerFile()
    }

    @discardableResult
    func openRound(vice: Vice, stretch: Stretch, openLength: Int = 21, label: String? = nil) -> Pledge {
        let window = Season.window(stretch, from: today, openLength: openLength)
        let fresh = Pledge(id: RoundCode.freshRoundID(), vice: vice, stretch: stretch, start: window.start,
                           length: window.length, label: label)
        ledger.pledges.append(fresh)
        ledger.focusID = fresh.id
        writeLedgerFile()
        return fresh
    }

    enum JoinResult: Equatable { case joined, alreadyIn, needsPro }

    func join(_ invitation: Invitation, pro: Bool) -> JoinResult {
        if ledger.pledges.contains(where: { $0.id == invitation.roundID }) {
            ledger.focusID = invitation.roundID
            writeLedgerFile()
            return .alreadyIn
        }
        guard GratisLimits.mayOpenRound(openRounds: openRounds.count, pro: pro) else { return .needsPro }
        ledger.pledges.append(invitation.makePledge())
        var circle = Huddle(roundID: invitation.roundID)
        if invitation.host.lowercased() != ledger.nickname.lowercased() {
            circle.mates.append(Mate(nickname: invitation.host, dayNumber: 0, kept: 0, slips: 0))
        }
        ledger.huddles[invitation.roundID] = circle
        ledger.focusID = invitation.roundID
        writeLedgerFile()
        return .joined
    }

    func absorb(_ standing: Standing) -> Huddle.Verdict {
        guard ledger.pledges.contains(where: { $0.id == standing.roundID }) else { return .otherRound }
        var circle = ledger.huddles[standing.roundID] ?? Huddle(roundID: standing.roundID)
        let verdict = circle.absorb(standing, myName: ledger.nickname)
        ledger.huddles[standing.roundID] = circle
        writeLedgerFile()
        return verdict
    }

    func dropMate(_ nickname: String, from pledge: Pledge) {
        var circle = huddle(for: pledge)
        circle.remove(nickname)
        ledger.huddles[pledge.id] = circle
        writeLedgerFile()
    }

    func record(_ outcome: DayOutcome?, on day: DayStamp, in pledgeID: String) {
        guard let slot = ledger.pledges.firstIndex(where: { $0.id == pledgeID }) else { return }
        ledger.pledges[slot].record(outcome, on: day, today: today)
        writeLedgerFile()
    }

    func focusOn(_ pledgeID: String) {
        ledger.focusID = pledgeID
        writeLedgerFile()
    }

    func removeRound(_ pledgeID: String) {
        ledger.pledges.removeAll { $0.id == pledgeID }
        ledger.huddles[pledgeID] = nil
        if ledger.focusID == pledgeID { ledger.focusID = nil }
        writeLedgerFile()
    }

    func noteBuddyMessage() {
        ledger.buddyUsed[today.description, default: 0] += 1
        trimDayCounters()
        writeLedgerFile()
    }

    func grantBuddyBonus() {
        ledger.buddyBonus[today.description, default: 0] += GratisLimits.bonusPerVideo
        writeLedgerFile()
    }

    /// Alles löschen (Mehr → „Alle Daten löschen“).
    func wipe() {
        ledger = JarLedger()
        writeLedgerFile()
    }

    // MARK: Intern

    /// Zähler älter als heute werden nicht mehr gebraucht.
    private func trimDayCounters() {
        let key = today.description
        ledger.buddyUsed = ledger.buddyUsed.filter { $0.key == key }
        ledger.buddyBonus = ledger.buddyBonus.filter { $0.key == key }
    }

    private func writeLedgerFile() {
        guard let file, let data = try? JSONEncoder().encode(ledger) else { return }
        try? data.write(to: file, options: [.atomic, .completeFileProtection])
    }

    /// Store-Bilder: Januar-Runde an Tag 17 mit drei Freunden.
    static func showcaseLedger(today: DayStamp) -> JarLedger {
        var ledger = JarLedger()
        ledger.nickname = "Mia"
        ledger.habits = Habits(sugarGrams: 70, sugarSpend: 2.2, drinksPerWeek: 6, drinkPrice: 5, screenHours: 3.5)
        let start = today.adding(days: -16)
        var pledge = Pledge(id: "7K2Q9XMA", vice: .sugar, stretch: .january, start: start, length: 31)
        for slot in 0..<17 { pledge.outcomes[slot] = slot == 9 ? .slipped : .kept }
        ledger.pledges = [pledge]
        ledger.focusID = pledge.id
        ledger.huddles[pledge.id] = Huddle(roundID: pledge.id, mates: [
            Mate(nickname: "Jonas", dayNumber: 17, kept: 17, slips: 0),
            Mate(nickname: "Lena", dayNumber: 16, kept: 14, slips: 2),
            Mate(nickname: "Can", dayNumber: 12, kept: 9, slips: 3),
        ])
        ledger.setupDone = true
        return ledger
    }
}
