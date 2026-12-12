import Foundation

/// Kompletter Laufzustand (RULES.md §5, §8). Codable → Autosave nach jedem Schritt.
public struct RunState: Codable, Hashable, Sendable {
    public private(set) var phase: Phase
    public private(set) var outcome: Outcome?
    public let merchantId: String
    public let difficulty: Int
    public let seed: UInt64
    public let daily: Bool
    public var pro: Bool
    public let upgrades: [String]
    public private(set) var act: Int
    public private(set) var day: Int
    public private(set) var cash: Int
    public private(set) var earned: Int
    public private(set) var seasonWon: Bool
    public private(set) var curios: [String]
    public private(set) var stock: [Owned]
    public private(set) var board: [Owned?]
    public private(set) var weatherId: String
    public private(set) var offers: [CrateOffer]
    public private(set) var auction: AuctionLot?
    public private(set) var rerollUsed: Bool
    public private(set) var lastUnpacked: [Owned]
    public private(set) var visits: [Visit]
    public private(set) var visitCursor: Int
    public private(set) var curioShop: [String]
    public private(set) var today: DaySummary
    /// Seit dem letzten `drainFound()` gezogene Item-IDs (Stempel fürs Sammelbuch).
    public private(set) var foundItemIds: [String]

    // MARK: Zusätze (additiv)
    /// Zufallsstrom des Laufs (§1).
    public private(set) var rng: SeededRNG
    /// Nächste zu vergebende uid (ab 1).
    public private(set) var nextUid: Int
    /// Tage pro Akt (aus balance.json beim Start festgeschrieben).
    public let daysPerAct: Int
    /// Akte der Saison (aus balance.json beim Start festgeschrieben).
    public let seasonActs: Int

    // MARK: Zusätze 1.1 (optional → alte Spielstände laden weiter, fehlender Schlüssel = nil)
    /// Teuerster Verkauf des Laufs (Ergebniskarte).
    public private(set) var bestSale: BestSale?
    /// Herausforderung aus einem Gratis-Lauf: Stücke und Kuriositäten nur aus dem Gratis-Bestand ziehen, auch wenn
    /// dieser Lauf Pro ist. Nur so zieht derselbe Seed bei beiden Spielern dieselben Stücke.
    public private(set) var freePool: Bool?

    /// Ob Stücke/Kuriositäten aus dem vollen Bestand gezogen werden.
    public var drawsFromFullPool: Bool { pro && freePool != true }

    private init(merchantId: String, difficulty: Int, seed: UInt64, daily: Bool, pro: Bool, upgrades: [String],
                 cash: Int, curios: [String], daysPerAct: Int, seasonActs: Int) {
        phase = .shopping
        outcome = nil
        self.merchantId = merchantId
        self.difficulty = difficulty
        self.seed = seed
        self.daily = daily
        self.pro = pro
        self.upgrades = upgrades
        act = 1
        day = 1
        self.cash = cash
        earned = 0
        seasonWon = false
        self.curios = curios
        stock = []
        board = Array(repeating: nil, count: BoardScorer.cells)
        weatherId = ""
        offers = []
        auction = nil
        rerollUsed = false
        lastUnpacked = []
        visits = []
        visitCursor = 0
        curioShop = []
        today = DaySummary()
        foundItemIds = []
        rng = SeededRNG(seed: seed)
        nextUid = 1
        self.daysPerAct = daysPerAct
        self.seasonActs = seasonActs
    }

    /// Neuer Lauf (§8). Tageslauf: immer `hilde`, Schwierigkeit 1, keine Upgrades.
    /// `freePool` (1.1, Herausforderung): nur Gratis-Stücke/-Kuriositäten ziehen, auch im Pro-Lauf.
    public static func new(merchant: String, difficulty: Int, seed: UInt64, daily: Bool, pro: Bool,
                           upgrades: [String], catalog: Catalog, freePool: Bool = false) -> RunState {
        let mId = daily ? "hilde" : merchant
        let diff = daily ? 1 : min(max(difficulty, 1), 10)
        let ups = daily ? [] : upgrades
        let m = catalog.merchant(mId)
        let cash = m.startCash + (ups.contains("cashbox") ? 15 : 0)
        var curios: [String] = []
        if let s = m.startCurio { curios.append(s) }
        var run = RunState(merchantId: mId, difficulty: diff, seed: seed, daily: daily, pro: pro, upgrades: ups,
                           cash: cash, curios: curios, daysPerAct: catalog.balance.daysPerAct,
                           seasonActs: catalog.balance.acts)
        if freePool { run.freePool = true }
        run.startDay(catalog)
        return run
    }

    // MARK: Abgeleitete Werte

    /// Miete des laufenden Akts (nutzt `Catalog.shared`; mit eigenem Katalog `rentDue(catalog:)`).
    public var rentDue: Int { rentDue(catalog: Catalog.shared) }

    public func rentDue(catalog: Catalog) -> Int {
        Economy.rent(act: act, difficulty: difficulty, curios: curios, catalog: catalog)
    }

    /// Verbleibende Markttage im Akt, heute eingeschlossen (Tag 4 → 1).
    public var daysLeftInAct: Int { max(daysPerAct - day + 1, 0) }

    public var isDayFour: Bool { day >= daysPerAct }

    // MARK: Morgen (§5.1)

    private mutating func startDay(_ c: Catalog) {
        phase = .shopping
        today = DaySummary()
        rerollUsed = false
        lastUnpacked = []
        visits = []
        visitCursor = 0
        curioShop = []

        let wi = rng.weightedIndex(c.weathers.map { $0.weight })
        weatherId = c.weathers[wi].id

        var newOffers: [CrateOffer] = []
        for _ in 0..<c.balance.offersPerDay { newOffers.append(drawOffer(c)) }
        offers = newOffers

        let tag = c.tags[rng.below(c.tags.count)].id
        let rarity = rng.weighted(c.balance.auctionRarityOdds)
        let item = pickItem(tag: tag, rarity: rarity, c)
        let cond = rng.weighted(c.balance.conditionOdds)
        let v = BoardScorer.cellBase(item: item, condition: cond, act: act, curios: curios, catalog: c)
        let range = HaggleModel.rivalRange(value: v, curios: curios, catalog: c)
        auction = AuctionLot(itemId: item.id, condition: cond, value: v, low: range.low, high: range.high,
                             closed: false, won: nil)
    }

    private mutating func drawOffer(_ c: Catalog) -> CrateOffer {
        let pool = c.cratePool(act: act)
        let crate = pool[rng.weightedIndex(pool.map { $0.weight })]
        return CrateOffer(crateId: crate.id,
                          price: Economy.cratePrice(crate, act: act, curios: curios, catalog: c),
                          bought: false)
    }

    /// §4 Schritt 3: Kandidaten mit Tag und Seltenheit, sonst nur Tag.
    private mutating func pickItem(tag: Tag, rarity: Rarity, _ c: Catalog) -> ItemDef {
        let pool = c.itemPool(pro: drawsFromFullPool)
        var cands = pool.filter { $0.tag == tag && $0.rarity == rarity }
        if cands.isEmpty { cands = pool.filter { $0.tag == tag } }
        if cands.isEmpty { cands = pool }
        return cands[rng.below(cands.count)]
    }

    private mutating func grant(_ itemId: String, _ cond: Condition) -> Owned {
        let o = Owned(uid: nextUid, itemId: itemId, condition: cond)
        nextUid += 1
        stock.append(o)
        foundItemIds.append(itemId)
        return o
    }

    // MARK: Einkauf (§5.2)

    public mutating func buyCrate(at index: Int, catalog: Catalog) -> [Owned]? {
        guard phase == .shopping, offers.indices.contains(index), !offers[index].bought,
              cash >= offers[index].price else { return nil }
        let price = offers[index].price
        cash -= price
        today.spent += price
        offers[index].bought = true
        let crate = catalog.crate(offers[index].crateId)
        let n = Economy.crateItemCount(crate, curios: curios, catalog: catalog)
        var got: [Owned] = []
        for _ in 0..<n {
            let tag = rng.weighted(crate.tagOdds)
            let rarity = rng.weighted(crate.rarityOdds)
            let item = pickItem(tag: tag, rarity: rarity, catalog)
            let cond = rng.weighted(catalog.balance.conditionOdds)
            got.append(grant(item.id, cond))
        }
        lastUnpacked = got
        return got
    }

    public func auctionChance(bid: Int) -> Int {
        guard let a = auction else { return 0 }
        return HaggleModel.auctionWinChance(bid: bid, low: a.low, high: a.high)
    }

    public mutating func bid(_ amount: Int, catalog: Catalog) -> Bool? {
        guard phase == .shopping, var a = auction, !a.closed, amount >= 1, amount <= cash else { return nil }
        let limit = a.low + rng.below(a.high - a.low + 1)
        let win = amount > limit
        a.closed = true
        a.won = win
        auction = a
        if win {
            cash -= amount
            today.spent += amount
            let o = grant(a.itemId, a.condition)
            lastUnpacked = [o]
        }
        return win
    }

    /// Kisten nachfüllen: alle nicht gekauften Angebote neu ziehen. Einmal pro Tag. Werbe-Gating macht die App.
    public mutating func rerollOffers(catalog: Catalog) -> Bool {
        guard phase == .shopping, !rerollUsed else { return false }
        for i in offers.indices where !offers[i].bought {
            let fresh = drawOffer(catalog)
            offers[i] = fresh
        }
        rerollUsed = true
        return true
    }

    public mutating func finishShopping() {
        guard phase == .shopping else { return }
        if var a = auction, !a.closed {
            a.closed = true
            auction = a
        }
        phase = .arranging
    }

    // MARK: Stand (§5.3)

    public mutating func place(uid: Int, at cell: Int) {
        guard phase != .ended, cell >= 0, cell < board.count else { return }
        if let si = stock.firstIndex(where: { $0.uid == uid }) {
            let piece = stock.remove(at: si)
            if let old = board[cell] { stock.insert(old, at: si) }
            board[cell] = piece
        } else if let from = board.firstIndex(where: { $0?.uid == uid }) {
            guard from != cell else { return }
            let piece = board[from]
            board[from] = board[cell]
            board[cell] = piece
        }
    }

    public mutating func unplace(cell: Int) {
        guard phase != .ended, cell >= 0, cell < board.count, let o = board[cell] else { return }
        board[cell] = nil
        stock.append(o)
    }

    public func preview(catalog: Catalog) -> [CellScore] {
        BoardScorer.score(board: board, act: act, curios: curios, catalog: catalog)
    }

    /// §11 Schritt 3: alles ins Lager, nach cellBase absteigend (Gleichstand uid aufsteigend), die ersten 12 auf Felder 0…11.
    public mutating func autoArrange(catalog: Catalog) {
        guard phase != .ended else { return }
        var all = stock
        for o in board { if let o { all.append(o) } }
        let a = act, cs = curios
        let keyed = all.map { o -> (Owned, Int) in
            (o, BoardScorer.cellBase(item: catalog.item(o.itemId), condition: o.condition, act: a, curios: cs, catalog: catalog))
        }
        let sorted = keyed.sorted { l, r in l.1 != r.1 ? l.1 > r.1 : l.0.uid < r.0.uid }.map { $0.0 }
        var newBoard: [Owned?] = Array(repeating: nil, count: BoardScorer.cells)
        for i in 0..<min(BoardScorer.cells, sorted.count) { newBoard[i] = sorted[i] }
        board = newBoard
        stock = Array(sorted.dropFirst(BoardScorer.cells))
    }

    public mutating func openMarket(catalog: Catalog) {
        guard phase == .arranging || phase == .shopping else { return }
        finishShopping()
        let n = MarketModel.customerCount(weatherId: weatherId, curios: curios, upgrades: upgrades, catalog: catalog)
        var vs: [Visit] = []
        for k in 0..<n {
            let cu = catalog.customers[rng.weightedIndex(catalog.customers.map { $0.weight })]
            let wish: Tag? = cu.wish.isEmpty ? nil : cu.wish[rng.below(cu.wish.count)]
            let raw = cu.budgetMin + rng.below(max(cu.budgetMax - cu.budgetMin + 1, 1))
            let budget = MarketModel.budget(raw: raw, visitIndex: k, act: act, weatherId: weatherId,
                                            curios: curios, catalog: catalog)
            vs.append(Visit(index: k, customerId: cu.id, wish: wish, budget: budget))
        }
        visits = vs
        visitCursor = 0
        phase = .market
    }

    // MARK: Markt (§7)

    public func currentQuote(catalog: Catalog) -> VisitQuote? {
        guard phase == .market, visitCursor < visits.count else { return nil }
        return MarketModel.quote(visit: visits[visitCursor], board: board, act: act, curios: curios, catalog: catalog)
    }

    public mutating func respond(_ r: Response, catalog: Catalog) -> SaleResult {
        guard let q = currentQuote(catalog: catalog) else {
            return SaleResult(visit: Visit(index: -1, customerId: "", wish: nil, budget: 0),
                              sold: false, uid: nil, revenue: 0, walkedAway: false)
        }
        visitCursor += 1
        guard let cell = q.cell else {
            today.missed += 1
            return SaleResult(visit: q.visit, sold: false, uid: nil, revenue: 0, walkedAway: false)
        }
        if q.paysFull { return sell(q, cell: cell, price: q.ask, catalog) }
        switch r {
        case .accept:
            return sell(q, cell: cell, price: q.offer, catalog)
        case .insist:
            let roll = rng.d100()
            if roll < q.walk {
                today.walked += 1
                return SaleResult(visit: q.visit, sold: false, uid: nil, revenue: 0, walkedAway: true)
            }
            return sell(q, cell: cell, price: q.ask, catalog)
        case .decline:
            today.missed += 1
            return SaleResult(visit: q.visit, sold: false, uid: nil, revenue: 0, walkedAway: false)
        }
    }

    private mutating func sell(_ q: VisitQuote, cell: Int, price: Int, _ c: Catalog) -> SaleResult {
        let total = price + Economy.saleFlat(curios: curios, catalog: c)
        if let piece = board[cell], total > (bestSale?.revenue ?? 0) {
            bestSale = BestSale(itemId: piece.itemId, condition: piece.condition, revenue: total, act: act, day: day)
        }
        board[cell] = nil
        cash += total
        earned += total
        today.revenue += total
        today.sold += 1
        return SaleResult(visit: q.visit, sold: true, uid: q.uid, revenue: total, walkedAway: false)
    }

    /// Restliche Besuche verfallen; Zinsen; Trödler ziehen (§5.5 Schritte 1–2).
    public mutating func closeMarket(catalog: Catalog) {
        guard phase == .market else { return }
        today.missed += max(visits.count - visitCursor, 0)
        visitCursor = visits.count
        cash = Economy.cashAfterInterest(cash: cash, curios: curios, catalog: catalog)
        var shop: [String] = []
        for _ in 0..<catalog.balance.curioShopSize {
            let pool = catalog.curioPool(pro: drawsFromFullPool).filter { !curios.contains($0.id) && !shop.contains($0.id) }
            if pool.isEmpty { break }
            shop.append(pool[rng.below(pool.count)].id)
        }
        curioShop = shop
        phase = .evening
    }

    // MARK: Abend (§5.5)

    public mutating func buyCurio(_ id: String, catalog: Catalog) -> Bool {
        guard phase == .evening, let si = curioShop.firstIndex(of: id),
              curios.count < catalog.balance.curioSlots else { return false }
        let price = Economy.curioPrice(catalog.curio(id), act: act, catalog: catalog)
        guard cash >= price else { return false }
        cash -= price
        today.spent += price
        curios.append(id)
        curioShop.remove(at: si)
        return true
    }

    public mutating func discardCurio(_ id: String) {
        guard phase != .ended else { return }
        curios.removeAll { $0 == id }
    }

    public mutating func endDay(catalog: Catalog) {
        guard phase == .evening else { return }
        if day < daysPerAct {
            day += 1
            startDay(catalog)
            return
        }
        let rent = rentDue(catalog: catalog)
        guard cash >= rent else {
            outcome = .evicted
            phase = .ended
            return
        }
        cash -= rent
        // Gratis-Herausforderung (1.1): auch im Pro-Lauf nach Akt 1 Schluss, wie beim Absender. Sonst wäre der
        // Vergleich mit einem Gratis-Ergebnis kein gleicher Markt.
        if (!pro || freePool == true) && act == 1 {
            outcome = .paywall
            phase = .ended
            return
        }
        if act >= seasonActs { seasonWon = true }
        act += 1
        day = 1
        startDay(catalog)
    }

    /// Nach Pro-Kauf: ein mit `paywall` beendeter Lauf geht in Akt 2 weiter (additiv). Miete ist bereits bezahlt.
    public mutating func resumeAfterPaywall(catalog: Catalog) -> Bool {
        guard outcome == .paywall, pro else { return false }
        outcome = nil
        act += 1
        day = 1
        startDay(catalog)
        return true
    }

    public mutating func abandon() {
        guard outcome == nil else { return }
        outcome = .abandoned
        phase = .ended
    }

    public mutating func drainFound() -> [String] {
        let f = foundItemIds
        foundItemIds = []
        return f
    }

    /// Nur für Tests, Screenshots und Debug-Menüs (additiv): Kasse/Kuriositäten direkt setzen.
    public mutating func debugOverride(cash: Int? = nil, curios: [String]? = nil) {
        if let cash { self.cash = cash }
        if let curios { self.curios = curios }
    }
}
