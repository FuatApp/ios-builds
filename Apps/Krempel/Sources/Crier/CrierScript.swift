import Foundation

// Der Marktschreier: so heißt in Krempel alles, was mit Werbung der Gratisversion zu tun hat.
// Hier steht nur sein Drehbuch, ohne SDK und ohne SwiftUI. Ein Zustand (`CrierState`) nimmt
// Ereignisse auf (`absorb`) und sagt daraus ab, was zu tun ist. Prüfung: Tests/AppCrierTests.swift.
//
// Was der Schreier darf:
//   Aushang (Banner)        Startbildschirm und Sammelbuch, sonst nirgends.
//   Pause (Vollbild)        nur nach dem Lauf, frühestens im 2. Lauf seit der letzten, 3 min Ruhe.
//   Clip (Belohnungsvideo)  nur auf Wunsch beim Kisten-Nachfüllen, einmal pro Markttag.
//   Vor dem ersten Aushang  ein Zettel mit genau einem Knopf („Weiter“), dann die iOS-Abfrage;
//                           eine eigene Ja/Nein-Frage gibt es nicht (Guideline 5.1.1(iv)).
//   Zuschnitt auf Personen  nur, wenn iOS „erlaubt“ meldet.

/// iOS-Erlaubnis für Tracking, in Krempels eigenen Worten.
enum AttGrant: String, CaseIterable, Equatable {
    case unasked, allowed, refused, locked

    /// Schlüssel der Statuszeile in den Einstellungen.
    var rowKey: String { "crier.att.\(rawValue)" }
}

/// Bildschirme des Spiels aus Sicht des Schreiers.
enum CrierVenue: CaseIterable, Equatable {
    case lobby, traders, crates, unboxing, stall, fair, dusk, closing, album, checkout, backroom

    /// Hängt hier ein Aushang?
    var postsBill: Bool { [.lobby, .album].contains(self) }

    /// Darf hier eine Pause laufen?
    var allowsBreak: Bool { self == .closing }
}

/// Marktlizenz aus der Info.plist (Schlüssel `KrempelStall…`). Ohne gültige Lizenz schweigt der Schreier.
struct StallLicence: Equatable {
    var appKey: String
    var billUnit: String
    var breakUnit: String?
    var clipUnit: String?

    private static let dummyWords: Set<String> = ["PLATZHALTER", "PLACEHOLDER", "TODO", "XXX", "CHANGEME"]

    /// Nur Anbieter „levelplay“ mit App-Key und Banner-Einheit ergibt eine Lizenz.
    static func parse(_ plist: [String: Any]?) -> StallLicence? {
        guard let plist,
              filled(plist["KrempelStall"])?.caseInsensitiveCompare("levelplay") == .orderedSame,
              let key = filled(plist["KrempelStallAppKey"]),
              let bill = filled(plist["KrempelStallBannerUnit"]) else { return nil }
        return StallLicence(appKey: key, billUnit: bill,
                            breakUnit: filled(plist["KrempelStallInterstitialUnit"]),
                            clipUnit: filled(plist["KrempelStallRewardedUnit"]))
    }

    /// Ein echter Eintrag: kein leerer Text, keine offene Build-Variable, kein Füllwort.
    static func filled(_ raw: Any?) -> String? {
        guard let raw = raw as? String else { return nil }
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.isEmpty || value.hasPrefix("$(") { return nil }
        let loud = value.uppercased()
        for word in dummyWords where loud.contains(word) { return nil }
        return value
    }
}

/// Wie die App gestartet wurde. In Test- und Screenshot-Läufen bleibt das SDK immer aus.
/// `-krempelBillMock` hängt im UI-Test einen Probe-Aushang auf (ohne SDK),
/// `-krempelProPreview` spielt im UI-Test die Pro-Version.
struct CrierFlags: Equatable {
    var scripted = false
    var mockBill = false
    var actsPro = false

    static func read(arguments: [String], environment: [String: String]) -> CrierFlags {
        let has = Set(arguments)
        var flags = CrierFlags()
        flags.scripted = has.contains("-krempelUITest") || has.contains("-krempelScreenshots")
            || environment.keys.contains("XCTestConfigurationFilePath")
        flags.mockBill = flags.scripted && has.contains("-krempelBillMock") && !has.contains("-krempelScreenshots")
        flags.actsPro = flags.scripted && has.contains("-krempelProPreview")
        return flags
    }
}

/// Was am Aushang-Platz zu sehen ist.
enum CrierBoard: Equatable {
    case none
    case notice
    case blank
    case bill
    case mockBill
}

/// Lage des Werbe-SDKs.
enum CrierEngine: Equatable {
    case idle, booting, running, broken
}

enum CrierEvent: Equatable {
    /// StoreKit hat beim Start geantwortet.
    case verdict(pro: Bool)
    /// Pro kam später dazu oder fiel weg (Kauf, Wiederherstellen).
    case tierFlip(pro: Bool)
    /// „Weiter“ auf dem Zettel.
    case noticeConfirmed
    case grant(AttGrant)
    case engine(CrierEngine)
}

/// Gesamtlage des Schreiers. Reiner Wert, jede Entscheidung ist eine berechnete Eigenschaft.
struct CrierState: Equatable {
    let flags: CrierFlags
    /// Gültige Marktlizenz in der Info.plist.
    let licensed: Bool
    /// Ein SDK ist eingebunden (Release-Build ohne Testlauf).
    let engineLinked: Bool
    var verdictIn = false
    var pro = false
    var noticeConfirmed = false
    var grant: AttGrant = .unasked
    var engine: CrierEngine = .idle

    mutating func absorb(_ event: CrierEvent) {
        switch event {
        case .verdict(let pro):
            verdictIn = true
            self.pro = pro
        case .tierFlip(let pro):
            self.pro = pro
        case .noticeConfirmed:
            noticeConfirmed = true
        case .grant(let fresh):
            grant = fresh
        case .engine(let lane):
            engine = lane
        }
    }

    var paying: Bool { pro || flags.actsPro }

    /// Ob der Schreier überhaupt auftritt (Platz am Aushang, Abschnitt in den Einstellungen).
    var onStage: Bool {
        guard verdictIn, !paying else { return false }
        return flags.mockBill || (licensed && engineLinked && !flags.scripted)
    }

    var board: CrierBoard {
        if !onStage { return .none }
        if !noticeConfirmed { return .notice }
        if flags.mockBill { return .mockBill }
        switch engine {
        case .running: return .bill
        case .broken: return .none
        case .idle, .booting: return .blank
        }
    }

    /// Zeit, das SDK zu starten: geprüfter Gratisnutzer, Lizenz, Zettel bestätigt, kein Testlauf.
    var wantsBoot: Bool {
        verdictIn && !paying && licensed && engineLinked && !flags.scripted && noticeConfirmed && engine == .idle
    }

    /// Nach „Weiter“ fragt iOS, solange noch nie gefragt wurde (nie in Tests, nie für Pro).
    var wantsAttPrompt: Bool {
        grant == .unasked && !flags.scripted && !paying && licensed
    }

    /// Zugeschnittene Anzeigen allein bei iOS-Erlaubnis.
    var personal: Bool { grant == .allowed }
}

/// Takt der Pausen, über Neustarts hinweg gespeichert (ein JSON-Eintrag).
struct BreakTally: Codable, Equatable {
    var runsSince = 0
    var lastBreak: Date?

    static let minRuns = 2
    static let cooldown: TimeInterval = 3 * 60
    static let vaultKey = "krempel.crier.tally"

    /// Pause fällig? Nur am Laufende, nach genug Läufen und genug Ruhe.
    func due(at venue: CrierVenue, now: Date) -> Bool {
        guard venue.allowsBreak, runsSince >= Self.minRuns else { return false }
        return lastBreak.map { now.timeIntervalSince($0) >= Self.cooldown } ?? true
    }

    mutating func tick() { runsSince += 1 }

    mutating func stamp(_ moment: Date) {
        runsSince = 0
        lastBreak = moment
    }

    static func load(from defaults: UserDefaults) -> BreakTally {
        guard let blob = defaults.data(forKey: vaultKey),
              let tally = try? JSONDecoder().decode(BreakTally.self, from: blob) else { return BreakTally() }
        return tally
    }

    func store(in defaults: UserDefaults) {
        if let blob = try? JSONEncoder().encode(self) { defaults.set(blob, forKey: Self.vaultKey) }
    }
}

/// Was der Knopf „Kisten nachfüllen“ gerade kann.
enum RestockDeal: Equatable {
    /// Kein Knopf: nicht im Einkauf, heute schon genutzt oder kein Clip geladen.
    case closed
    /// Pro: einmal pro Markttag ohne Werbung.
    case gratis
    /// Gratisversion: nach einem freiwilligen Clip.
    case forClip

    static func resolve(pro: Bool, shopping: Bool, used: Bool, clipLoaded: Bool) -> RestockDeal {
        if !shopping || used { return .closed }
        if pro { return .gratis }
        return clipLoaded ? .forClip : .closed
    }
}
