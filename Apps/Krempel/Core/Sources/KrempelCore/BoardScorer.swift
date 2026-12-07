import Foundation

/// Standwert (RULES.md §6). Stand = 12 Felder, 3 Reihen × 4 Spalten; Reihe 0 vorne, Reihe 2 hinten.
public enum BoardScorer {
    public static let cells = 12
    public static let columns = 4

    /// Zustandsfaktor nach Kuriositäten (§6 Schritt 1).
    public static func conditionPct(_ condition: Condition, curios: [String], catalog: Catalog) -> Int {
        let fx = catalog.effects(curios)
        var cp = catalog.balance.conditionPct(condition)
        if condition == .chipped, fx.contains(where: { $0.effect.kind == "conditionUpgrade" }) {
            cp = catalog.balance.conditionPct(.good)
        }
        if condition == .mint {
            for (_, e) in fx where e.kind == "mintPct" { cp = e.pct ?? cp }
        }
        return cp
    }

    public static func cellBase(item: ItemDef, condition: Condition, act: Int, curios: [String], catalog: Catalog) -> Int {
        let b = item.base * Economy.valuePct(act: act, catalog: catalog) / 100
        return b * conditionPct(condition, curios: curios, catalog: catalog) / 100
    }

    /// Orthogonale Nachbarfelder (belegt oder nicht).
    public static func neighborCells(_ i: Int) -> [Int] {
        let r = i / columns, c = i % columns
        let rows = cells / columns
        var out: [Int] = []
        if r > 0 { out.append(i - columns) }
        if c > 0 { out.append(i - 1) }
        if c < columns - 1 { out.append(i + 1) }
        if r < rows - 1 { out.append(i + columns) }
        return out
    }

    public static func score(board: [Owned?], act: Int, curios: [String], catalog: Catalog) -> [CellScore] {
        var items: [ItemDef?] = Array(repeating: nil, count: cells)
        for i in 0..<min(cells, board.count) {
            if let o = board[i] { items[i] = catalog.item(o.itemId) }
        }
        let fx = catalog.effects(curios)
        let has: (String) -> Bool = { kind in fx.contains { $0.effect.kind == kind } }
        let vinylPairs = has("vinylPairs")
        let clockNeighbor1 = has("clockNeighbor1")
        let kitschSafe = has("kitschSafe")
        var bookPct = 10
        for (_, e) in fx where e.kind == "bookPctPer" { bookPct += e.pct ?? 0 }
        let bookCount = items.reduce(0) { $0 + ($1?.tag == .books ? 1 : 0) }
        let vp = Economy.valuePct(act: act, catalog: catalog)

        var values: [Int] = Array(repeating: 0, count: cells)
        var chains: [[ChainStep]] = Array(repeating: [], count: cells)
        var occupied: [Int] = []

        for i in 0..<cells {
            guard let it = items[i], let o = board[i] else { continue }
            occupied.append(i)
            let r = i / columns, col = i % columns
            var chain: [ChainStep] = [ChainStep(kind: .base, source: it.id, amount: it.base, valueAfter: it.base)]
            var b = it.base * vp / 100
            if vp != 100 { chain.append(ChainStep(kind: .act, source: "act", amount: vp, valueAfter: b)) }
            let cp = conditionPct(o.condition, curios: curios, catalog: catalog)
            b = b * cp / 100
            chain.append(ChainStep(kind: .condition, source: o.condition.rawValue, amount: cp, valueAfter: b))

            var adds: [(String, Int)] = []
            var mults: [(String, Int)] = []
            let nb = neighborCells(i).filter { items[$0] != nil }
            func nbCount(_ tags: Set<Tag>) -> Int { nb.reduce(0) { $0 + (tags.contains(items[$1]!.tag) ? 1 : 0) } }

            switch it.tag {
            case .vinyl:
                var left = col, right = col
                while left > 0, items[r * columns + left - 1]?.tag == .vinyl { left -= 1 }
                while right < columns - 1, items[r * columns + right + 1]?.tag == .vinyl { right += 1 }
                let len = right - left + 1
                if len >= 3 {
                    mults.append(("rule.vinylRow", 200))
                } else if len == 2, vinylPairs {
                    mults.append(("rule.vinylRow", 150))
                }
            case .porcelain:
                let n = nbCount([.porcelain])
                if n > 0 { adds.append(("rule.porcelain", 50 * n)) }
            case .toys:
                if r == 0 { adds.append(("rule.toysFront", 100)) }
            case .tools:
                let n = nbCount([.tools, .clocks])
                if n > 0 { adds.append(("rule.tools", 25 * n)) }
            case .clocks:
                if nb.count == 0 || (clockNeighbor1 && nb.count <= 1) { mults.append(("rule.clockCalm", 200)) }
            case .art:
                if r == 2 { mults.append(("rule.artWall", 200)) }
                if nbCount([.kitsch]) > 0, !kitschSafe { mults.append(("rule.artKitsch", 50)) }
            case .kitsch:
                let n = nbCount([.kitsch])
                if n > 0 { adds.append(("rule.kitsch", 50 * n)) }
            case .books:
                let others = bookCount - 1
                if others > 0 { adds.append(("rule.books", bookPct * others)) }
            }

            for (id, e) in fx {
                switch e.kind {
                case "tagPct":
                    if e.tag == it.tag { adds.append((id, e.pct ?? 0)) }
                case "frontRowPct":
                    if r == 0 { adds.append((id, e.pct ?? 0)) }
                case "tagMult":
                    if e.tag == it.tag { mults.append((id, e.pct ?? 100)) }
                case "rarityMult":
                    if e.rarity == it.rarity { mults.append((id, e.pct ?? 100)) }
                default:
                    break
                }
            }

            var addSum = 0
            for (src, a) in adds {
                addSum += a
                chain.append(ChainStep(kind: .bonus, source: src, amount: a, valueAfter: b * (100 + addSum) / 100))
            }
            var v = b * (100 + addSum) / 100
            for (src, m) in mults {
                v = v * m / 100
                chain.append(ChainStep(kind: .mult, source: src, amount: m, valueAfter: v))
            }
            values[i] = max(v, 1)
            chains[i] = chain
        }

        // Schritt 4: lowestBoost je Kuriosität in Slot-Reihenfolge.
        for (id, e) in fx where e.kind == "lowestBoost" {
            var low: Int?
            for i in occupied where low == nil || values[i] < values[low!] { low = i }
            guard let l = low else { break }
            let pct = e.pct ?? 0
            values[l] = values[l] * (100 + pct) / 100
            chains[l].append(ChainStep(kind: .boost, source: id, amount: pct, valueAfter: values[l]))
        }

        return occupied.map { i in
            var chain = chains[i]
            chain.append(ChainStep(kind: .final, source: "final", amount: values[i], valueAfter: values[i]))
            return CellScore(cell: i, uid: board[i]!.uid, value: values[i], chain: chain)
        }
    }
}
