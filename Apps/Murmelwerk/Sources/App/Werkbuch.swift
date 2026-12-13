import Foundation
import MurmelCore

/// Startschalter für Automation (UI-Tests, Screenshots). Im normalen Start alle aus.
struct Anlaufzettel {
    /// Frischer Spielstand, stumm, ohne Werbe-SDK.
    let probe: Bool
    /// Screenshot-Lauf: vorbereitete Szene.
    let szene: String?
    /// UI-Tests: dieser Link gilt beim Start als angetippt.
    let post: URL?

    static let jetzt: Anlaufzettel = {
        let args = ProcessInfo.processInfo.arguments
        func wert(_ name: String) -> String? {
            guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
            return args[i + 1]
        }
        let schaubild = args.contains("-murmelSchaubild")
        return Anlaufzettel(probe: args.contains("-murmelProbe") || schaubild,
                            szene: wert("-murmelSzene"),
                            post: wert("-murmelPost").flatMap { URL(string: $0) })
    }()
}

/// Ein Teil auf dem Werktisch samt Herkunft im Vorrat.
struct Werkstueck: Codable, Hashable {
    var vorrat: Int
    var teil: Setzling
}

/// Eine abgelegte Bahn im Bahnregal.
struct Regalbahn: Codable, Identifiable, Equatable {
    enum Herkunft: String, Codable {
        case werkbank, post
    }

    var id = UUID()
    var teile: [Setzling]
    var herkunft: Herkunft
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
        /// Seit 1.1; fehlt in älteren Spielständen.
        var regal: [Regalbahn] = []
    }

    /// Mehr Bahnen liegen nicht im Regal; es wird nie still etwas weggeworfen.
    static let regalplaetze = 30

    @Published private(set) var seite: Seite
    private let datei: URL?

    convenience init(fluechtig: Bool) {
        guard !fluechtig else {
            self.init(datei: nil)
            return
        }
        let ordner = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        try? FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        self.init(datei: ordner.appendingPathComponent("murmelwerk-werkbuch.json"))
    }

    init(datei: URL?) {
        self.datei = datei
        guard let datei, let daten = try? Data(contentsOf: datei) else {
            seite = Seite()
            return
        }
        if let gelesen = try? JSONDecoder().decode(Seite.self, from: daten) {
            seite = gelesen
        } else {
            // Unlesbar: Original beiseitelegen, statt es beim nächsten Sichern zu überschreiben.
            let beiseite = datei.appendingPathExtension("unlesbar")
            try? FileManager.default.removeItem(at: beiseite)
            try? FileManager.default.copyItem(at: datei, to: beiseite)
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

    // MARK: Bahnregal

    var regal: [Regalbahn] { seite.regal }

    func liegtImRegal(_ teile: [Setzling]) -> Bool { seite.regal.contains { $0.teile == teile } }

    /// Legt eine Bahn ab (gleiche Bahn nur einmal). `false`, wenn kein Platz mehr ist.
    @discardableResult
    func insRegal(_ teile: [Setzling], herkunft: Regalbahn.Herkunft) -> Bool {
        guard !teile.isEmpty, !liegtImRegal(teile) else { return true }
        guard seite.regal.count < Self.regalplaetze else { return false }
        seite.regal.insert(Regalbahn(teile: teile, herkunft: herkunft), at: 0)
        sichern()
        return true
    }

    func ausRegal(_ id: UUID) {
        seite.regal.removeAll { $0.id == id }
        sichern()
    }

    /// Bahn ins Freie Bauen übernehmen. Was dort stand, kommt ins Regal; ist das voll, passiert nichts (`false`).
    /// `original`: geschickte Bahn, von der nur ein Teil übernommen wird; sie wird mit abgelegt.
    @discardableResult
    func weiterbauen(_ teile: [Setzling], ausFach: UUID? = nil, original: [Setzling]? = nil) -> Bool {
        var neu = seite.regal
        neu.removeAll { $0.id == ausFach }
        let alt = seite.wiese
        if !alt.isEmpty, alt != teile, !neu.contains(where: { $0.teile == alt }) {
            guard neu.count < Self.regalplaetze else { return false }
            neu.insert(Regalbahn(teile: alt, herkunft: .werkbank), at: 0)
        }
        if let original, !original.isEmpty, !neu.contains(where: { $0.teile == original }) {
            guard neu.count < Self.regalplaetze else { return false }
            neu.insert(Regalbahn(teile: original, herkunft: .post), at: 0)
        }
        seite.regal = neu
        seite.wiese = teile
        sichern()
        return true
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

extension Werkbuch.Seite {
    private enum Spalte: String, CodingKey {
        case sterne, bauten, wiese, zuletzt, geloesteSeitStart, regal
    }

    /// Nachsichtig: Fehlt ein Feld (Spielstand aus 1.0) oder ist eines unlesbar, bleibt der Rest erhalten.
    init(from decoder: Decoder) throws {
        let blatt = try decoder.container(keyedBy: Spalte.self)
        self.init()
        sterne = (try? blatt.decode([String: Int].self, forKey: .sterne)) ?? [:]
        bauten = (try? blatt.decode([String: [Werkstueck]].self, forKey: .bauten)) ?? [:]
        wiese = (try? blatt.decode([Setzling].self, forKey: .wiese)) ?? []
        zuletzt = try? blatt.decode(String.self, forKey: .zuletzt)
        geloesteSeitStart = (try? blatt.decode(Int.self, forKey: .geloesteSeitStart)) ?? 0
        regal = (try? blatt.decode([Regalbahn].self, forKey: .regal)) ?? []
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
