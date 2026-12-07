import Foundation
import XCTest
import KrempelCore

/// Gemeinsame Helfer für die KrempelCore-Tests.
enum CoreFixture {
    /// Eingefrorener Stand von Katalog und Zahlen (Fixtures/frozen-*.json, Stand vor der Balancing-Abstimmung).
    /// Die handgerechneten Erwartungswerte der Regel-Tests hängen daran und bleiben so gültig, wenn der
    /// Simulator balance.json/catalog.json neu abstimmt. Die Live-Zahlen prüft CoreParityTests (Catalog.shared).
    static let catalog: Catalog = {
        final class Marker {}
        let bundle = Bundle(for: Marker.self)
        func load(_ name: String) -> Data {
            guard let url = bundle.url(forResource: name, withExtension: "json", subdirectory: "Fixtures")
                ?? bundle.url(forResource: name, withExtension: "json"),
                let data = try? Data(contentsOf: url) else {
                fatalError("Test-Fixture \(name).json fehlt im Test-Bundle")
            }
            return data
        }
        do {
            return try Catalog(catalogJSON: load("frozen-catalog"), balanceJSON: load("frozen-balance"))
        } catch {
            fatalError("Eingefrorener Katalog defekt: \(error)")
        }
    }()

    /// Stand aus `[Feld: (itemId, Zustand)]`; uid = Feld + 1.
    static func board(_ cells: [Int: (String, Condition)]) -> [Owned?] {
        var b: [Owned?] = Array(repeating: nil, count: 12)
        for (i, e) in cells { b[i] = Owned(uid: i + 1, itemId: e.0, condition: e.1) }
        return b
    }

    /// Werte je Feld (nil = leer).
    static func values(_ cells: [Int: (String, Condition)], act: Int = 1, curios: [String] = []) -> [Int: Int] {
        let scores = BoardScorer.score(board: board(cells), act: act, curios: curios, catalog: catalog)
        var out: [Int: Int] = [:]
        for s in scores { out[s.cell] = s.value }
        return out
    }

    /// Spielt greedy bis zum Abend von Tag 4 des laufenden Akts (Markt ohne Verkäufe an Tag 4).
    static func toDayFourEvening(_ run: inout RunState) {
        let c = catalog
        while !run.isDayFour && run.outcome == nil {
            AutoPlayer.greedyDay(&run, catalog: c)
        }
        guard run.outcome == nil else { return }
        run.finishShopping()
        run.openMarket(catalog: c)
        while run.currentQuote(catalog: c) != nil { _ = run.respond(.decline, catalog: c) }
        run.closeMarket(catalog: c)
    }

    static func tempDirectory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("krempel-tests-\(UUID().uuidString)", isDirectory: true)
    }
}
