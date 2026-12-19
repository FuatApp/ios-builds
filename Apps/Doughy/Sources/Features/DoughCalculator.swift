import Foundation

/// Bäcker-Prozente. Konvention: Alle Prozente beziehen sich aufs GESAMT-Mehl (inkl.
/// Mehlanteil des Starters). Der Starter selbst wird mit 100 % Hydration angenommen
/// (halb Mehl, halb Wasser) und korrekt herausgerechnet. Rundung auf ganze Gramm.
enum DoughCalculator {

    struct Recipe: Equatable {
        /// Zuzugebendes Mehl in g (ohne den Mehlanteil des Starters).
        var flourG: Int
        /// Zuzugebendes Wasser in g (ohne den Wasseranteil des Starters).
        var waterG: Int
        /// Starter in g (100 % Hydration).
        var starterG: Int
        /// Salz in g.
        var saltG: Int
        /// Gesamt-Teigmenge in g (Summe der ungerundeten Anteile, gerundet).
        var totalG: Int
    }

    /// Vorwärts: Ziel-Teigmenge → Zutaten.
    /// - Parameters:
    ///   - targetDoughG: Ziel-Teigmenge in Gramm (> 0).
    ///   - hydrationPercent: Gesamt-Hydration in % (z. B. 75).
    ///   - starterPercent: Starter-Anteil in % vom Gesamt-Mehl (z. B. 20).
    ///   - saltPercent: Salz in % vom Gesamt-Mehl (Default 2).
    static func recipe(targetDoughG: Double,
                       hydrationPercent: Double,
                       starterPercent: Double,
                       saltPercent: Double = 2) -> Recipe? {
        guard targetDoughG > 0, hydrationPercent > 0, starterPercent >= 0, saltPercent >= 0
        else { return nil }
        let h = hydrationPercent / 100
        let p = starterPercent / 100
        let s = saltPercent / 100

        // Gesamt: F·(1 + h + s) = Ziel  →  F = Ziel / (1 + h + s)
        let totalFlour = targetDoughG / (1 + h + s)
        return build(totalFlour: totalFlour, h: h, p: p, s: s)
    }

    /// Umkehr: „Ich habe X g Starter übrig" → Rezept, das genau diesen Starter verbraucht.
    static func recipeUsingStarter(starterG: Double,
                                   hydrationPercent: Double,
                                   starterPercent: Double,
                                   saltPercent: Double = 2) -> Recipe? {
        guard starterG > 0, hydrationPercent > 0, starterPercent > 0, saltPercent >= 0
        else { return nil }
        let h = hydrationPercent / 100
        let p = starterPercent / 100
        let s = saltPercent / 100

        // S = p·F  →  F = S / p
        let totalFlour = starterG / p
        return build(totalFlour: totalFlour, h: h, p: p, s: s)
    }

    private static func build(totalFlour: Double, h: Double, p: Double, s: Double) -> Recipe? {
        let starter = p * totalFlour                    // 100 % Hydration: je halb Mehl/Wasser
        let addedFlour = totalFlour - starter / 2
        let addedWater = h * totalFlour - starter / 2
        let salt = s * totalFlour
        // Starter-Anteil so hoch, dass mehr Wasser/Mehl im Starter steckt als im Teig
        // erlaubt ist → kein sinnvolles Rezept.
        guard addedFlour >= 0, addedWater >= 0 else { return nil }
        let total = addedFlour + addedWater + starter + salt
        // Wasser trägt den Rundungs-Rest: Bäcker addieren die Zeilen nach —
        // die Komponenten müssen EXAKT die Gesamtsumme ergeben.
        let flourR = Int(addedFlour.rounded())
        let starterR = Int(starter.rounded())
        let saltR = Int(salt.rounded())
        let totalR = Int(total.rounded())
        let waterR = totalR - flourR - starterR - saltR
        guard waterR >= 0 else { return nil }
        return Recipe(flourG: flourR,
                      waterG: waterR,
                      starterG: starterR,
                      saltG: saltR,
                      totalG: totalR)
    }

    // MARK: - Presets (Pro: „Advanced dough calculator presets")

    struct Preset: Identifiable, Equatable {
        let id: String
        /// Localizable-Key des Namens.
        let nameKey: String
        let hydrationPercent: Double
        let starterPercent: Double
        let saltPercent: Double
    }

    /// Bewährte Standard-Profile — Auswahl ist Pro, der Rechner selbst bleibt frei (3.1.1).
    static let presets: [Preset] = [
        Preset(id: "country", nameKey: "calc.preset.country",
               hydrationPercent: 75, starterPercent: 20, saltPercent: 2),
        Preset(id: "baguette", nameKey: "calc.preset.baguette",
               hydrationPercent: 68, starterPercent: 15, saltPercent: 2),
        Preset(id: "ciabatta", nameKey: "calc.preset.ciabatta",
               hydrationPercent: 82, starterPercent: 18, saltPercent: 2.2),
        Preset(id: "wholegrain", nameKey: "calc.preset.wholegrain",
               hydrationPercent: 80, starterPercent: 25, saltPercent: 2),
        Preset(id: "rye", nameKey: "calc.preset.rye",
               hydrationPercent: 85, starterPercent: 30, saltPercent: 2)
    ]
}
