import MurmelCore
import SwiftUI

/// Rahmen des Bretts im Koordinatenraum "werktisch" (für das Ziehen aus der Vorratsleiste).
struct BrettRahmenSchluessel: PreferenceKey {
    static var defaultValue: CGRect = .zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) {
        let neu = nextValue()
        if neu != .zero { value = neu }
    }
}

/// Das Spielfeld: zeichnet die Szene, nimmt Tippen, Ziehen und Zwei-Finger-Drehen an.
struct Brettansicht: View {
    @ObservedObject var runde: Tischrunde
    var raster = true

    private enum Griff {
        case teil(Int)
        case frei
    }

    @State private var griff: Griff?
    @State private var bewegt = false
    @State private var gedreht = 0

    var body: some View {
        GeometryReader { geo in
            let groesse = geo.size
            TimelineView(.animation(minimumInterval: nil, paused: runde.gang != .rollen)) { zeitlinie in
                Canvas { ctx, flaeche in
                    let szene = runde.szene(raster: raster)
                    ctx.withCGContext { cg in
                        Zeichenwerk.zeichne(cg, rahmen: CGRect(origin: .zero, size: flaeche), szene: szene)
                    }
                }
                .onChange(of: zeitlinie.date) { _, jetzt in runde.takt(jetzt) }
            }
            .contentShape(Rectangle())
            .gesture(ziehen(groesse))
            .simultaneousGesture(drehen)
            .background(
                GeometryReader { innen in
                    Color.clear.preference(key: BrettRahmenSchluessel.self, value: innen.frame(in: .named("werktisch")))
                }
            )
        }
        .aspectRatio(CGFloat(Rollwerk.breite / Rollwerk.hoehe), contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("tisch.brett")
        .accessibilityLabel(Text("tisch.brett.name"))
        .accessibilityValue(Text(verbatim: "\(runde.stuecke.count)"))
    }

    private func punkt(_ ort: CGPoint, _ groesse: CGSize) -> (Double, Double) {
        Zeichenwerk.brettPunkt(ort, in: CGRect(origin: .zero, size: groesse))
    }

    private func ziehen(_ groesse: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { wert in
                guard runde.gang == .bauen else { return }
                if griff == nil {
                    bewegt = false
                    if let i = runde.teil(bei: punkt(wert.startLocation, groesse)) {
                        griff = .teil(i)
                    } else {
                        griff = .frei
                    }
                }
                let weg = hypot(wert.translation.width, wert.translation.height)
                if weg > 6 { bewegt = true }
                guard bewegt, let gefasst = griff else { return }
                switch gefasst {
                case .teil(let i):
                    runde.auswahl = i
                    runde.schiebeGeist(i, nach: punkt(wert.location, groesse))
                case .frei:
                    if let platz = runde.vorratWahl {
                        runde.zeigeGeist(platz: platz, bei: punkt(wert.location, groesse))
                    }
                }
            }
            .onEnded { wert in
                defer {
                    griff = nil
                    bewegt = false
                }
                guard runde.gang == .bauen else { return }
                let ziel = punkt(wert.location, groesse)
                guard let gefasst = griff else { return }
                switch gefasst {
                case .teil(let i):
                    if bewegt {
                        runde.schiebe(i, nach: ziel)
                    } else {
                        runde.auswahl = runde.auswahl == i ? nil : i
                    }
                case .frei:
                    if let platz = runde.vorratWahl {
                        runde.setze(platz: platz, bei: ziel)
                    } else {
                        runde.auswahl = nil
                    }
                }
            }
    }

    private var drehen: some Gesture {
        RotationGesture()
            .onChanged { winkel in
                // Bildschirm dreht im Uhrzeigersinn positiv, das Brett gegen den Uhrzeigersinn.
                let soll = -Int((winkel.degrees / 15).rounded())
                if soll != gedreht {
                    runde.drehe(soll - gedreht)
                    gedreht = soll
                }
            }
            .onEnded { _ in gedreht = 0 }
    }
}

/// Kleines Bild eines Teils (Vorratsleiste, Bezahlseite).
struct Teilbild: View {
    let teil: Bauteil
    var ton: Int?
    var welt = 1

    var body: some View {
        Canvas { ctx, flaeche in
            ctx.withCGContext { cg in
                Zeichenwerk.miniatur(cg, rahmen: CGRect(origin: .zero, size: flaeche).insetBy(dx: 4, dy: 4),
                                     teil: teil, ton: ton, welt: welt)
            }
        }
        .accessibilityHidden(true)
    }
}
