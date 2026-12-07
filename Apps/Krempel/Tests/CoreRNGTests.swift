import XCTest
import KrempelCore

final class CoreRNGTests: XCTestCase {
    func testSplitMix64ReferenceValues() {
        var a = SeededRNG(seed: 0)
        XCTAssertEqual(a.next(), 16_294_208_416_658_607_535)
        XCTAssertEqual(a.next(), 7_960_286_522_194_355_700)
        XCTAssertEqual(a.next(), 487_617_019_471_545_679)

        var b = SeededRNG(seed: 1)
        XCTAssertEqual(b.next(), 10_451_216_379_200_822_465)
        XCTAssertEqual(b.next(), 13_757_245_211_066_428_519)
        XCTAssertEqual(b.next(), 17_911_839_290_282_890_590)

        var d = SeededRNG(seed: 20_261_207)
        XCTAssertEqual(d.next(), 5_136_735_609_204_658_477)
    }

    func testStateIsCodableAndContinues() throws {
        var a = SeededRNG(seed: 99)
        _ = a.next()
        var b = try JSONDecoder().decode(SeededRNG.self, from: JSONEncoder().encode(a))
        XCTAssertEqual(a, b)
        XCTAssertEqual(a.next(), b.next())
    }

    func testBelowMatchesModulo() {
        var a = SeededRNG(seed: 5)
        var b = SeededRNG(seed: 5)
        for n in [1, 2, 7, 100, 1000] {
            XCTAssertEqual(a.below(n), Int(b.next() % UInt64(n)))
        }
        var r = SeededRNG(seed: 11)
        for _ in 0..<1000 {
            let v = r.d100()
            XCTAssertTrue((0..<100).contains(v))
        }
    }

    func testWeightedNeverPicksZeroWeight() {
        var r = SeededRNG(seed: 3)
        let odds = [Odds(key: Rarity.common, weight: 0), Odds(key: .uncommon, weight: 60), Odds(key: .rare, weight: 40)]
        for _ in 0..<2000 { XCTAssertNotEqual(r.weighted(odds), .common) }
    }

    func testWeightedWalksListInOrder() {
        // r = below(total); r -= weight bis r < 0.
        var probe = SeededRNG(seed: 77)
        var r = SeededRNG(seed: 77)
        for _ in 0..<200 {
            let roll = probe.below(100)
            let expected = roll < 30 ? 0 : (roll < 80 ? 1 : 2)
            XCTAssertEqual(r.weightedIndex([30, 50, 20]), expected)
        }
    }
}
