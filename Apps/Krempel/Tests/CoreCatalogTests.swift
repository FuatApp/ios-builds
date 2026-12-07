import XCTest
import KrempelCore

final class CoreCatalogTests: XCTestCase {
    private let c = Catalog.shared

    func testCounts() {
        XCTAssertEqual(c.items.count, 72)
        XCTAssertEqual(c.curios.count, 30)
        XCTAssertEqual(c.crates.count, 6)
        XCTAssertEqual(c.customers.count, 8)
        XCTAssertEqual(c.merchants.count, 3)
        XCTAssertEqual(c.weathers.count, 4)
        XCTAssertEqual(c.tags.count, 8)
        XCTAssertEqual(c.upgrades.count, 3)
    }

    func testFreeCounts() {
        XCTAssertEqual(c.items.filter { $0.free }.count, 30)
        XCTAssertEqual(c.curios.filter { $0.free }.count, 10)
        XCTAssertEqual(c.itemPool(pro: false).count, 30)
        XCTAssertEqual(c.itemPool(pro: true).count, 72)
        XCTAssertEqual(c.curioPool(pro: false).count, 10)
        XCTAssertTrue(c.merchant("hilde").free)
    }

    func testEveryTagHasNineItemsAndFreeItems() {
        for t in Tag.allCases {
            XCTAssertEqual(c.items.filter { $0.tag == t }.count, 9, "\(t)")
            XCTAssertFalse(c.items.filter { $0.tag == t && $0.free }.isEmpty, "\(t)")
        }
        XCTAssertEqual(c.tags.map { $0.id }, Tag.allCases)
    }

    func testCrateOddsSumTo100() {
        for crate in c.crates {
            XCTAssertEqual(crate.tagOdds.reduce(0) { $0 + $1.weight }, 100, crate.id)
            XCTAssertEqual(crate.rarityOdds.reduce(0) { $0 + $1.weight }, 100, crate.id)
            XCTAssertGreaterThan(crate.weight, 0)
        }
        XCTAssertEqual(c.cratePool(act: 1).map { $0.id }, ["cellar", "attic", "estate"])
        XCTAssertEqual(c.cratePool(act: 3).count, 6)
    }

    func testConditionAndAuctionOddsSumTo100() {
        XCTAssertEqual(c.balance.conditionOdds.reduce(0) { $0 + $1.weight }, 100)
        XCTAssertEqual(c.balance.auctionRarityOdds.reduce(0) { $0 + $1.weight }, 100)
        XCTAssertEqual(c.balance.conditionOdds.map { $0.key }, [.chipped, .good, .mint])
        XCTAssertEqual(c.balance.conditionPct(.chipped), 60)
        XCTAssertEqual(c.balance.conditionPct(.good), 100)
        XCTAssertEqual(c.balance.conditionPct(.mint), 150)
    }

    func testWeatherWeightsPositive() {
        for w in c.weathers { XCTAssertGreaterThan(w.weight, 0, w.id) }
        XCTAssertEqual(c.weathers.reduce(0) { $0 + $1.weight }, 100)
    }

    func testCustomerWeightsPositive() {
        for cu in c.customers {
            XCTAssertGreaterThan(cu.weight, 0)
            XCTAssertLessThanOrEqual(cu.budgetMin, cu.budgetMax)
        }
    }

    func testOddsJSONRoundTrip() throws {
        let json = Data(#"[["vinyl",70],["kitsch",30]]"#.utf8)
        let odds = try JSONDecoder().decode([Odds<Tag>].self, from: json)
        XCTAssertEqual(odds, [Odds(key: .vinyl, weight: 70), Odds(key: .kitsch, weight: 30)])
        let back = try JSONDecoder().decode([Odds<Tag>].self, from: JSONEncoder().encode(odds))
        XCTAssertEqual(back, odds)
    }

    func testLookupsAndNames() {
        XCTAssertEqual(c.item("vinyl.single").base, 5)
        XCTAssertEqual(c.item("vinyl.single").name(.de), "Schlager-Single")
        XCTAssertEqual(c.item("vinyl.single").name(.en), "Pop Single")
        XCTAssertEqual(c.curio("loupe").effect.kind, "tagMult")
        XCTAssertEqual(c.crate("estate").price, 24)
        XCTAssertEqual(c.customer("student").offerPct, 70)
        XCTAssertEqual(c.merchant("kalle").startCurio, "turntable")
        XCTAssertNil(c.merchant("hilde").startCurio)
        XCTAssertEqual(c.weather("frost").budgetPct, 80)
        XCTAssertEqual(c.tagName(.books, .de), "Bücher")
        XCTAssertEqual(c.tagName(.books, .en), "Books")
        for cu in c.curios { XCTAssertFalse(cu.desc(.de).isEmpty); XCTAssertFalse(cu.desc(.en).isEmpty) }
    }

    func testInvalidCatalogThrows() {
        XCTAssertThrowsError(try Catalog(catalogJSON: Data("{}".utf8), balanceJSON: Data("{}".utf8)))
    }
}
