import Foundation

// MARK: - Grundtypen (RULES.md §2, §4)

public enum Tag: String, Codable, CaseIterable, Sendable {
    case vinyl, porcelain, toys, tools, clocks, art, kitsch, books
}

public enum Rarity: String, Codable, CaseIterable, Sendable {
    case common, uncommon, rare
}

public enum Condition: String, Codable, CaseIterable, Sendable {
    case chipped, good, mint
}

/// Anzeigesprache. Die App wählt nach `Locale.current.language.languageCode == "de"`.
public enum Lang: Sendable {
    case de, en
}

@inline(__always)
func pickLang(_ l: Lang, _ de: String, _ en: String) -> String {
    l == .de ? de : en
}

// MARK: - Katalog-Definitionen

public struct ItemDef: Codable, Identifiable, Hashable, Sendable {
    public let id, de, en: String
    public let tag: Tag
    public let rarity: Rarity
    public let base: Int
    public let free: Bool

    public func name(_ l: Lang) -> String { pickLang(l, de, en) }
}

public struct CurioEffect: Codable, Hashable, Sendable {
    public let kind: String
    public let tag: Tag?
    public let rarity: Rarity?
    public let weather: String?
    public let pct: Int?
    public let delta: Int?
    public let amount: Int?
    public let points: Int?
    public let count: Int?
    public let cap: Int?
}

public struct CurioDef: Codable, Identifiable, Hashable, Sendable {
    public let id, de, en, descDE, descEN: String
    public let price: Int
    public let free: Bool
    public let effect: CurioEffect

    public func name(_ l: Lang) -> String { pickLang(l, de, en) }
    public func desc(_ l: Lang) -> String { pickLang(l, descDE, descEN) }
}

/// Quoten-Eintrag. JSON-Form: `[key, weight]`.
public struct Odds<K: Codable & Hashable & Sendable>: Codable, Hashable, Sendable {
    public let key: K
    public let weight: Int

    public init(key: K, weight: Int) {
        self.key = key
        self.weight = weight
    }

    public init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        key = try c.decode(K.self)
        weight = try c.decode(Int.self)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.unkeyedContainer()
        try c.encode(key)
        try c.encode(weight)
    }
}

public struct CrateDef: Codable, Identifiable, Hashable, Sendable {
    public let id, de, en: String
    public let price, count, minAct, weight: Int
    public let tagOdds: [Odds<Tag>]
    public let rarityOdds: [Odds<Rarity>]

    public func name(_ l: Lang) -> String { pickLang(l, de, en) }
}

public struct CustomerDef: Codable, Identifiable, Hashable, Sendable {
    public let id, de, en: String
    public let weight: Int
    public let wish: [Tag]
    public let budgetMin, budgetMax, offerPct, walkBase: Int

    public func name(_ l: Lang) -> String { pickLang(l, de, en) }
}

public struct MerchantDef: Codable, Identifiable, Hashable, Sendable {
    public let id, de, en: String
    public let free: Bool
    public let startCash: Int
    public let startCurio: String?
    public let perkDE, perkEN: String

    public func name(_ l: Lang) -> String { pickLang(l, de, en) }
    public func perk(_ l: Lang) -> String { pickLang(l, perkDE, perkEN) }
}

public struct WeatherDef: Codable, Identifiable, Hashable, Sendable {
    public let id, de, en: String
    public let weight, customersDelta, budgetPct: Int

    public func name(_ l: Lang) -> String { pickLang(l, de, en) }
}

public struct UpgradeDef: Codable, Identifiable, Hashable, Sendable {
    public let id, de, en: String
    public let stamps: Int
    public let descDE, descEN: String

    public func name(_ l: Lang) -> String { pickLang(l, de, en) }
    public func desc(_ l: Lang) -> String { pickLang(l, descDE, descEN) }
}

public struct TagDef: Codable, Hashable, Sendable {
    public let id: Tag
    public let de, en: String

    public func name(_ l: Lang) -> String { pickLang(l, de, en) }
}

/// Alle Zahlen aus `balance.json` (gleiche Feldnamen).
public struct Balance: Codable, Hashable, Sendable {
    public let startCashDefault: Int
    public let acts: Int
    public let daysPerAct: Int
    public let rentBase: [Int]
    public let rentEndlessPct: Int
    public let difficultyRentStepPct: Int
    public let valueActPct: [Int]
    public let valueEndlessPct: Int
    public let budgetActPct: [Int]
    public let budgetEndlessPct: Int
    public let cratePriceActPct: [Int]
    public let cratePriceEndlessPct: Int
    public let customersBase: Int
    public let customersMin: Int
    public let conditionPct: [String: Int]
    public let conditionOdds: [Odds<Condition>]
    public let offersPerDay: Int
    public let auctionRarityOdds: [Odds<Rarity>]
    public let rivalLowPct: Int
    public let rivalHighPct: Int
    public let curioShopSize: Int
    public let curioSlots: Int
    public let curioPriceActPct: [Int]
    public let curioPriceEndlessPct: Int
    public let walkMin: Int
    public let walkMax: Int

    /// Zustandsfaktor in Prozent (chipped/good/mint).
    public func conditionPct(_ c: Condition) -> Int { conditionPct[c.rawValue] ?? 100 }
}

// MARK: - Spielstand-Bausteine

public struct Owned: Codable, Identifiable, Hashable, Sendable {
    public let uid: Int
    public let itemId: String
    public let condition: Condition
    public var id: Int { uid }

    public init(uid: Int, itemId: String, condition: Condition) {
        self.uid = uid
        self.itemId = itemId
        self.condition = condition
    }
}

public enum ChainKind: String, Codable, Sendable {
    case base, act, condition, bonus, mult, boost, `final`
}

/// Ein Glied der Zahlenkette (UI).
public struct ChainStep: Codable, Hashable, Sendable {
    public let kind: ChainKind
    /// Regel-ID ("rule.vinylRow" …), Kuriositäten-ID, Zustand (rawValue), Item-ID (base), "act" bzw. "final".
    public let source: String
    /// Prozent (bonus/mult/boost/act/condition) bzw. Wert (base/final).
    public let amount: Int
    public let valueAfter: Int

    public init(kind: ChainKind, source: String, amount: Int, valueAfter: Int) {
        self.kind = kind
        self.source = source
        self.amount = amount
        self.valueAfter = valueAfter
    }
}

public struct CellScore: Hashable, Sendable {
    public let cell: Int
    public let uid: Int
    public let value: Int
    public let chain: [ChainStep]
}

public enum Phase: String, Codable, Sendable {
    case shopping, arranging, market, evening, ended
}

/// `won` wird vom Core nicht gesetzt: Akt 3 bezahlt → `RunState.seasonWon`, der Lauf geht im Endlosmodus weiter
/// und endet mit `evicted`/`abandoned`. (Der Simulator beendet nach Akt 3 mit `won`.)
public enum Outcome: String, Codable, Sendable {
    case paywall, evicted, won, abandoned
}

public struct CrateOffer: Codable, Hashable, Sendable {
    public let crateId: String
    public let price: Int
    public var bought: Bool

    public init(crateId: String, price: Int, bought: Bool) {
        self.crateId = crateId
        self.price = price
        self.bought = bought
    }
}

public struct AuctionLot: Codable, Hashable, Sendable {
    public let itemId: String
    public let condition: Condition
    public let value: Int
    public let low: Int
    public let high: Int
    public var closed: Bool
    public var won: Bool?
}

public struct Visit: Codable, Hashable, Sendable {
    public let index: Int
    public let customerId: String
    public let wish: Tag?
    public let budget: Int

    public init(index: Int, customerId: String, wish: Tag?, budget: Int) {
        self.index = index
        self.customerId = customerId
        self.wish = wish
        self.budget = budget
    }
}

public struct VisitQuote: Hashable, Sendable {
    public let visit: Visit
    public let cell: Int?
    public let uid: Int?
    public let value: Int
    public let offer: Int
    public let ask: Int
    public let walk: Int
    public let paysFull: Bool
}

public enum Response: String, Codable, Sendable {
    case accept, insist, decline
}

public struct SaleResult: Hashable, Sendable {
    public let visit: Visit
    public let sold: Bool
    public let uid: Int?
    /// Was in die Kasse ging (Erlös + saleFlat). 0 ohne Verkauf.
    public let revenue: Int
    public let walkedAway: Bool
}

/// Bester Verkauf eines Laufs (additiv, 1.1): „Schatz des Tages“ auf der Ergebniskarte.
public struct BestSale: Codable, Hashable, Sendable {
    public let itemId: String
    public let condition: Condition
    /// Was in die Kasse ging (Erlös + saleFlat).
    public let revenue: Int
    public let act: Int
    public let day: Int

    public init(itemId: String, condition: Condition, revenue: Int, act: Int, day: Int) {
        self.itemId = itemId
        self.condition = condition
        self.revenue = revenue
        self.act = act
        self.day = day
    }
}

public struct DaySummary: Codable, Hashable, Sendable {
    public var revenue: Int
    public var sold: Int
    public var walked: Int
    /// Besuche ohne Kauf (kein passendes Stück, abgelehnt, verfallen).
    public var missed: Int
    public var spent: Int

    public init(revenue: Int = 0, sold: Int = 0, walked: Int = 0, missed: Int = 0, spent: Int = 0) {
        self.revenue = revenue
        self.sold = sold
        self.walked = walked
        self.missed = missed
        self.spent = spent
    }
}
