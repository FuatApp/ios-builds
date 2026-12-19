import Foundation
import SwiftData

/// Mehlsorte des Starters bzw. einer Fütterung — rein beschreibend.
enum FlourKind: String, Codable, CaseIterable {
    case rye        // Roggen
    case wheat      // Weizen
    case spelt      // Dinkel
    case wholegrain // Vollkorn
    case other

    /// Lokalisierungs-Key als fertiger String (Konvention: LocalizedStringKey nie
    /// per Literal-Interpolation bauen).
    var localizedKey: String {
        switch self {
        case .rye: return "flour.rye"
        case .wheat: return "flour.wheat"
        case .spelt: return "flour.spelt"
        case .wholegrain: return "flour.wholegrain"
        case .other: return "flour.other"
        }
    }
}

/// Glas-Optik (reine Kosmetik). `classic` ist frei, der Rest ist Pro („Jar outfits").
enum JarStyle: String, Codable, CaseIterable {
    case classic   // Metalldeckel
    case cloth     // Tuch + Gummiband
    case modern    // Bügelglas-Look

    var isPro: Bool { self != .classic }

    var localizedKey: String {
        switch self {
        case .classic: return "jarStyle.classic"
        case .cloth: return "jarStyle.cloth"
        case .modern: return "jarStyle.modern"
        }
    }
}

/// Accessoire auf/an dem Glas (reine Kosmetik). `none` ist frei, der Rest ist Pro.
enum Accessory: String, Codable, CaseIterable {
    case none
    case partyHat
    case bowTie
    case glasses
    case chefHat

    var isPro: Bool { self != .none }

    var localizedKey: String {
        switch self {
        case .none: return "accessory.none"
        case .partyHat: return "accessory.partyHat"
        case .bowTie: return "accessory.bowTie"
        case .glasses: return "accessory.glasses"
        case .chefHat: return "accessory.chefHat"
        }
    }
}

/// Ein Sauerteig-Starter — das Lebewesen der App. `createdAt` ist zugleich sein Geburtstag
/// (rückdatierbar: „er lebt schon 3 Jahre").
@Model
final class Starter {
    @Attribute(.unique) var id: UUID
    /// Name des Starters („Herbert") — Pflichtfeld in der UI.
    var name: String
    /// Geburtstag! Jahrestage werden gefeiert (Mood `.birthday`, Milestones, Share-Card).
    var createdAt: Date
    /// `FlourKind`-RawValue.
    var flourKindRaw: String
    /// `StarterLocation`-RawValue (counter/fridge) — bestimmt Intervall-Default + Schlaf-Optik.
    var locationRaw: String
    /// Fütterungs-Intervall in Stunden (Default 24 counter / 168 fridge, editierbar).
    var feedIntervalHours: Int
    /// Zeitpunkt der letzten Fütterung — Basis für Mood, Countdown und Erinnerungen.
    var lastFedAt: Date
    /// `JarStyle`-RawValue (Kosmetik).
    var jarStyleRaw: String
    /// `Accessory`-RawValue (Kosmetik, teils Pro).
    var accessoryRaw: String
    /// Freitext-Notizen.
    var notes: String?
    /// Archiviert = aus dem Home-Wechsler ausgeblendet, zählt nicht gegen das Free-Limit.
    var isArchived: Bool
    /// Vom Nutzer gewähltes Intervall je Ort (nil = Ort-Default). Überlebt Ortswechsel.
    var customCounterInterval: Int?
    var customFridgeInterval: Int?

    @Relationship(deleteRule: .cascade, inverse: \Feeding.starter)
    var feedings: [Feeding] = []
    // .nullify: Das Back-Protokoll ist eigene Erinnerung — es überlebt den Starter.
    @Relationship(deleteRule: .nullify, inverse: \Bake.starter)
    var bakes: [Bake] = []

    init(id: UUID = UUID(),
         name: String,
         createdAt: Date = .now,
         flourKind: FlourKind = .rye,
         location: StarterLocation = .counter,
         feedIntervalHours: Int? = nil,
         lastFedAt: Date = .now,
         jarStyle: JarStyle = .classic,
         accessory: Accessory = .none,
         notes: String? = nil,
         isArchived: Bool = false) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.flourKindRaw = flourKind.rawValue
        self.locationRaw = location.rawValue
        self.feedIntervalHours = feedIntervalHours ?? StarterLocation.defaultIntervalHours(for: location)
        self.lastFedAt = lastFedAt
        self.jarStyleRaw = jarStyle.rawValue
        self.accessoryRaw = accessory.rawValue
        self.notes = notes
        self.isArchived = isArchived
    }

    var flourKind: FlourKind {
        get { FlourKind(rawValue: flourKindRaw) ?? .other }
        set { flourKindRaw = newValue.rawValue }
    }

    var location: StarterLocation {
        get { StarterLocation(rawValue: locationRaw) ?? .counter }
        set { locationRaw = newValue.rawValue }
    }

    var jarStyle: JarStyle {
        get { JarStyle(rawValue: jarStyleRaw) ?? .classic }
        set { jarStyleRaw = newValue.rawValue }
    }

    var accessory: Accessory {
        get { Accessory(rawValue: accessoryRaw) ?? .none }
        set { accessoryRaw = newValue.rawValue }
    }

    /// Bevorzugtes Intervall für einen Ort: Nutzer-Wahl, sonst Ort-Default.
    func preferredIntervalHours(for location: StarterLocation) -> Int {
        switch location {
        case .counter: return customCounterInterval ?? StarterLocation.defaultIntervalHours(for: .counter)
        case .fridge: return customFridgeInterval ?? StarterLocation.defaultIntervalHours(for: .fridge)
        }
    }

    /// Nutzer-Wahl setzen (und aktives Intervall nachziehen, wenn der Ort gerade aktiv ist).
    func setCustomInterval(_ hours: Int, for location: StarterLocation) {
        switch location {
        case .counter: customCounterInterval = hours
        case .fridge: customFridgeInterval = hours
        }
        if self.location == location { feedIntervalHours = hours }
    }

    /// Aktuelle Stimmung — ehrlich aus dem echten Fütterungszustand abgeleitet.
    func mood(now: Date = .now, calendar: Calendar = .current) -> StarterMood.Mood {
        StarterMood.mood(lastFedAt: lastFedAt, intervalHours: feedIntervalHours,
                         location: location, birthday: createdAt, now: now, calendar: calendar)
    }

    func healthPercent(now: Date = .now) -> Int {
        StarterMood.healthPercent(lastFedAt: lastFedAt, intervalHours: feedIntervalHours, now: now)
    }

    var nextFeedDate: Date {
        StarterMood.nextFeedDate(lastFedAt: lastFedAt, intervalHours: feedIntervalHours)
    }
}
