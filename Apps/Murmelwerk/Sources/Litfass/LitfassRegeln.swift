import Foundation

// Litfaß heißt in Murmelwerk alles, was die Gratisversion an Werbung zeigt. Diese Datei hält nur
// die Regeln: keine SwiftUI, kein Werbe-SDK, keine Systemabfrage. Alles hier ist ein reiner Wert und
// wird in Tests/LitfassTests.swift Fall für Fall durchgespielt.
//
//   Streifen (Banner 320×50)    nur auf dem Eingang und der Weltkarte.
//   Pause (Vollbild)            nur nach einem gelösten Level, frühestens beim 3. seit der letzten
//                               Pause und nie innerhalb von 3 Minuten danach.
//   Tipp (Belohnungsvideo)      nur, wenn der Spieler selbst um einen Hinweis bittet.
//   Vorab                       eine Karte mit einem einzigen Knopf „Weiter“, danach fragt iOS.
//   Zuschnitt auf Interessen    nur, wenn iOS die Tracking-Erlaubnis als erteilt meldet.
//   Murmelwerk Pro              nie Werbung, das SDK wird gar nicht erst gestartet.

/// Antwort von iOS auf die Tracking-Frage, in Murmelwerks Worten.
enum Spurfreigabe: Equatable {
    case offen
    case erlaubt
    case abgelehnt
    case eingeschraenkt
}

/// In welchem Zustand das Werbe-SDK gerade ist.
enum Motorlage: Equatable {
    case ruht
    case startet
    case laeuft
    case gescheitert
}

/// Zugangsdaten für LevelPlay aus der Info.plist. Fehlt etwas Wesentliches, gibt es keine Werbung.
struct Litfasskonzession: Equatable {
    var appSchluessel: String
    var streifenEinheit: String?
    var pausenEinheit: String?
    var tippEinheit: String?

    /// Liest `MurmelReklame` („levelplay“ oder „off“) samt Schlüssel und Einheiten.
    static func lesen(aus eintraege: [String: Any]?) -> Litfasskonzession? {
        guard let eintraege else { return nil }
        let anbieter = echterEintrag(eintraege["MurmelReklame"])?.lowercased()
        guard anbieter == "levelplay", let schluessel = echterEintrag(eintraege["MurmelReklameSchluessel"]) else {
            return nil
        }
        return Litfasskonzession(appSchluessel: schluessel,
                                 streifenEinheit: echterEintrag(eintraege["MurmelReklameStreifen"]),
                                 pausenEinheit: echterEintrag(eintraege["MurmelReklamePause"]),
                                 tippEinheit: echterEintrag(eintraege["MurmelReklameTipp"]))
    }

    /// Ein Eintrag zählt nur, wenn er Text ist, nicht leer, keine offene Build-Variable `$(…)`
    /// und kein vergessener Platzhalter.
    static func echterEintrag(_ wert: Any?) -> String? {
        let bereinigt = (wert as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let vergessen = ["PLATZHALTER", "PLACEHOLDER", "TODO", "CHANGEME", "XXXX"]
        let untauglich = bereinigt.isEmpty || bereinigt.hasPrefix("$(")
            || vergessen.contains { bereinigt.localizedCaseInsensitiveContains($0) }
        return untauglich ? nil : bereinigt
    }
}

/// Startargumente, die die Werbung abschalten: Probe (UI-Tests), Schaubild (Store-Screenshots)
/// und jeder Lauf unter XCTest.
struct Litfassschalter: Equatable {
    var stumm = false

    static func aus(argumente: [String], umgebung: [String: String]) -> Litfassschalter {
        let sperrend: Set<String> = ["-murmelProbe", "-murmelSchaubild"]
        let unterTest = umgebung["XCTestConfigurationFilePath"] != nil
        return Litfassschalter(stumm: unterTest || argumente.contains(where: sperrend.contains))
    }
}

/// Gesamtlage der Werbung als reiner Wert. Jede Entscheidung ist eine berechnete Eigenschaft.
struct Reklamelage: Equatable {
    let schalter: Litfassschalter
    /// Info.plist enthält eine gültige LevelPlay-Konzession.
    let konzessioniert: Bool
    /// Ein SDK ist eingebunden (nur der Release-Build mit levelplay.yml).
    let motorEingebaut: Bool
    /// StoreKit hat mindestens einmal geantwortet.
    var kaufGeprueft = false
    var pro = false
    var hinweisGelesen = false
    var freigabe = Spurfreigabe.offen
    var motor = Motorlage.ruht

    /// Werbung kommt überhaupt in Frage: geprüfte Gratisversion, Konzession, SDK, kein Testlauf.
    var werbungAktiv: Bool {
        kaufGeprueft && !pro && !schalter.stumm && konzessioniert && motorEingebaut
    }

    /// Die Vorab-Karte steht noch aus.
    var brauchtHinweis: Bool { werbungAktiv && !hinweisGelesen }

    /// Jetzt darf das SDK gestartet werden.
    var startFaellig: Bool { werbungAktiv && hinweisGelesen && motor == .ruht }

    /// iOS soll nach „Weiter“ fragen, aber nur, solange noch nie gefragt wurde.
    var systemFrageFaellig: Bool { werbungAktiv && hinweisGelesen && freigabe == .offen }

    /// Anzeigen dürfen auf Interessen zugeschnitten sein.
    var persoenlich: Bool { freigabe == .erlaubt }

    var streifenSichtbar: Bool { werbungAktiv && hinweisGelesen && motor == .laeuft }

    /// Platzhalter in Streifenhöhe, solange das SDK noch hochfährt (verhindert Springen).
    var streifenUnterwegs: Bool { werbungAktiv && hinweisGelesen && motor == .startet }

    /// Abschnitt in den Einstellungen.
    var schrankSichtbar: Bool { werbungAktiv }

    var vollbildErlaubt: Bool { werbungAktiv && motor == .laeuft }
}

/// Takt der Pausen nach gelösten Leveln; übersteht Neustarts (eine Property-List im Speicher).
struct Pausentakt: Codable, Equatable {
    var geloestSeitPause = 0
    var letztePause: Date?

    static let levelAbstand = 3
    static let ruhezeit: TimeInterval = 180
    static let ablageSchluessel = "murmelwerk.litfass.pausentakt"

    mutating func levelGezaehlt() { geloestSeitPause += 1 }

    /// Fällig erst nach genug gelösten Leveln und genug Ruhe seit der letzten Pause.
    func faellig(um zeitpunkt: Date) -> Bool {
        guard geloestSeitPause >= Self.levelAbstand else { return false }
        guard let letztePause else { return true }
        return zeitpunkt.timeIntervalSince(letztePause) >= Self.ruhezeit
    }

    mutating func pauseGelaufen(um zeitpunkt: Date) {
        geloestSeitPause = 0
        letztePause = zeitpunkt
    }

    static func laden(_ speicher: UserDefaults) -> Pausentakt {
        guard let daten = speicher.data(forKey: ablageSchluessel) else { return Pausentakt() }
        return (try? PropertyListDecoder().decode(Pausentakt.self, from: daten)) ?? Pausentakt()
    }

    func sichern(_ speicher: UserDefaults) {
        guard let daten = try? PropertyListEncoder().encode(self) else { return }
        speicher.set(daten, forKey: Self.ablageSchluessel)
    }
}
