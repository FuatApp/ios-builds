import Foundation

/// Rechnet aus dem Fütterungs-Verhältnis (Starter:Mehl:Wasser) die Grammzahlen —
/// entweder aus der gewünschten Zielmenge nach dem Füttern oder aus dem
/// vorhandenen Starter-Rest. Pure Logik, testbar ohne UI.
enum FeedCalculator {
    struct Amounts: Equatable {
        /// Starter, der im Glas bleibt (Rest wird entnommen/verworfen).
        var keepStarter: Int
        var flour: Int
        var water: Int
        var total: Int { keepStarter + flour + water }
    }

    /// Zielmenge = Starter-Gewicht direkt nach dem Füttern (g).
    static func forTargetTotal(ratioStarter: Int, ratioFlour: Int, ratioWater: Int,
                               targetTotal: Int) -> Amounts? {
        let parts = ratioStarter + ratioFlour + ratioWater
        guard ratioStarter > 0, ratioFlour >= 0, ratioWater >= 0,
              parts > 0, targetTotal > 0 else { return nil }
        let unit = Double(targetTotal) / Double(parts)
        let keep = Int((unit * Double(ratioStarter)).rounded())
        let flour = Int((unit * Double(ratioFlour)).rounded())
        // Wasser als Rest, damit die Summe exakt die Zielmenge trifft.
        let water = targetTotal - keep - flour
        guard keep > 0, water >= 0 else { return nil }
        return Amounts(keepStarter: keep, flour: flour, water: water)
    }

    /// Umkehrung: so viel Starter ist da → passendes Mehl/Wasser für das Verhältnis.
    static func forAvailableStarter(ratioStarter: Int, ratioFlour: Int, ratioWater: Int,
                                    availableStarter: Int) -> Amounts? {
        guard ratioStarter > 0, availableStarter > 0 else { return nil }
        let unit = Double(availableStarter) / Double(ratioStarter)
        let flour = Int((unit * Double(ratioFlour)).rounded())
        let water = Int((unit * Double(ratioWater)).rounded())
        return Amounts(keepStarter: availableStarter, flour: flour, water: water)
    }
}
