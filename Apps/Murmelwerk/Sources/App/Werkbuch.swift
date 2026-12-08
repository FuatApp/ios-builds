import Foundation
import MurmelCore

/// Startschalter für Automation (UI-Tests, Screenshots). Im normalen Start alle aus.
struct Anlaufzettel {
    /// Frischer Spielstand, stumm, ohne Werbe-SDK.
    let probe: Bool
    /// Screenshot-Lauf: vorbereitete Szene.
    let szene: String?
    let sprache: String?

    static let jetzt: Anlaufzettel = {
        let args = ProcessInfo.processInfo.arguments
        func wert(_ name: String) -> String? {
            guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
            return args[i + 1]
        }
        let schaubild = args.contains("-murmelSchaubild")
        return Anlaufzettel(probe: args.contains("-murmelProbe") || schaubild,
                            szene: wert("-murmelSzene"), sprache: nil)
    }()
}

/// Ein Teil auf dem Werktisch samt Herkunft im Vorrat.
struct Werkstueck: Codable, Hashable {
    var vorrat: Int
    var teil: Setzling
}

/// Spielstand: Sterne je Level, angefangene Bauten, das Freie Bauen. Lokal als JSON, kein Konto.
@MainActor
final class Werkbuch: ObservableObject {
    struct Seite: Codable {
        var sterne: [String: Int] = [:]
        var bauten: [String: [Werkstueck]] = [:]
        var wiese: [Setzling] = []
        var zuletzt: String?
        var geloesteSeitStart = 0
    }

    @Published private(set) var seite: Seite
    private let datei: URL?

    init(fluechtig: Bool) {
        if fluechtig {
            datei = nil
            seite = Seite()
            return
        }
        let ordner = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        try? FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        let ziel = ordner.appendingPathComponent("murmelwerk-werkbuch.json")
        datei = ziel
        if let daten = try? Data(contentsOf: ziel), let gelesen = try? JSONDecoder().decode(Seite.self, from: daten) {
            seite = gelesen
        } else {
            seite = Seite()
        }
    }

    private func sichern() {
        guard let datei, let daten = try? JSONEncoder().encode(seite) else { return }
        try? daten.write(to: datei, options: .atomic)
    }

    func sterne(_ id: String) -> Int { seite.sterne[id] ?? 0 }

    func sterneInWelt(_ welt: Int) -> Int {
        Levelregal.welt(welt).reduce(0) { $0 + sterne($1.id) }
    }

    /// Bestes Ergebnis merken; liefert true, wenn das Level vorher ungelöst war.
    @discardableResult
    func eintragen(_ id: String, sterne neu: Int) -> Bool {
        let alt = sterne(id)
        if neu > alt { seite.sterne[id] = neu }
        seite.zuletzt = id
        sichern()
        return alt == 0 && neu > 0
    }

    func bau(_ id: String) -> [Werkstueck] { seite.bauten[id] ?? [] }

    func merkeBau(_ id: String, _ stuecke: [Werkstueck]) {
        seite.bauten[id] = stuecke
        seite.zuletzt = id
        sichern()
    }

    var wiese: [Setzling] { seite.wiese }

    func merkeWiese(_ teile: [Setzling]) {
        seite.wiese = teile
        sichern()
    }

    /// Ist das Level spielbar? Welt 1 der Reihe nach, Welt 2/3 nur mit Pro (dort ebenfalls der Reihe nach).
    func offen(_ plan: Bahnplan, pro: Bool) -> Bool {
        if plan.welt > 1 && !pro { return false }
        if plan.nr == 1 { return true }
        guard let vorher = Levelregal.welt(plan.welt).first(where: { $0.nr == plan.nr - 1 }) else { return true }
        return sterne(vorher.id) > 0
    }

    /// „Weiterspielen“: erstes offenes, ungelöstes Level, sonst das zuletzt gespielte.
    func naechstes(pro: Bool) -> Bahnplan? {
        if let frei = Levelregal.alle.first(where: { offen($0, pro: pro) && sterne($0.id) == 0 }) { return frei }
        if let id = seite.zuletzt, let plan = Levelregal.plan(id) { return plan }
        return Levelregal.alle.first
    }

    /// Für Screenshot-Szenen: Fortschritt vorbelegen.
    func vorbelegen(_ sterne: [String: Int]) {
        seite.sterne = sterne
    }
}

/// Einstellungen (Ton, Haptik, Linkshänder-Leiste) in UserDefaults.
@MainActor
final class Werkstattregler: ObservableObject {
    private let ablage: UserDefaults
    @Published var ton: Bool { didSet { ablage.set(ton, forKey: "murmelwerk.regler.ton") } }
    @Published var haptik: Bool { didSet { ablage.set(haptik, forKey: "murmelwerk.regler.haptik") } }
    @Published var linkshaendig: Bool { didSet { ablage.set(linkshaendig, forKey: "murmelwerk.regler.links") } }

    init(ablage: UserDefaults) {
        self.ablage = ablage
        ton = ablage.object(forKey: "murmelwerk.regler.ton") as? Bool ?? true
        haptik = ablage.object(forKey: "murmelwerk.regler.haptik") as? Bool ?? true
        linkshaendig = ablage.bool(forKey: "murmelwerk.regler.links")
    }
}
