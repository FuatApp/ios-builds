import Testing
@testable import Doughy

@Suite("FeedCalculator")
struct FeedCalculatorTests {

    @Test func targetTotalSplitsByRatio() {
        // 1:5:5 auf 220 g → 20/100/100.
        let result = FeedCalculator.forTargetTotal(ratioStarter: 1, ratioFlour: 5,
                                                   ratioWater: 5, targetTotal: 220)
        #expect(result == .init(keepStarter: 20, flour: 100, water: 100))
        #expect(result?.total == 220)
    }

    @Test func targetTotalRoundsAndStillSumsExactly() {
        // 1:2:2 auf 100 g → 20/40/40; 1:1:1 auf 100 → 33/33/34 (Wasser traegt den Rest).
        let even = FeedCalculator.forTargetTotal(ratioStarter: 1, ratioFlour: 2,
                                                 ratioWater: 2, targetTotal: 100)
        #expect(even == .init(keepStarter: 20, flour: 40, water: 40))
        let uneven = FeedCalculator.forTargetTotal(ratioStarter: 1, ratioFlour: 1,
                                                   ratioWater: 1, targetTotal: 100)
        #expect(uneven?.total == 100)
        #expect(uneven?.keepStarter == 33)
    }

    @Test func availableStarterScalesUp() {
        // 30 g Starter bei 1:5:5 → 150 g Mehl + 150 g Wasser, gesamt 330 g.
        let result = FeedCalculator.forAvailableStarter(ratioStarter: 1, ratioFlour: 5,
                                                        ratioWater: 5, availableStarter: 30)
        #expect(result == .init(keepStarter: 30, flour: 150, water: 150))
        #expect(result?.total == 330)
    }

    @Test func availableStarterWithMultiPartStarterRatio() {
        // 2:3:3 mit 50 g Starter → Einheit 25 → 75/75.
        let result = FeedCalculator.forAvailableStarter(ratioStarter: 2, ratioFlour: 3,
                                                        ratioWater: 3, availableStarter: 50)
        #expect(result == .init(keepStarter: 50, flour: 75, water: 75))
    }

    @Test func invalidInputsReturnNil() {
        #expect(FeedCalculator.forTargetTotal(ratioStarter: 0, ratioFlour: 5,
                                              ratioWater: 5, targetTotal: 200) == nil)
        #expect(FeedCalculator.forTargetTotal(ratioStarter: 1, ratioFlour: 5,
                                              ratioWater: 5, targetTotal: 0) == nil)
        #expect(FeedCalculator.forAvailableStarter(ratioStarter: 1, ratioFlour: 5,
                                                   ratioWater: 5, availableStarter: 0) == nil)
        // Zielmenge so klein, dass der Starter-Anteil auf 0 g runden wuerde.
        #expect(FeedCalculator.forTargetTotal(ratioStarter: 1, ratioFlour: 20,
                                              ratioWater: 20, targetTotal: 20) == nil)
    }
}
