import Foundation

/// Preise, Miete, Aktskalen (RULES.md §3).
public enum Economy {
    /// `scale(arr, endlessPct, act)`: act ≤ len → arr[act-1]; sonst ab arr.last je weiterem Akt `v = v * endlessPct / 100`.
    public static func scale(_ arr: [Int], endlessPct: Int, act: Int) -> Int {
        let a = max(act, 1)
        if a <= arr.count { return arr[a - 1] }
        var v = arr[arr.count - 1]
        for _ in arr.count..<a { v = v * endlessPct / 100 }
        return v
    }

    public static func valuePct(act: Int, catalog: Catalog) -> Int {
        scale(catalog.balance.valueActPct, endlessPct: catalog.balance.valueEndlessPct, act: act)
    }

    public static func budgetPct(act: Int, catalog: Catalog) -> Int {
        scale(catalog.balance.budgetActPct, endlessPct: catalog.balance.budgetEndlessPct, act: act)
    }

    public static func cratePct(act: Int, catalog: Catalog) -> Int {
        scale(catalog.balance.cratePriceActPct, endlessPct: catalog.balance.cratePriceEndlessPct, act: act)
    }

    public static func curioPct(act: Int, catalog: Catalog) -> Int {
        scale(catalog.balance.curioPriceActPct, endlessPct: catalog.balance.curioPriceEndlessPct, act: act)
    }

    public static func rent(act: Int, difficulty: Int, curios: [String], catalog: Catalog) -> Int {
        let b = catalog.balance
        var r = scale(b.rentBase, endlessPct: b.rentEndlessPct, act: act)
        let d = min(max(difficulty, 1), 10)
        r = r * (100 + b.difficultyRentStepPct * (d - 1)) / 100
        for (_, e) in catalog.effects(curios) where e.kind == "rentPct" {
            r = r * (e.pct ?? 100) / 100
        }
        return r
    }

    public static func cratePrice(_ crate: CrateDef, act: Int, curios: [String], catalog: Catalog) -> Int {
        var p = crate.price * cratePct(act: act, catalog: catalog) / 100
        for (_, e) in catalog.effects(curios) where e.kind == "cratePricePct" {
            p = p * (e.pct ?? 100) / 100
        }
        return max(p, 1)
    }

    public static func curioPrice(_ curio: CurioDef, act: Int, catalog: Catalog) -> Int {
        curio.price * curioPct(act: act, catalog: catalog) / 100
    }

    // MARK: Zusätze (additiv)

    /// Stückzahl einer Kiste: `count + Σ crateExtra`.
    public static func crateItemCount(_ crate: CrateDef, curios: [String], catalog: Catalog) -> Int {
        var n = crate.count
        for (_, e) in catalog.effects(curios) where e.kind == "crateExtra" { n += e.count ?? 0 }
        return n
    }

    /// Kasse nach den Abendzinsen (§5.5 Schritt 1).
    public static func cashAfterInterest(cash: Int, curios: [String], catalog: Catalog) -> Int {
        var c = cash
        for (_, e) in catalog.effects(curios) where e.kind == "interest" {
            c += min(max(c, 0) * (e.pct ?? 0) / 100, e.cap ?? Int.max)
        }
        return c
    }

    /// Σ saleFlat der Kuriositäten.
    public static func saleFlat(curios: [String], catalog: Catalog) -> Int {
        var s = 0
        for (_, e) in catalog.effects(curios) where e.kind == "saleFlat" { s += e.amount ?? 0 }
        return s
    }
}

/// Feilschen und Versteigerung (RULES.md §5.1, §5.2, §7).
public enum HaggleModel {
    public static func offer(value: Int, budget: Int, customer: CustomerDef) -> Int {
        max(1, min(value, budget) * customer.offerPct / 100)
    }

    public static func walkChance(value: Int, budget: Int, customer: CustomerDef, curios: [String], catalog: Catalog) -> Int {
        let bud = max(budget, 1)
        let over = value > bud ? (value - bud) * 100 / bud : 0
        var walk = customer.walkBase + over
        for (_, e) in catalog.effects(curios) where e.kind == "walkReduce" { walk -= e.points ?? 0 }
        return min(max(walk, catalog.balance.walkMin), catalog.balance.walkMax)
    }

    /// Angezeigte Siegchance in Prozent: `clamp(b - lo, 0, hi-lo+1) * 100 / (hi-lo+1)`.
    public static func auctionWinChance(bid: Int, low: Int, high: Int) -> Int {
        let span = max(high - low + 1, 1)
        let wins = min(max(bid - low, 0), span)
        return wins * 100 / span
    }

    /// Gegenbieter-Spanne (additiv): `lo = v*rivalLowPct/100`, `hi = v*rivalHighPct/100`, je rivalPct-Kuriosität skaliert, `hi = max(hi, lo)`.
    public static func rivalRange(value: Int, curios: [String], catalog: Catalog) -> (low: Int, high: Int) {
        var lo = value * catalog.balance.rivalLowPct / 100
        var hi = value * catalog.balance.rivalHighPct / 100
        for (_, e) in catalog.effects(curios) where e.kind == "rivalPct" {
            let p = e.pct ?? 100
            lo = lo * p / 100
            hi = hi * p / 100
        }
        return (lo, max(hi, lo))
    }
}

/// Kundschaft (RULES.md §7) als reine Funktionen (additiv; von RunState benutzt).
public enum MarketModel {
    /// Anzahl der Besuche eines Markttags.
    public static func customerCount(weatherId: String, curios: [String], upgrades: [String], catalog: Catalog) -> Int {
        let w = catalog.weather(weatherId)
        let fx = catalog.effects(curios)
        var wd = w.customersDelta
        if wd < 0 {
            let shielded = fx.contains { $0.effect.kind == "weatherShield" && $0.effect.weather == w.id }
            if shielded {
                wd = 0
            } else if upgrades.contains("awning") {
                wd = max(wd, -1)
            }
        }
        var n = catalog.balance.customersBase + wd
        for (_, e) in fx {
            if e.kind == "customers" { n += e.delta ?? 0 }
            if e.kind == "customersIfWeather", e.weather == w.id { n += e.delta ?? 0 }
        }
        if upgrades.contains("lights") { n += 1 }
        return max(n, catalog.balance.customersMin)
    }

    /// Budget eines Besuchs aus dem Rohwurf `budgetMin + below(...)`.
    /// Reihenfolge: Akt, Wetter (außer abgeschirmt), alle budgetPct-Kuriositäten (Slot-Reihenfolge), dann earlyBudget (Slot-Reihenfolge).
    public static func budget(raw: Int, visitIndex: Int, act: Int, weatherId: String, curios: [String], catalog: Catalog) -> Int {
        let w = catalog.weather(weatherId)
        let fx = catalog.effects(curios)
        var b = raw * Economy.budgetPct(act: act, catalog: catalog) / 100
        let shielded = fx.contains { $0.effect.kind == "weatherShield" && $0.effect.weather == w.id }
        if !shielded { b = b * w.budgetPct / 100 }
        for (_, e) in fx where e.kind == "budgetPct" { b = b * (100 + (e.pct ?? 0)) / 100 }
        for (_, e) in fx where e.kind == "earlyBudget" {
            if visitIndex < (e.count ?? 0) { b = b * (100 + (e.pct ?? 0)) / 100 }
        }
        return max(b, 1)
    }

    /// Ziel und Preise eines Besuchs auf dem aktuellen Stand.
    public static func quote(visit: Visit, board: [Owned?], act: Int, curios: [String], catalog: Catalog) -> VisitQuote {
        let scores = BoardScorer.score(board: board, act: act, curios: curios, catalog: catalog)
        var target: CellScore?
        if let wish = visit.wish {
            for s in scores where catalog.item(board[s.cell]!.itemId).tag == wish {
                if target == nil || s.value > target!.value { target = s }
            }
        } else {
            for s in scores where s.value <= visit.budget {
                if target == nil || s.value > target!.value { target = s }
            }
            if target == nil {
                for s in scores where target == nil || s.value < target!.value { target = s }
            }
        }
        guard let t = target else {
            return VisitQuote(visit: visit, cell: nil, uid: nil, value: 0, offer: 0, ask: 0, walk: 0, paysFull: false)
        }
        let cust = catalog.customer(visit.customerId)
        let full = visit.index == 0 && catalog.effects(curios).contains { $0.effect.kind == "firstFullPay" }
        return VisitQuote(
            visit: visit, cell: t.cell, uid: t.uid, value: t.value,
            offer: HaggleModel.offer(value: t.value, budget: visit.budget, customer: cust),
            ask: t.value,
            walk: HaggleModel.walkChance(value: t.value, budget: visit.budget, customer: cust, curios: curios, catalog: catalog),
            paysFull: full)
    }
}
