import AVFoundation
import Foundation

/// Klangfarbe einer angeschlagenen Quelle.
enum Klangart {
    case glocke
    case holzplatte
}

/// Additive Synthese: Glocke (unharmonische Teiltöne, lang) und Holzplatte (kurz, trocken).
/// Wird live (Klangorgel) und beim Video-Export (Tonspur) gleich gerechnet.
struct Anschlag {
    let frequenz: Double
    let art: Klangart
    let staerke: Double
    var alter = 0.0

    /// Tonstufe (C-Dur ab c'') → Frequenz.
    static func frequenz(stufe: Int) -> Double {
        let dur = [0, 2, 4, 5, 7, 9, 11]
        let oktave = Int(floor(Double(stufe) / 7.0))
        let rest = stufe - oktave * 7
        let halbtoene = Double(oktave * 12 + dur[rest])
        return 523.25 * pow(2.0, halbtoene / 12.0)
    }

    static let glockenTeile: [(Double, Double, Double)] = [(1.0, 1.0, 1.6), (2.0, 0.55, 1.1), (2.76, 0.4, 0.7),
                                                          (5.4, 0.22, 0.35), (8.9, 0.1, 0.18)]
    static let plattenTeile: [(Double, Double, Double)] = [(1.0, 1.0, 0.45), (3.93, 0.32, 0.12), (9.2, 0.12, 0.05)]

    var lebt: Bool { alter < (art == .glocke ? 2.4 : 0.8) }

    /// Ein Abtastwert zum aktuellen Alter.
    func wert() -> Double {
        let teile = art == .glocke ? Anschlag.glockenTeile : Anschlag.plattenTeile
        var s = 0.0
        for (verh, amp, abkling) in teile {
            s += amp * exp(-alter / abkling) * sin(2.0 * .pi * frequenz * verh * alter)
        }
        let einschwing = min(1.0, alter / 0.002)
        return s * staerke * einschwing * 0.18
    }
}

/// Mischt Anschläge und Rollgeräusch in einen Puffer (Mono, Float).
struct Klangmischer {
    var anschlaege: [Anschlag] = []
    var rollen = 0.0
    private var rauschZustand: UInt32 = 0x9E3779B9
    private var tiefpass = 0.0
    private var rollGlatt = 0.0

    mutating func fuelle(_ ziel: UnsafeMutablePointer<Float>, anzahl: Int, rate: Double) {
        let schritt = 1.0 / rate
        for i in 0..<anzahl {
            var s = 0.0
            for j in anschlaege.indices {
                s += anschlaege[j].wert()
                anschlaege[j].alter += schritt
            }
            rollGlatt += (rollen - rollGlatt) * 0.0015
            if rollGlatt > 0.0005 {
                rauschZustand = rauschZustand &* 1664525 &+ 1013904223
                let r = Double(rauschZustand >> 8) / Double(1 << 24) * 2.0 - 1.0
                tiefpass += (r - tiefpass) * 0.05
                s += tiefpass * rollGlatt * 0.25
            }
            ziel[i] = Float(max(-1.0, min(1.0, s)))
        }
        anschlaege.removeAll { !$0.lebt }
    }
}

/// Live-Klang über AVAudioEngine. Stumm, solange `an` falsch ist oder in Testläufen.
final class Klangorgel {
    private let engine = AVAudioEngine()
    private var quelle: AVAudioSourceNode?
    private let schloss = NSLock()
    private var mischer = Klangmischer()
    private var laeuft = false
    var an = true

    init(stumm: Bool) {
        guard !stumm else { return }
        try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        let format = engine.outputNode.inputFormat(forBus: 0)
        let rate = format.sampleRate > 0 ? format.sampleRate : 44_100
        let mono = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1)
        let knoten = AVAudioSourceNode(format: mono!) { [weak self] _, _, frames, puffer -> OSStatus in
            guard let self else { return noErr }
            let liste = UnsafeMutableAudioBufferListPointer(puffer)
            guard let erster = liste.first, let daten = erster.mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            self.schloss.lock()
            self.mischer.fuelle(daten, anzahl: Int(frames), rate: rate)
            self.schloss.unlock()
            for weitere in liste.dropFirst() {
                weitere.mData?.copyMemory(from: daten, byteCount: Int(frames) * MemoryLayout<Float>.size)
            }
            return noErr
        }
        engine.attach(knoten)
        engine.connect(knoten, to: engine.mainMixerNode, format: mono)
        quelle = knoten
    }

    func wecken() {
        guard quelle != nil, !laeuft else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        laeuft = (try? engine.start()) != nil
    }

    func schlafen() {
        guard laeuft else { return }
        engine.pause()
        laeuft = false
    }

    func schlage(stufe: Int, art: Klangart, staerke: Double = 1.0) {
        guard an, quelle != nil else { return }
        wecken()
        let neu = Anschlag(frequenz: Anschlag.frequenz(stufe: stufe), art: art, staerke: staerke)
        schloss.lock()
        if mischer.anschlaege.count > 14 { mischer.anschlaege.removeFirst() }
        mischer.anschlaege.append(neu)
        schloss.unlock()
    }

    /// Rollgeräusch 0…1 nach mittlerem Tempo der rollenden Murmeln.
    func rollen(_ staerke: Double) {
        schloss.lock()
        mischer.rollen = an ? max(0, min(1, staerke)) : 0
        schloss.unlock()
    }

    /// Spielt eine Tonfolge (Melodie noch mal hören) im Abstand von `takt` Sekunden.
    func spiele(_ folge: [(Int, Klangart)], takt: Double = 0.32) {
        for (i, ton) in folge.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * takt) { [weak self] in
                self?.schlage(stufe: ton.0, art: ton.1)
            }
        }
    }
}
