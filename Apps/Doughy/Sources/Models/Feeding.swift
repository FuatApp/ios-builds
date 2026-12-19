import Foundation
import SwiftData

/// Eine Fütterung des Starters. Verhältnis Starter:Mehl:Wasser als Ints (Default 1:5:5).
@Model
final class Feeding {
    @Attribute(.unique) var id: UUID
    var date: Date
    /// Verhältnis-Anteile (z. B. 1:5:5). Reine Doku — keine Grammzahlen nötig.
    var ratioStarter: Int
    var ratioFlour: Int
    var ratioWater: Int
    /// `FlourKind`-RawValue der Fütterung.
    var flourKindRaw: String
    var note: String?
    /// „Hat sich verdoppelt" — beobachteter Trieb nach der letzten Fütterung.
    var riseObserved: Bool
    var starter: Starter?

    init(id: UUID = UUID(),
         date: Date = .now,
         ratioStarter: Int = 1,
         ratioFlour: Int = 5,
         ratioWater: Int = 5,
         flourKind: FlourKind = .rye,
         note: String? = nil,
         riseObserved: Bool = false,
         starter: Starter? = nil) {
        self.id = id
        self.date = date
        self.ratioStarter = ratioStarter
        self.ratioFlour = ratioFlour
        self.ratioWater = ratioWater
        self.flourKindRaw = flourKind.rawValue
        self.note = note
        self.riseObserved = riseObserved
        self.starter = starter
    }

    var flourKind: FlourKind {
        get { FlourKind(rawValue: flourKindRaw) ?? .other }
        set { flourKindRaw = newValue.rawValue }
    }

    /// „1:5:5" für Listen und Cards.
    var ratioText: String { "\(ratioStarter):\(ratioFlour):\(ratioWater)" }
}
