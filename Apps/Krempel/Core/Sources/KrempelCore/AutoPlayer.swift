import Foundation

/// Referenz-Bot „greedy" (RULES.md §11) — identisch zum Python-Simulator.
public enum AutoPlayer {
    /// Spielt einen ganzen Tag ab Phase `shopping` bis einschließlich `endDay`.
    public static func greedyDay(_ run: inout RunState, catalog: Catalog) {
        guard run.outcome == nil, run.phase == .shopping else { return }

        // (1) Kisten: Tag 1–3 in Reihenfolge kaufen, solange Kasse − Preis ≥ 0; Tag 4 nichts.
        if !run.isDayFour {
            for i in run.offers.indices {
                let o = run.offers[i]
                if !o.bought && run.cash - o.price >= 0 {
                    _ = run.buyCrate(at: i, catalog: catalog)
                }
            }
        }
        // (2) Versteigerung: nicht bieten.
        run.finishShopping()
        // (3) Stand legen.
        run.autoArrange(catalog: catalog)
        // (4) Markt: insist bei walk ≤ 30, sonst accept.
        run.openMarket(catalog: catalog)
        while let q = run.currentQuote(catalog: catalog) {
            _ = run.respond(q.walk <= 30 ? .insist : .accept, catalog: catalog)
        }
        run.closeMarket(catalog: catalog)
        // (5) Abend: Kuriositäten in Reihenfolge, Slot frei und Kasse − Preis ≥ Miete × (Tag 4 ? 1 : 0).
        for id in run.curioShop {
            let price = Economy.curioPrice(catalog.curio(id), act: run.act, catalog: catalog)
            let reserve = run.isDayFour ? run.rentDue(catalog: catalog) : 0
            if run.curios.count < catalog.balance.curioSlots && run.cash - price >= reserve {
                _ = run.buyCurio(id, catalog: catalog)
            }
        }
        // (6)
        run.endDay(catalog: catalog)
    }

    /// Spielt greedy, bis der Lauf endet, die Saison gewonnen ist (`stopAtSeasonWin`) oder `maxDays` erreicht sind (additiv).
    @discardableResult
    public static func greedyRun(_ run: inout RunState, catalog: Catalog, stopAtSeasonWin: Bool = true, maxDays: Int = 400) -> Int {
        var days = 0
        while run.outcome == nil && days < maxDays && !(stopAtSeasonWin && run.seasonWon) {
            greedyDay(&run, catalog: catalog)
            days += 1
        }
        return days
    }
}
