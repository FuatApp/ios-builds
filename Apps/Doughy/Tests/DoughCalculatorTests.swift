import Testing
import Foundation
@testable import Doughy

/// Bekannte Bäcker-Prozent-Beispiele nachgerechnet: Der Starter hat 100 % Hydration
/// (halb Mehl, halb Wasser) und wird korrekt herausgerechnet. Rundung auf ganze Gramm.
struct DoughCalculatorTests {

    // MARK: - Vorwärts (Ziel-Teigmenge)

    @Test func classicCountryLoaf() throws {
        // 1000 g Teig, 75 % Hydration, 20 % Starter, 2 % Salz:
        // F = 1000 / 1.77 = 564.97 → Starter 113 g, Mehl 508 g, Salz 11 g;
        // Wasser trägt den Rundungs-Rest: 1000 − 508 − 113 − 11 = 368 g (Summen-Garantie).
        let recipe = try #require(DoughCalculator.recipe(targetDoughG: 1_000,
                                                         hydrationPercent: 75,
                                                         starterPercent: 20,
                                                         saltPercent: 2))
        #expect(recipe.starterG == 113)
        #expect(recipe.flourG == 508)
        #expect(recipe.waterG == 368)
        #expect(recipe.saltG == 11)
        // Ungerundete Summe = Ziel; die gerundeten Teile weichen max. ±2 g ab.
        #expect(recipe.totalG == 1_000)
        #expect(recipe.flourG + recipe.waterG + recipe.starterG + recipe.saltG == recipe.totalG)
    }

    @Test func hydrationIsRespected() throws {
        // Gesamt-Wasser (zugegeben + Starter-Hälfte) / Gesamt-Mehl ≈ Hydration.
        let recipe = try #require(DoughCalculator.recipe(targetDoughG: 900,
                                                         hydrationPercent: 80,
                                                         starterPercent: 25,
                                                         saltPercent: 2))
        let totalFlour = Double(recipe.flourG) + Double(recipe.starterG) / 2
        let totalWater = Double(recipe.waterG) + Double(recipe.starterG) / 2
        #expect(abs(totalWater / totalFlour - 0.80) < 0.01)
    }

    @Test func roundingProducesWholeGrams() throws {
        // 500 g, 70 %, 10 %, 2 % — krumme Zwischenwerte, saubere Endwerte.
        let recipe = try #require(DoughCalculator.recipe(targetDoughG: 500,
                                                         hydrationPercent: 70,
                                                         starterPercent: 10,
                                                         saltPercent: 2))
        #expect(recipe.flourG == 276)
        #expect(recipe.waterG == 189)
        #expect(recipe.starterG == 29)
        #expect(recipe.saltG == 6)
        #expect(recipe.totalG == 500)
    }

    @Test func zeroSaltWorks() throws {
        let recipe = try #require(DoughCalculator.recipe(targetDoughG: 850,
                                                         hydrationPercent: 75,
                                                         starterPercent: 20,
                                                         saltPercent: 0))
        #expect(recipe.saltG == 0)
        #expect(recipe.totalG > 0)
    }

    @Test func invalidInputsReturnNil() {
        #expect(DoughCalculator.recipe(targetDoughG: 0, hydrationPercent: 75,
                                       starterPercent: 20) == nil)
        #expect(DoughCalculator.recipe(targetDoughG: 1_000, hydrationPercent: 0,
                                       starterPercent: 20) == nil)
        #expect(DoughCalculator.recipe(targetDoughG: 1_000, hydrationPercent: 75,
                                       starterPercent: -5) == nil)
    }

    @Test func starterShareLargerThanWaterBudgetIsRejected() {
        // 120 % Starter bei 50 % Hydration: Der Starter brächte mehr Wasser mit,
        // als der Teig insgesamt haben darf → kein sinnvolles Rezept.
        #expect(DoughCalculator.recipe(targetDoughG: 1_000, hydrationPercent: 50,
                                       starterPercent: 120) == nil)
    }

    // MARK: - Umkehr („ich habe X g Starter übrig")

    @Test func leftoverStarterBuildsMatchingRecipe() throws {
        // 100 g Starter bei 20 % Anteil → 500 g Gesamt-Mehl:
        // Mehl 450 g, Wasser 325 g (375 − 50), Salz 10 g, gesamt 885 g.
        let recipe = try #require(DoughCalculator.recipeUsingStarter(starterG: 100,
                                                                     hydrationPercent: 75,
                                                                     starterPercent: 20,
                                                                     saltPercent: 2))
        #expect(recipe.starterG == 100)
        #expect(recipe.flourG == 450)
        #expect(recipe.waterG == 325)
        #expect(recipe.saltG == 10)
        #expect(recipe.totalG == 885)
    }

    @Test func forwardAndReverseAgree() throws {
        // Vorwärts rechnen, dann mit dem Starter-Ergebnis rückwärts — gleiche Zutaten.
        let forward = try #require(DoughCalculator.recipe(targetDoughG: 1_000,
                                                          hydrationPercent: 75,
                                                          starterPercent: 20,
                                                          saltPercent: 2))
        let reverse = try #require(DoughCalculator.recipeUsingStarter(
            starterG: Double(forward.starterG),
            hydrationPercent: 75, starterPercent: 20, saltPercent: 2))
        // Rundung des Starters (±0,5 g) verschiebt die Anteile um max. ±3 g.
        #expect(abs(reverse.flourG - forward.flourG) <= 3)
        #expect(abs(reverse.waterG - forward.waterG) <= 3)
        #expect(abs(reverse.saltG - forward.saltG) <= 1)
    }

    @Test func reverseInvalidInputsReturnNil() {
        #expect(DoughCalculator.recipeUsingStarter(starterG: 0, hydrationPercent: 75,
                                                   starterPercent: 20) == nil)
        #expect(DoughCalculator.recipeUsingStarter(starterG: 100, hydrationPercent: 75,
                                                   starterPercent: 0) == nil)
    }

    // MARK: - Presets

    @Test func presetsAreSaneAndUnique() {
        #expect(DoughCalculator.presets.count == 5)
        #expect(Set(DoughCalculator.presets.map(\.id)).count == 5)
        for preset in DoughCalculator.presets {
            #expect(preset.hydrationPercent >= 50 && preset.hydrationPercent <= 100)
            #expect(preset.starterPercent > 0 && preset.starterPercent <= 50)
            #expect(preset.saltPercent >= 0 && preset.saltPercent <= 4)
            // Jedes Preset muss ein gültiges Rezept liefern.
            #expect(DoughCalculator.recipe(targetDoughG: 1_000,
                                           hydrationPercent: preset.hydrationPercent,
                                           starterPercent: preset.starterPercent,
                                           saltPercent: preset.saltPercent) != nil)
        }
    }
}
