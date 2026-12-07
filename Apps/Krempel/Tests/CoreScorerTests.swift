import XCTest
import KrempelCore

final class CoreScorerTests: XCTestCase {
    private func v(_ cells: [Int: (String, Condition)], act: Int = 1, curios: [String] = []) -> [Int: Int] {
        CoreFixture.values(cells, act: act, curios: curios)
    }

    // MARK: Tag-Regeln

    func testVinylRowOfThreeDoubles() {
        let r = v([0: ("vinyl.single", .good), 1: ("vinyl.single", .good), 2: ("vinyl.single", .good),
                   4: ("vinyl.single", .good)])
        XCTAssertEqual(r, [0: 10, 1: 10, 2: 10, 4: 5])
    }

    func testVinylPairNeedsSleeves() {
        let cells: [Int: (String, Condition)] = [4: ("vinyl.single", .good), 5: ("vinyl.single", .good)]
        XCTAssertEqual(v(cells), [4: 5, 5: 5])
        XCTAssertEqual(v(cells, curios: ["sleeves"]), [4: 7, 5: 7])
    }

    func testPorcelainNeighbors() {
        XCTAssertEqual(v([4: ("porcelain.cup", .good), 5: ("porcelain.cup", .good)]), [4: 6, 5: 6])
    }

    func testToysFrontRow() {
        XCTAssertEqual(v([0: ("toys.marbles", .good)]), [0: 8])
        XCTAssertEqual(v([4: ("toys.marbles", .good)]), [4: 4])
    }

    func testToolsCountToolsAndClocks() {
        let r = v([0: ("tools.screwdriver", .good), 4: ("tools.hammer", .good), 5: ("clocks.alarmclock", .good)])
        XCTAssertEqual(r, [0: 5, 4: 7, 5: 6])
    }

    func testClockCalm() {
        XCTAssertEqual(v([5: ("clocks.alarmclock", .good)]), [5: 12])
        let pair: [Int: (String, Condition)] = [5: ("clocks.alarmclock", .good), 6: ("books.paperback", .good)]
        XCTAssertEqual(v(pair), [5: 6, 6: 3])
        XCTAssertEqual(v(pair, curios: ["cuckoo"]), [5: 12, 6: 3])
    }

    func testArtWallAndKitschPenalty() {
        XCTAssertEqual(v([8: ("art.sketch", .good)]), [8: 12])
        XCTAssertEqual(v([4: ("art.sketch", .good)]), [4: 6])
        let withGnome: [Int: (String, Condition)] = [8: ("art.sketch", .good), 9: ("kitsch.gnome", .good)]
        XCTAssertEqual(v(withGnome), [8: 6, 9: 5])
        XCTAssertEqual(v(withGnome, curios: ["pricetag"]), [8: 12, 9: 5])
    }

    func testKitschNeighbors() {
        XCTAssertEqual(v([0: ("kitsch.gnome", .good), 1: ("kitsch.snowglobe", .good)]), [0: 7, 1: 6])
    }

    func testBooksCountOthers() {
        let books: [Int: (String, Condition)] = [0: ("books.paperback", .good), 2: ("books.cookbook", .good),
                                                 10: ("books.paperback", .good)]
        XCTAssertEqual(v(books), [0: 3, 2: 6, 10: 3])
        XCTAssertEqual(v(books, curios: ["readinglamp"]), [0: 4, 2: 7, 10: 4])
        XCTAssertEqual(v([2: ("books.cookbook", .good)]), [2: 5])
    }

    // MARK: Zustand und Akt

    func testConditionAndCurios() {
        XCTAssertEqual(v([4: ("vinyl.jazz", .chipped)]), [4: 7])
        XCTAssertEqual(v([4: ("vinyl.jazz", .chipped)], curios: ["duster"]), [4: 13])
        XCTAssertEqual(v([4: ("vinyl.jazz", .mint)]), [4: 19])
        XCTAssertEqual(v([4: ("vinyl.jazz", .mint)], curios: ["wax"]), [4: 26])
        let c = CoreFixture.catalog
        XCTAssertEqual(BoardScorer.cellBase(item: c.item("vinyl.jazz"), condition: .mint, act: 1, curios: ["wax"], catalog: c), 26)
    }

    func testActScaling() {
        XCTAssertEqual(v([4: ("vinyl.jazz", .good)], act: 2), [4: 26])
        XCTAssertEqual(v([4: ("vinyl.jazz", .good)], act: 3), [4: 52])
        XCTAssertEqual(v([4: ("vinyl.jazz", .good)], act: 4), [4: 93])
        XCTAssertEqual(v([4: ("vinyl.jazz", .good)], act: 5), [4: 168])
    }

    // MARK: Kuriositäten

    func testTagPctCurios() {
        XCTAssertEqual(v([4: ("vinyl.single", .good)], curios: ["turntable"]), [4: 7])
        XCTAssertEqual(v([4: ("porcelain.cup", .good)], curios: ["cabinet"]), [4: 5])
        XCTAssertEqual(v([4: ("kitsch.gnome", .good)], curios: ["shopcat"]), [4: 8])
        XCTAssertEqual(v([4: ("tools.hammer", .good)], curios: ["solderiron"]), [4: 8])
        XCTAssertEqual(v([4: ("art.sketch", .good)], curios: ["giltframe"]), [4: 9])
        XCTAssertEqual(v([4: ("toys.marbles", .good)], curios: ["toytrain"]), [4: 6])
    }

    func testFrontRowLoupeAppraisal() {
        XCTAssertEqual(v([0: ("toys.marbles", .good)], curios: ["chalkboard"]), [0: 9])
        XCTAssertEqual(v([5: ("clocks.alarmclock", .good)], curios: ["loupe"]), [5: 24])
        XCTAssertEqual(v([4: ("vinyl.firstpress", .good)], curios: ["appraisal"]), [4: 45])
        XCTAssertEqual(v([4: ("vinyl.jazz", .good)], curios: ["appraisal"]), [4: 13])
    }

    func testBargainBinBoostsLowest() {
        let cells: [Int: (String, Condition)] = [4: ("vinyl.firstpress", .good), 6: ("books.paperback", .good)]
        XCTAssertEqual(v(cells), [4: 30, 6: 3])
        XCTAssertEqual(v(cells, curios: ["bargainbin"]), [4: 30, 6: 6])
        // Gleichstand: kleinster Index.
        let tie: [Int: (String, Condition)] = [4: ("vinyl.single", .good), 6: ("vinyl.single", .good)]
        XCTAssertEqual(v(tie, curios: ["bargainbin"]), [4: 10, 6: 5])
    }

    func testIrrelevantCuriosDoNotChangeValues() {
        let cells: [Int: (String, Condition)] = [0: ("vinyl.single", .good), 5: ("clocks.alarmclock", .chipped)]
        XCTAssertEqual(v(cells), v(cells, curios: ["umbrella", "regular", "bell", "tin", "hagglebook"]))
    }

    // MARK: Zahlenkette

    func testChainSteps() {
        let c = CoreFixture.catalog
        let board = CoreFixture.board([0: ("vinyl.single", .good), 1: ("vinyl.single", .good), 2: ("vinyl.single", .good)])
        let scores = BoardScorer.score(board: board, act: 2, curios: ["turntable"], catalog: c)
        XCTAssertEqual(scores.map { $0.cell }, [0, 1, 2])
        let chain = scores[0].chain
        XCTAssertEqual(chain.map { $0.kind }, [.base, .act, .condition, .bonus, .mult, .final])
        XCTAssertEqual(chain.map { $0.valueAfter }, [5, 10, 10, 15, 30, 30])
        XCTAssertEqual(chain[3].source, "turntable")
        XCTAssertEqual(chain[4].source, "rule.vinylRow")
        XCTAssertEqual(chain[4].amount, 200)
        XCTAssertEqual(scores[0].value, 30)
        XCTAssertEqual(scores[0].uid, 1)
    }

    func testChainShowsBoostAndNoActAtActOne() {
        let c = CoreFixture.catalog
        let board = CoreFixture.board([6: ("books.paperback", .good), 4: ("vinyl.firstpress", .good)])
        let s = BoardScorer.score(board: board, act: 1, curios: ["bargainbin"], catalog: c)
        let low = s.first { $0.cell == 6 }!
        XCTAssertEqual(low.chain.map { $0.kind }, [.base, .condition, .boost, .final])
        XCTAssertEqual(low.chain.last?.valueAfter, 6)
    }

    func testEmptyBoard() {
        let c = CoreFixture.catalog
        XCTAssertTrue(BoardScorer.score(board: Array(repeating: nil, count: 12), act: 1, curios: [], catalog: c).isEmpty)
    }
}
