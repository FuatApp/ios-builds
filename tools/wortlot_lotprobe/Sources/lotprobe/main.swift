import Foundation
import LotCore

// lotprobe <test-xx.json> <modell> <wahrer Wortschatz> <Lotungen> <Startwert> <normal|precise>
// Modell: Steigung k (12, 3, 1.5) oder ein Gegenmodell, das nicht zur Kurve der App passt (weibull, misch, deckel, stufen).
// Ausgabe: Datei;Modell;N;wahr;Art;% über 20 % daneben;Verzerrung;Bereich enthält;mittl. Abweichung;Bereichsbreite;Stufe ±1
let a = CommandLine.arguments
let stock = try JSONDecoder().decode(SoundingStock.self, from: Data(contentsOf: URL(fileURLWithPath: a[1])))
let model = a[2], target = Double(a[3])!, runs = Int(a[4])!, precise = a[6] == "precise"
func lg(_ r: Double, _ e: Double, _ k: Double) -> Double { 1 / (1 + pow(r / e, k)) }
func know(_ r: Double, _ e: Double) -> Double {
    switch model {
    case "weibull": return exp(-r / e)
    case "misch": return 0.6 * lg(r, e, 6) + 0.4 * lg(r, 3 * e, 1.2)
    case "deckel": return 0.95 * lg(r, e, 3) * 0.97 + 0.03
    case "stufen": return r < e * 0.4 ? 0.98 : r < e * 1.3 ? 0.7 : r < e * 3 ? 0.22 : 0.04
    default: return lg(r, e, Double(model)!)
    }
}
func size(_ e: Double) -> Double { var s = 0.0; for r in 1...stock.universe { s += know(Double(r), e) }; return s }
var lo = log(100.0), hi = log(5e7)
for _ in 0..<40 { let m = (lo + hi) / 2; if size(exp(m)) < target { lo = m } else { hi = m } }
let edge = exp(lo), truth = size(edge)
var rng = Plumb64(seed: UInt64(a[5])!)
var off = 0, cover = 0, sum = 0.0, abserr = 0.0, widths: [Double] = [], stageHit = 0
for _ in 0..<runs {
    var seedling = Plumb64(seed: rng.advance())
    var pilot = SoundingPilot(stock: stock, precise: precise, rng: &seedling)
    while let item = pilot.current {
        var p = 0.05
        // Das Testwort steht für einen zufälligen Rang seines Bandes.
        if let b = item.band { let band = stock.bands[b]; let r = band.rankFrom + rng.below(band.span); p = 0.05 + 0.95 * know(Double(r), edge) }
        pilot.answer(rng.unit() < p)
    }
    let x = SoundingScore.read(answers: pilot.answers, stock: stock)
    let e = Double(x.estimate) / truth - 1
    if abs(e) > 0.2 { off += 1 }
    sum += e; abserr += abs(e)
    if Double(x.low) <= truth && truth <= Double(x.high) { cover += 1 }
    widths.append(Double(x.high - x.low) / truth)
    if abs(x.depthStage - DepthScale.stage(estimate: Int(truth), universe: stock.universe)) <= 1 { stageHit += 1 }
}
widths.sort()
func pc(_ v: Double) -> String { String(format: "%.1f", v * 100) }
let n = Double(runs)
print([stock.lang, model, a[3], String(Int(truth)), a[6], pc(Double(off) / n), pc(sum / n), pc(Double(cover) / n), pc(abserr / n), pc(widths[runs / 2]), pc(Double(stageHit) / n)].joined(separator: ";"))
