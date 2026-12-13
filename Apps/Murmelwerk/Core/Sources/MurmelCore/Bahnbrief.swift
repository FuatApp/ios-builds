import Foundation

/// Das leere Brett des Freien Bauens: immer gleich, deshalb muss ein Bahnbrief nur die Teile enthalten.
/// Wer hier etwas ändert, erhöht `Bahnbrief.fassung` und zieht die Webseite (murmelwerk/b.html) nach.
public enum Wiesenbrett {
    public static let plan: Bahnplan = {
        let glocken = (0..<8).map { i in
            Bahnplan.Glocke(x: 52 + Double(i) * 36, y: 300 - Double(i) * 18 + (i % 2 == 0 ? 0 : 24), ton: i)
        }
        return Bahnplan(id: "wiese", welt: 1, nr: 0,
                        start: .init(x: 46, y: 568, vx: 60, vy: 0, murmeln: [0, 1, 2]),
                        schalen: [.init(x: 70, y: 24, farbe: -1), .init(x: 290, y: 24, farbe: -1)],
                        glocken: glocken)
    }()

    /// Passen alle Teile nach den Platzregeln zusammen aufs Brett?
    public static func stimmig(_ teile: [Setzling]) -> Bool {
        for i in teile.indices where !Bauplatz.erlaubt(teile[i], in: plan, neben: Array(teile[..<i])) { return false }
        return true
    }
}

/// Eine Bahn des Freien Bauens als kurzes Wort, das in einen Link passt. Enthält nur Art, Rasterplatz,
/// Drehung und Ton jedes Teils: keinen Text, keinen Namen, keine Kennung.
///
/// Aufbau in Fünf-Bit-Zeichen: Fassung 5 Bit, Anzahl 7, je Teil Art 3 + x 6 + y 6 + Drehung 5 (Klangbrett
/// zusätzlich Ton 3), mit Nullen aufgefüllt, dahinter 25 Bit Prüfsumme über alle Zeichen davor.
/// Das Alphabet kennt weder 0/o noch 1/l und keine Satzzeichen, die ein Messenger vom Link abschneidet.
public enum Bahnbrief {
    public enum Mangel: Error, Equatable, Sendable {
        /// Tippfehler, abgeschnitten, verändert oder nie ein Bahnbrief gewesen.
        case unleserlich
        /// Heil, aber von einer neueren App-Fassung geschrieben.
        case neuereFassung
    }

    public static let fassung = 1
    /// Mehr Teile nimmt ein Brief nicht mit (längster Link damit 440 Zeichen).
    public static let hoechstzahl = 80
    /// Längster gültiger Brief: 80 Klangbretter (12 + 80 × 23 Bit = 371 Zeichen) und fünf Prüfzeichen.
    public static let laengstes = 376

    static let zeichen = Array("23456789abcdefghijkmnpqrstuvwxyz".utf8)
    static let pruefzeichen = 5
    private static let arten: [Bauteil] = [.rampe, .bogen, .trichter, .wippe, .trampolin, .weiche, .band, .klangbrett]

    // MARK: Schreiben

    /// `nil`, wenn die Bahn leer, zu groß oder nicht auf dem Raster des Bretts ist.
    public static func schreiben(_ teile: [Setzling]) -> String? {
        guard (1...hoechstzahl).contains(teile.count), Wiesenbrett.stimmig(teile) else { return nil }
        var bits = Bitreihe()
        bits.anhaengen(fassung, breite: 5)
        bits.anhaengen(teile.count, breite: 7)
        for p in teile {
            guard let art = arten.firstIndex(of: p.teil), let x = rasterzahl(p.x, bis: 36), let y = rasterzahl(p.y, bis: 60),
                  (0..<24).contains(p.dreh), (p.kipp ?? 0) == 0 else { return nil }
            bits.anhaengen(art, breite: 3)
            bits.anhaengen(x, breite: 6)
            bits.anhaengen(y, breite: 6)
            bits.anhaengen(p.dreh, breite: 5)
            if p.teil == .klangbrett {
                let ton = p.ton ?? 0
                guard (0..<8).contains(ton) else { return nil }
                bits.anhaengen(ton, breite: 3)
            }
        }
        let rumpf = bits.alsZeichen()
        return String(decoding: rumpf + siegel(rumpf), as: UTF8.self)
    }

    private static func rasterzahl(_ v: Double, bis grenze: Int) -> Int? {
        guard v >= 0, v <= Double(grenze) * 10, v.truncatingRemainder(dividingBy: 10) == 0 else { return nil }
        return Int(v / 10)
    }

    // MARK: Lesen

    /// Liest einen fremden Brief. Alles wird geprüft: Länge, Zeichen, Prüfsumme, Fassung, Anzahl, Wertebereiche,
    /// Füllbits und die Platzregeln des Bretts. Schreibt jemand einen Brief von Hand, kommt also nur durch,
    /// was sich auch in der App bauen ließe.
    public static func lesen(_ wort: String) -> Result<[Setzling], Mangel> {
        let roh = Array(wort.utf8.prefix(laengstes + 1))
        guard roh.count > pruefzeichen + 2, roh.count <= laengstes else { return .failure(.unleserlich) }
        var werte: [Int] = []
        werte.reserveCapacity(roh.count)
        for z in roh {
            let klein = (65...90).contains(z) ? z + 32 : z
            guard let wert = zeichen.firstIndex(of: klein) else { return .failure(.unleserlich) }
            werte.append(wert)
        }
        let inhalt = Array(werte.dropLast(pruefzeichen))
        let gelesenesSiegel = werte.suffix(pruefzeichen).map { zeichen[$0] }
        guard gelesenesSiegel == siegel(inhalt.map { zeichen[$0] }) else { return .failure(.unleserlich) }

        var leser = Bitleser(werte: inhalt)
        guard let nummer = leser.nimm(5), nummer > 0 else { return .failure(.unleserlich) }
        guard nummer == fassung else { return .failure(.neuereFassung) }
        guard let anzahl = leser.nimm(7), (1...hoechstzahl).contains(anzahl) else { return .failure(.unleserlich) }
        var teile: [Setzling] = []
        for _ in 0..<anzahl {
            guard let art = leser.nimm(3), let x = leser.nimm(6), let y = leser.nimm(6), let dreh = leser.nimm(5),
                  x <= 36, y <= 60, dreh < 24 else { return .failure(.unleserlich) }
            var ton: Int?
            if arten[art] == .klangbrett {
                guard let stufe = leser.nimm(3) else { return .failure(.unleserlich) }
                ton = stufe
            }
            teile.append(Setzling(teil: arten[art], x: Double(x * 10), y: Double(y * 10), dreh: dreh, ton: ton))
        }
        guard leser.nurFuellung, Wiesenbrett.stimmig(teile) else { return .failure(.unleserlich) }
        return .success(teile)
    }

    /// FNV-1a (32 Bit) über die Zeichen, auf 25 Bit gefaltet. Schützt vor Tippfehlern und abgeschnittenen
    /// Links; gegen Absicht hilft die Prüfung der Werte, nicht diese Summe.
    static func siegel(_ rumpf: [UInt8]) -> [UInt8] {
        var h: UInt32 = 0x811C_9DC5
        for z in rumpf { h = (h ^ UInt32(z)) &* 0x0100_0193 }
        let gefaltet = Int((h ^ (h >> 25)) & 0x1FF_FFFF)
        return (0..<pruefzeichen).map { zeichen[(gefaltet >> ((pruefzeichen - 1 - $0) * 5)) & 31] }
    }
}

/// Bits hintereinander, höchstes zuerst.
private struct Bitreihe {
    private var bits: [Bool] = []

    init() {}

    mutating func anhaengen(_ wert: Int, breite: Int) {
        for stelle in (0..<breite).reversed() { bits.append((wert >> stelle) & 1 == 1) }
    }

    func alsZeichen() -> [UInt8] {
        stride(from: 0, to: bits.count, by: 5).map { anfang in
            var wert = 0
            for i in anfang..<(anfang + 5) { wert = wert * 2 + (i < bits.count && bits[i] ? 1 : 0) }
            return Bahnbrief.zeichen[wert]
        }
    }
}

private struct Bitleser {
    let werte: [Int]
    private var stelle = 0

    init(werte: [Int]) { self.werte = werte }

    mutating func nimm(_ breite: Int) -> Int? {
        guard stelle + breite <= werte.count * 5 else { return nil }
        var wert = 0
        for _ in 0..<breite {
            wert = wert * 2 + ((werte[stelle / 5] >> (4 - stelle % 5)) & 1)
            stelle += 1
        }
        return wert
    }

    /// Hinter dem letzten Teil dürfen nur noch die Nullen bis zum nächsten Zeichen stehen.
    var nurFuellung: Bool {
        var rest = self
        let uebrig = werte.count * 5 - stelle
        guard uebrig < 5 else { return false }
        return uebrig == 0 || rest.nimm(uebrig) == 0
    }
}
