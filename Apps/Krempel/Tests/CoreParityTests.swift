import XCTest
import KrempelCore

/// Bitgleichheit Swift-Core ↔ Python-Simulator (RULES.md §10). Fixture: Tests/Fixtures/parity.json.
final class CoreParityTests: XCTestCase {
    private let c = Catalog.shared

    // MARK: Fixture-Format

    private struct Fixture: Decodable {
        let rng: [RNGCase]
        let boards: [BoardCase]
        let rents: [RentCase]
        let haggles: [HaggleCase]
        let runs: [RunCase]
    }

    /// UInt64 als Dezimalstring (oder Zahl).
    private struct U64: Decodable {
        let value: UInt64
        init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            if let s = try? c.decode(String.self), let v = UInt64(s) {
                value = v
            } else {
                value = try c.decode(UInt64.self)
            }
        }
    }

    private struct RNGCase: Decodable {
        let seed: U64
        let first: [U64]
    }

    private struct Cell: Decodable {
        let item: String
        let cond: Condition
    }

    private struct BoardCase: Decodable {
        let act: Int
        let curios: [String]
        let cells: [Cell?]
        let values: [Int?]
    }

    private struct RentCase: Decodable {
        let act: Int
        let difficulty: Int
        let curios: [String]
        let rent: Int
    }

    private struct HaggleCase: Decodable {
        let v: Int
        let budget: Int
        let customer: String
        let curios: [String]
        let offer: Int
        let walk: Int
    }

    private struct RunCase: Decodable {
        let seed: U64
        let merchant: String
        let difficulty: Int
        let pro: Bool
        let script: String
        let upgrades: [String]?
        let act: Int
        let day: Int
        let cash: Int
        let earned: Int
        let outcome: String?
    }

    private func loadFixture() throws -> Fixture {
        let bundle = Bundle(for: CoreParityTests.self)
        let found = bundle.url(forResource: "parity", withExtension: "json", subdirectory: "Fixtures")
            ?? bundle.url(forResource: "parity", withExtension: "json")
        guard let url = found else {
            XCTFail("parity.json fehlt im Test-Bundle (Apps/Krempel/Tests/Fixtures/parity.json, erzeugt von tools/krempel_sim.py --fixture)")
            throw CocoaError(.fileNoSuchFile)
        }
        return try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
    }

    // MARK: Tests

    func testFixtureIsNotEmpty() throws {
        let f = try loadFixture()
        XCTAssertFalse(f.rng.isEmpty)
        XCTAssertFalse(f.boards.isEmpty)
        XCTAssertFalse(f.rents.isEmpty)
        XCTAssertFalse(f.haggles.isEmpty)
        XCTAssertFalse(f.runs.isEmpty)
    }

    func testRNGParity() throws {
        for k in try loadFixture().rng {
            var r = SeededRNG(seed: k.seed.value)
            for (i, e) in k.first.enumerated() {
                XCTAssertEqual(r.next(), e.value, "seed \(k.seed.value) #\(i)")
            }
        }
    }

    func testBoardParity() throws {
        for (n, k) in try loadFixture().boards.enumerated() {
            XCTAssertEqual(k.cells.count, 12, "board \(n)")
            var board: [Owned?] = Array(repeating: nil, count: 12)
            for (i, cell) in k.cells.enumerated() where i < 12 {
                if let cell { board[i] = Owned(uid: i + 1, itemId: cell.item, condition: cell.cond) }
            }
            var got: [Int?] = Array(repeating: nil, count: 12)
            for s in BoardScorer.score(board: board, act: k.act, curios: k.curios, catalog: c) { got[s.cell] = s.value }
            XCTAssertEqual(got, k.values, "board \(n) act \(k.act) curios \(k.curios)")
        }
    }

    func testRentParity() throws {
        for k in try loadFixture().rents {
            XCTAssertEqual(Economy.rent(act: k.act, difficulty: k.difficulty, curios: k.curios, catalog: c), k.rent,
                           "act \(k.act) diff \(k.difficulty) curios \(k.curios)")
        }
    }

    func testHaggleParity() throws {
        for k in try loadFixture().haggles {
            let cu = c.customer(k.customer)
            XCTAssertEqual(HaggleModel.offer(value: k.v, budget: k.budget, customer: cu), k.offer, "\(k)")
            XCTAssertEqual(HaggleModel.walkChance(value: k.v, budget: k.budget, customer: cu, curios: k.curios, catalog: c),
                           k.walk, "\(k)")
        }
    }

    func testRunParity() throws {
        for k in try loadFixture().runs {
            XCTAssertEqual(k.script, "greedy")
            var run = RunState.new(merchant: k.merchant, difficulty: k.difficulty, seed: k.seed.value, daily: false,
                                   pro: k.pro, upgrades: k.upgrades ?? [], catalog: c)
            AutoPlayer.greedyRun(&run, catalog: c, stopAtSeasonWin: true, maxDays: 1000)
            let label = "seed \(k.seed.value) \(k.merchant) d\(k.difficulty) pro \(k.pro)"
            XCTAssertEqual(run.cash, k.cash, label)
            XCTAssertEqual(run.earned, k.earned, label)
            if k.outcome == "won" {
                // Core: Saison gewonnen und Endlos-Akt 4 begonnen; Simulator endet nach Akt 3.
                XCTAssertTrue(run.seasonWon, label)
                XCTAssertNil(run.outcome, label)
                XCTAssertTrue((k.act == 3 && k.day == 4) || (k.act == run.act && k.day == run.day),
                              "\(label): act/day \(k.act)/\(k.day) vs \(run.act)/\(run.day)")
            } else {
                XCTAssertEqual(run.outcome?.rawValue, k.outcome, label)
                XCTAssertEqual(run.act, k.act, label)
                XCTAssertEqual(run.day, k.day, label)
            }
        }
    }
}
