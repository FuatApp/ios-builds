import SwiftUI
import KrempelCore

/// Spielablauf der App: hält Lauf und Sammelbuch, ruft nur die KrempelCore-API auf und sichert nach
/// JEDEM Schritt (SaveStore). Fortschritt im Sammelbuch wird immer gutgeschrieben, auch beim Scheitern.
@MainActor
final class GameSession: ObservableObject {
    enum Spot: Equatable {
        case start, merchants, run, book
    }

    /// Lauf-Einstellungen für den Sofort-Neustart.
    struct RunConfig: Equatable {
        let merchant: String
        let difficulty: Int
        let daily: Bool
    }

    let catalog: Catalog
    let lang: Lang
    let switches: LaunchSwitches
    let feedback: Feedback

    @Published private(set) var run: RunState?
    @Published private(set) var meta: MetaState
    @Published var route: Spot = .start
    @Published var showSettings = false
    @Published var showPaywall = false
    /// Gerade gekaufte Stücke, die noch im Zeitungspapier stecken.
    @Published var unpacking: [Owned]?
    /// Letzter Verkauf (für die Rückmeldung im Markt).
    @Published private(set) var lastSale: SaleResult?
    @Published private(set) var lastConfig: RunConfig?
    /// Per Link erhaltene Herausforderung, die noch angenommen oder verworfen werden will.
    @Published var invitation: ChallengeLink?
    /// Angenommene Herausforderung (Ziel auf der Ergebniskarte); gilt, solange `run.seed` passt.
    @Published private(set) var activeChallenge: ChallengeLink?

    private let saves: SaveStore
    private let challengeURL: URL
    private var pro = false
    private var endRecorded = false

    init(catalog: Catalog, switches: LaunchSwitches, feedback: Feedback) {
        self.catalog = catalog
        self.lang = GameLanguage.current
        self.switches = switches
        self.feedback = feedback
        let dir = Self.saveDirectory(fresh: switches.automated)
        let store = SaveStore(directory: dir)
        saves = store
        challengeURL = dir.appendingPathComponent("challenge.json")
        meta = store.loadMeta()
        if let saved = store.loadRun(), saved.phase != .ended {
            run = saved
            lastConfig = RunConfig(merchant: saved.merchantId, difficulty: saved.difficulty, daily: saved.daily)
            if let data = try? Data(contentsOf: challengeURL),
               let link = try? JSONDecoder().decode(ChallengeLink.self, from: data), link.seed == saved.seed {
                activeChallenge = link
            }
        }
        if let scene = switches.scene {
            loadScene(scene)
        }
        if switches.automated, let text = switches.openURL, let url = URL(string: text) {
            receive(url)
        }
    }

    private static func saveDirectory(fresh: Bool) -> URL {
        let fm = FileManager.default
        let base: URL
        if fresh {
            base = fm.temporaryDirectory.appendingPathComponent("krempel-\(UUID().uuidString)", isDirectory: true)
        } else {
            let support = (try? fm.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                       appropriateFor: nil, create: true)) ?? fm.temporaryDirectory
            base = support.appendingPathComponent("Krempel", isDirectory: true)
        }
        try? fm.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }

    // MARK: Abfragen

    var hasActiveRun: Bool { run.map { $0.phase != .ended } ?? false }
    var isPro: Bool { pro }

    var currentQuote: VisitQuote? { run?.currentQuote(catalog: catalog) }

    var previewScores: [CellScore] { run?.preview(catalog: catalog) ?? [] }

    func chain(forCell cell: Int?) -> [ChainStep] {
        guard let cell else { return [] }
        return previewScores.first(where: { $0.cell == cell })?.chain ?? []
    }

    func item(_ owned: Owned) -> ItemDef? { catalog.items.first(where: { $0.id == owned.itemId }) }
    func itemDef(_ id: String) -> ItemDef? { catalog.items.first(where: { $0.id == id }) }
    func curioDef(_ id: String) -> CurioDef? { catalog.curios.first(where: { $0.id == id }) }
    func crateDef(_ id: String) -> CrateDef? { catalog.crates.first(where: { $0.id == id }) }
    func customerDef(_ id: String) -> CustomerDef? { catalog.customers.first(where: { $0.id == id }) }
    func weatherDef(_ id: String) -> WeatherDef? { catalog.weathers.first(where: { $0.id == id }) }
    func merchantDef(_ id: String) -> MerchantDef? { catalog.merchants.first(where: { $0.id == id }) }

    func conditionName(_ c: Condition) -> String {
        switch c {
        case .chipped: return String(localized: "condition.chipped")
        case .good: return String(localized: "condition.good")
        case .mint: return String(localized: "condition.mint")
        }
    }

    // MARK: Pro

    /// Pro-Status aus StoreKit (oder Vorschau). Ein laufender Gratis-Lauf wird sofort Pro.
    func setPro(_ value: Bool) {
        pro = value
        guard value, var r = run, !r.pro else { return }
        r.pro = true
        if r.outcome == .paywall {
            // Pro am Ende von Akt 1 gekauft: derselbe Lauf geht in Akt 2 weiter (Miete ist bezahlt).
            guard r.resumeAfterPaywall(catalog: catalog) else { return }
            endRecorded = false
        } else if r.phase == .ended {
            return
        }
        run = r
        writeSnapshot()
    }

    /// Ob der beendete Lauf nach einem Pro-Kauf weitergehen kann.
    var canResumeAfterPaywall: Bool { run?.outcome == .paywall }

    // MARK: Lauf starten / verlassen

    func startRun(merchant: String, difficulty: Int, daily: Bool) {
        let seed: UInt64
        if daily {
            seed = MetaState.dailySeed(for: Date(), calendar: Calendar.current)
        } else {
            seed = switches.seed ?? UInt64.random(in: 1 ... UInt64(UInt32.max))
        }
        let upgrades = daily ? [] : meta.unlockedUpgrades(catalog: catalog)
        let fresh = RunState.new(merchant: daily ? "hilde" : merchant,
                                 difficulty: daily ? 1 : difficulty,
                                 seed: seed, daily: daily, pro: pro,
                                 upgrades: upgrades, catalog: catalog)
        begin(fresh, daily: daily, challenge: nil)
    }

    private func begin(_ fresh: RunState, daily: Bool, challenge: ChallengeLink?) {
        lastConfig = RunConfig(merchant: fresh.merchantId, difficulty: fresh.difficulty, daily: daily)
        endRecorded = false
        unpacking = nil
        lastSale = nil
        run = fresh
        setChallenge(challenge)
        route = .run
        writeSnapshot()
        feedback.play(.murmur)
    }

    // MARK: Herausforderung per Link

    /// Link aus `onOpenURL` (oder Automation). Unlesbar oder unbekannter Händler → ignoriert.
    @discardableResult
    func receive(_ url: URL) -> Bool {
        guard let raw = ChallengeLink(url: url), let link = ChallengeRules.sanitized(raw, catalog: catalog) else {
            return false
        }
        showPaywall = false
        showSettings = false
        invitation = link
        return true
    }

    var invitationPlayable: Bool {
        guard let invitation else { return false }
        return ChallengeRules.playable(invitation, pro: pro, catalog: catalog)
    }

    /// Nimmt die Einladung an: derselbe Markt (Seed, Händler, Stufe, Ausbauten, Bestand). Ein laufender Lauf wird
    /// vorher regulär beendet und im Sammelbuch verbucht.
    func acceptInvitation() {
        guard let link = invitation else { return }
        // Ohne Pro bietet die Einladung selbst den Weg zu Krempel Pro an (InviteView); hier nichts starten.
        guard ChallengeRules.playable(link, pro: pro, catalog: catalog) else { return }
        invitation = nil
        if hasActiveRun { abandonRun() }
        let fresh = RunState.new(merchant: link.merchant, difficulty: link.difficulty, seed: link.seed, daily: false,
                                 pro: pro, upgrades: link.upgrades, catalog: catalog, freePool: link.freePool)
        begin(fresh, daily: false, challenge: link)
    }

    func dismissInvitation() {
        invitation = nil
    }

    /// Karte zum aktuellen (beendeten) Lauf.
    func cardFacts() -> CardFacts? {
        guard let run else { return nil }
        return CardFacts.make(run: run, catalog: catalog, lang: lang, challenge: activeChallenge)
    }

    private func setChallenge(_ link: ChallengeLink?) {
        activeChallenge = link
        if let link, let data = try? JSONEncoder().encode(link) {
            try? data.write(to: challengeURL, options: .atomic)
        } else {
            try? FileManager.default.removeItem(at: challengeURL)
        }
    }

    /// Sofort-Neustart vom Laufende (gleicher Händler, gleiche Stufe, neuer Seed).
    func restart() {
        guard let config = lastConfig else {
            route = .merchants
            return
        }
        startRun(merchant: config.merchant, difficulty: config.difficulty, daily: config.daily && pro)
    }

    func continueRun() {
        guard hasActiveRun else { return }
        route = .run
    }

    /// Zurück zum Start; der Lauf bleibt gesichert.
    func leaveRun() {
        writeSnapshot()
        route = .start
    }

    func abandonRun() {
        mutate { $0.abandon() }
    }

    /// Laufende-Screen verlassen.
    func closeEndedRun() {
        run = nil
        lastSale = nil
        route = .start
    }

    // MARK: Einkauf

    func buyCrate(at index: Int) {
        let bought: [Owned]?? = mutate { $0.buyCrate(at: index, catalog: catalog) }
        if let pieces = bought ?? nil {
            feedback.play(.register)
            feedback.tap()
            unpacking = pieces
        }
    }

    func auctionChance(bid: Int) -> Int { run?.auctionChance(bid: bid) ?? 0 }

    @discardableResult
    func bid(_ amount: Int) -> Bool? {
        let result: Bool?? = mutate { $0.bid(amount, catalog: catalog) }
        let won = result ?? nil
        if won == true {
            feedback.play(.coins)
            feedback.success()
        } else if won == false {
            feedback.warning()
        }
        return won
    }

    func reroll() {
        _ = mutate { $0.rerollOffers(catalog: catalog) }
        feedback.play(.crackle)
    }

    func finishShopping() {
        unpacking = nil
        mutate { $0.finishShopping() }
    }

    // MARK: Stand

    func place(uid: Int, at cell: Int) {
        guard cell >= 0, cell < 12 else { return }
        mutate { $0.place(uid: uid, at: cell) }
        feedback.tap()
    }

    func unplace(cell: Int) {
        mutate { $0.unplace(cell: cell) }
        feedback.tap()
    }

    func autoArrange() {
        mutate { $0.autoArrange(catalog: catalog) }
        feedback.tap()
    }

    func openMarket() {
        lastSale = nil
        mutate { $0.openMarket(catalog: catalog) }
        feedback.play(.murmur)
    }

    // MARK: Markt

    func respond(_ response: Response) {
        let result: SaleResult? = mutate { $0.respond(response, catalog: catalog) }
        lastSale = result
        if let result, result.sold {
            feedback.play(.coins)
            feedback.success()
        } else if result?.walkedAway == true {
            feedback.warning()
        }
    }

    func closeMarket() {
        lastSale = nil
        mutate { $0.closeMarket(catalog: catalog) }
        feedback.play(.register)
    }

    // MARK: Abend

    func curioPrice(_ id: String) -> Int {
        guard let def = curioDef(id), let run else { return 0 }
        return Economy.curioPrice(def, act: run.act, catalog: catalog)
    }

    func buyCurio(_ id: String) {
        let ok: Bool? = mutate { $0.buyCurio(id, catalog: catalog) }
        if ok == true {
            feedback.play(.stamp)
            feedback.success()
        }
    }

    func discardCurio(_ id: String) {
        mutate { $0.discardCurio(id) }
    }

    func endDay() {
        mutate { $0.endDay(catalog: catalog) }
        if let run, run.phase != .ended {
            feedback.play(.register)
        }
    }

    // MARK: Kern

    /// Jeder Spielzug läuft hier durch: Kern-Mutation, Stempel ins Sammelbuch, Laufende verbuchen, sichern.
    @discardableResult
    private func mutate<T>(_ body: (inout RunState) -> T) -> T? {
        guard var r = run else { return nil }
        let value = body(&r)
        let found = r.drainFound()
        if !found.isEmpty {
            meta.stamp(found)
        }
        if r.phase == .ended, !endRecorded {
            endRecorded = true
            meta.record(run: r)
        }
        run = r
        writeSnapshot()
        return value
    }

    private func writeSnapshot() {
        do {
            if let run, run.phase != .ended {
                try saves.saveRun(run)
            } else {
                try saves.saveRun(nil)
            }
            try saves.saveMeta(meta)
        } catch {
            // Sichern ist best effort; der nächste Schritt versucht es erneut.
        }
    }

    // MARK: Vorbereitete Szenen (nur Automation)

    private func loadScene(_ name: String) {
        let previewPro = switches.proPreview
        pro = previewPro
        switch name {
        case "merchants":
            route = .merchants
        case "book":
            let ids = catalog.items.prefix(46).map(\.id)
            meta.stamp(Array(ids))
            meta.runs = 17
            meta.wins = 3
            meta.bestAct = 4
            meta.bestEarned = 3_240
            var daily = RunState.new(merchant: "hilde", difficulty: 1,
                                     seed: MetaState.dailySeed(for: Date(), calendar: Calendar.current),
                                     daily: true, pro: true, upgrades: [], catalog: catalog)
            for _ in 0 ..< 4 where daily.phase != .ended {
                AutoPlayer.greedyDay(&daily, catalog: catalog)
            }
            if daily.phase != .ended { daily.abandon() }
            meta.record(run: daily)
            route = .book
        case "paywall":
            route = .start
            showPaywall = true
        case "ended":
            // Beendeter Lauf mit Verkäufen: Laufende-Screen samt Ergebniskarte.
            var r = RunState.new(merchant: "hilde", difficulty: 1, seed: switches.seed ?? 7, daily: false,
                                 pro: previewPro, upgrades: [], catalog: catalog)
            for _ in 0 ..< 2 where r.phase != .ended {
                AutoPlayer.greedyDay(&r, catalog: catalog)
            }
            if r.phase != .ended { r.abandon() }
            meta.stamp(r.drainFound())
            meta.record(run: r)
            run = r
            endRecorded = true
            lastConfig = RunConfig(merchant: "hilde", difficulty: 1, daily: false)
            route = .run
        case "unlock":
            for s in UInt64(1) ... 40 {
                var r = RunState.new(merchant: "hilde", difficulty: 1, seed: s, daily: false, pro: false,
                                     upgrades: [], catalog: catalog)
                for _ in 0 ..< 4 where r.phase != .ended {
                    AutoPlayer.greedyDay(&r, catalog: catalog)
                }
                if r.outcome == .paywall {
                    run = r
                    endRecorded = true
                    lastConfig = RunConfig(merchant: "hilde", difficulty: 1, daily: false)
                    route = .run
                    return
                }
            }
            route = .start
        case "crate", "stall", "chain":
            var r = demoRun(pro: true)
            if name != "crate" {
                for i in 0 ..< r.offers.count {
                    _ = r.buyCrate(at: i, catalog: catalog)
                }
                r.finishShopping()
                r.autoArrange(catalog: catalog)
                if name == "chain" {
                    r.openMarket(catalog: catalog)
                    // Erste Kundschaft mit Ziel auf dem Stand suchen, damit die Zahlenkette steht.
                    var guardCount = 0
                    while let q = r.currentQuote(catalog: catalog), q.cell == nil, guardCount < 12 {
                        _ = r.respond(.decline, catalog: catalog)
                        guardCount += 1
                    }
                }
            }
            meta.stamp(r.drainFound())
            run = r
            lastConfig = RunConfig(merchant: r.merchantId, difficulty: r.difficulty, daily: false)
            route = .run
        default:
            break
        }
    }

    /// Ein Lauf in Akt 2 (mehr Kistenarten, höhere Werte) für die Store-Szenen.
    private func demoRun(pro: Bool) -> RunState {
        let seed = switches.seed ?? 20_261_207
        for offset in UInt64(0) ..< 30 {
            var r = RunState.new(merchant: "kalle", difficulty: 1, seed: seed &+ offset, daily: false, pro: pro,
                                 upgrades: [], catalog: catalog)
            var guardDays = 0
            while r.act < 2, r.phase != .ended, guardDays < 6 {
                AutoPlayer.greedyDay(&r, catalog: catalog)
                guardDays += 1
            }
            if r.phase == .shopping, r.act >= 2 {
                return r
            }
        }
        return RunState.new(merchant: "hilde", difficulty: 1, seed: seed, daily: false, pro: pro,
                            upgrades: [], catalog: catalog)
    }
}
