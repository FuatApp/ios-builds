import Foundation

public enum CatalogError: Error, Sendable, CustomStringConvertible {
    case missingResource(String)
    case invalid(String)

    public var description: String {
        switch self {
        case .missingResource(let name): return "KrempelCore: Ressource fehlt: \(name)"
        case .invalid(let why): return "KrempelCore: Katalog ungültig: \(why)"
        }
    }
}

private struct CatalogFile: Codable {
    let tags: [TagDef]
    let items: [ItemDef]
    let curios: [CurioDef]
    let crates: [CrateDef]
    let customers: [CustomerDef]
    let merchants: [MerchantDef]
    let weathers: [WeatherDef]
    let upgrades: [UpgradeDef]
}

/// Unveränderlicher Spielinhalt (catalog.json) plus Zahlen (balance.json). Reihenfolgen = Dateireihenfolge.
public struct Catalog: Sendable {
    public static let shared: Catalog = {
        do {
            guard let c = Bundle.module.url(forResource: "catalog", withExtension: "json") else {
                throw CatalogError.missingResource("catalog.json")
            }
            guard let b = Bundle.module.url(forResource: "balance", withExtension: "json") else {
                throw CatalogError.missingResource("balance.json")
            }
            return try Catalog(catalogJSON: Data(contentsOf: c), balanceJSON: Data(contentsOf: b))
        } catch {
            fatalError("KrempelCore: Katalog defekt: \(error)")
        }
    }()

    public let tags: [TagDef]
    public let items: [ItemDef]
    public let curios: [CurioDef]
    public let crates: [CrateDef]
    public let customers: [CustomerDef]
    public let merchants: [MerchantDef]
    public let weathers: [WeatherDef]
    public let upgrades: [UpgradeDef]
    public let balance: Balance

    private let itemIndex: [String: Int]
    private let curioIndex: [String: Int]
    private let crateIndex: [String: Int]
    private let customerIndex: [String: Int]
    private let merchantIndex: [String: Int]
    private let weatherIndex: [String: Int]

    public init(catalogJSON: Data, balanceJSON: Data) throws {
        let dec = JSONDecoder()
        let file = try dec.decode(CatalogFile.self, from: catalogJSON)
        let bal = try dec.decode(Balance.self, from: balanceJSON)

        func index<T>(_ list: [T], _ id: (T) -> String, _ what: String) throws -> [String: Int] {
            var out: [String: Int] = [:]
            for (i, e) in list.enumerated() {
                let key = id(e)
                if out[key] != nil { throw CatalogError.invalid("doppelte \(what)-ID \(key)") }
                out[key] = i
            }
            return out
        }

        itemIndex = try index(file.items, { $0.id }, "Item")
        curioIndex = try index(file.curios, { $0.id }, "Kuriosität")
        crateIndex = try index(file.crates, { $0.id }, "Kiste")
        customerIndex = try index(file.customers, { $0.id }, "Kundschaft")
        merchantIndex = try index(file.merchants, { $0.id }, "Händler")
        weatherIndex = try index(file.weathers, { $0.id }, "Wetter")

        guard !file.tags.isEmpty, !file.items.isEmpty, !file.crates.isEmpty,
              !file.customers.isEmpty, !file.weathers.isEmpty, !file.merchants.isEmpty else {
            throw CatalogError.invalid("leere Liste")
        }
        for m in file.merchants {
            if let s = m.startCurio, curioIndex[s] == nil {
                throw CatalogError.invalid("Händler \(m.id): unbekannte Start-Kuriosität \(s)")
            }
        }
        for t in file.tags where !file.items.contains(where: { $0.tag == t.id && $0.free }) {
            throw CatalogError.invalid("Tag \(t.id.rawValue) ohne Gratis-Gegenstand")
        }
        if bal.rentBase.isEmpty || bal.valueActPct.isEmpty || bal.budgetActPct.isEmpty
            || bal.cratePriceActPct.isEmpty || bal.curioPriceActPct.isEmpty {
            throw CatalogError.invalid("leere Aktskala")
        }

        tags = file.tags
        items = file.items
        curios = file.curios
        crates = file.crates
        customers = file.customers
        merchants = file.merchants
        weathers = file.weathers
        upgrades = file.upgrades
        balance = bal
    }

    public func item(_ id: String) -> ItemDef {
        guard let i = itemIndex[id] else { fatalError("KrempelCore: unbekanntes Item \(id)") }
        return items[i]
    }

    public func curio(_ id: String) -> CurioDef {
        guard let i = curioIndex[id] else { fatalError("KrempelCore: unbekannte Kuriosität \(id)") }
        return curios[i]
    }

    public func crate(_ id: String) -> CrateDef {
        guard let i = crateIndex[id] else { fatalError("KrempelCore: unbekannte Kiste \(id)") }
        return crates[i]
    }

    public func customer(_ id: String) -> CustomerDef {
        guard let i = customerIndex[id] else { fatalError("KrempelCore: unbekannte Kundschaft \(id)") }
        return customers[i]
    }

    public func merchant(_ id: String) -> MerchantDef {
        guard let i = merchantIndex[id] else { fatalError("KrempelCore: unbekannter Händler \(id)") }
        return merchants[i]
    }

    public func weather(_ id: String) -> WeatherDef {
        guard let i = weatherIndex[id] else { fatalError("KrempelCore: unbekanntes Wetter \(id)") }
        return weathers[i]
    }

    public func tagName(_ t: Tag, _ l: Lang) -> String {
        guard let d = tags.first(where: { $0.id == t }) else { return t.rawValue }
        return d.name(l)
    }

    // MARK: Zusätze (additiv)

    public func hasItem(_ id: String) -> Bool { itemIndex[id] != nil }
    public func hasCurio(_ id: String) -> Bool { curioIndex[id] != nil }

    /// Effekte der Kuriositäten in Slot-Reihenfolge.
    func effects(_ curioIds: [String]) -> [(id: String, effect: CurioEffect)] {
        curioIds.compactMap { id in
            guard let i = curioIndex[id] else { return nil }
            return (id, curios[i].effect)
        }
    }

    /// Pool-Gegenstände (§2) in Katalogreihenfolge.
    public func itemPool(pro: Bool) -> [ItemDef] { pro ? items : items.filter { $0.free } }
    /// Pool-Kuriositäten (§2) in Katalogreihenfolge.
    public func curioPool(pro: Bool) -> [CurioDef] { pro ? curios : curios.filter { $0.free } }
    /// Verfügbare Kisten im Akt (§2).
    public func cratePool(act: Int) -> [CrateDef] { crates.filter { $0.minAct <= act } }
}
