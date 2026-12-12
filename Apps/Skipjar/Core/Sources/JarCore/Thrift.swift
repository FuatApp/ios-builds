import Foundation

/// Die eigenen Angaben, aus denen die Ersparnis geschätzt wird. Alles Schätzwerte des Nutzers.
public struct Habits: Codable, Equatable, Sendable {
    /// Gramm Zucker an einem üblichen Tag
    public var sugarGrams: Double
    /// Geld für Süßes/Softdrinks an einem üblichen Tag
    public var sugarSpend: Double
    /// Drinks in einer üblichen Woche
    public var drinksPerWeek: Double
    /// Preis je Drink
    public var drinkPrice: Double
    /// Stunden am Handy (Feeds, Kurzvideos) an einem üblichen Tag
    public var screenHours: Double
    /// Geld je Tag für eigene Runden (Vice.custom)
    public var customSpend: Double

    public init(sugarGrams: Double = 60, sugarSpend: Double = 1.5, drinksPerWeek: Double = 7, drinkPrice: Double = 4.5,
                screenHours: Double = 3, customSpend: Double = 2) {
        self.sugarGrams = sugarGrams
        self.sugarSpend = sugarSpend
        self.drinksPerWeek = drinksPerWeek
        self.drinkPrice = drinkPrice
        self.screenHours = screenHours
        self.customSpend = customSpend
    }

    /// Begrenzt unsinnige Eingaben (negativ, Tippfehler mit Nullen).
    public var clamped: Habits {
        Habits(sugarGrams: min(max(sugarGrams, 0), 500), sugarSpend: min(max(sugarSpend, 0), 100),
               drinksPerWeek: min(max(drinksPerWeek, 0), 100), drinkPrice: min(max(drinkPrice, 0), 100),
               screenHours: min(max(screenHours, 0), 18), customSpend: min(max(customSpend, 0), 200))
    }
}

/// Geschätzte Bilanz einer Anzahl geschaffter Tage.
public struct Tally: Equatable, Sendable {
    public var sugarGrams: Double = 0
    public var drinks: Double = 0
    public var hours: Double = 0
    public var money: Double = 0

    public init(sugarGrams: Double = 0, drinks: Double = 0, hours: Double = 0, money: Double = 0) {
        self.sugarGrams = sugarGrams
        self.drinks = drinks
        self.hours = hours
        self.money = money
    }
}

public enum Thrift {
    public static func tally(_ vice: Vice, days: Int, habits raw: Habits) -> Tally {
        let habits = raw.clamped
        let n = Double(max(0, days))
        var out = Tally()
        switch vice {
        case .sugar:
            out.sugarGrams = n * habits.sugarGrams
            out.money = n * habits.sugarSpend
        case .alcohol:
            out.drinks = n * habits.drinksPerWeek / 7
            out.money = out.drinks * habits.drinkPrice
        case .scrolling:
            out.hours = n * habits.screenHours
        case .custom:
            out.money = n * habits.customSpend
        }
        return out
    }

    /// Geschätzte Ersparnis der ganzen Runde, wenn jeder Tag geschafft wird (für die Pro-Seite).
    public static func fullRound(_ pledge: Pledge, habits: Habits) -> Tally {
        tally(pledge.vice, days: pledge.length, habits: habits)
    }

    /// Anteil eines Preises an der Ersparnis in ganzen Prozent, nil ohne Ersparnis.
    public static func share(of price: Double, in saving: Double) -> Int? {
        guard saving >= 1, price > 0 else { return nil }
        return Int((price / saving * 100).rounded(.up))
    }
}
