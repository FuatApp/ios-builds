import Accelerate
import Foundation

/// Festes Gitter der Lotung: je Punkt eine mögliche Wortschatz-Kurve samt Raterate. Einmal je Bandaufteilung gerechnet.
final class DepthGrid: Sendable {
    // Werte auf anderen Zufallsstartwerten bestimmt als die Endprüfung (docs/tiefwort/AENDERUNGEN.md).
    static let edgeSteps = 72
    static let edgeRange = (150.0, 400_000.0)
    static let slopes: [Double] = [1, 1.4, 2, 2.8, 4, 6, 9, 14]
    static let tails: [Double] = [0, 0.2, 0.4]
    static let guesses: [Double] = [0.01, 0.03, 0.06, 0.1, 0.17, 0.27, 0.4]
    static let guessWeights: [Double] = [1, 1, 1, 0.7, 0.4, 0.2, 0.1]
    static let slopeCentre = 2.5
    static let slopeSpread = 0.8
    static let tailStretch = 3.0
    static let tailSlope = 1.2

    /// Je Band eine Zeile über alle Gitterpunkte: Anteil bekannter Wörter, P(Ja) und ihre Logarithmen.
    let share: [[Double]]
    let yes: [[Double]]
    let logYes: [[Double]]
    let logNo: [[Double]]
    let logFakeYes: [Double]
    let logFakeNo: [Double]
    let words: [Double]
    let logWords: [Double]
    let edges: [Double]
    /// Vorwissen, getrennt nach Auslauf-Variante (andere Varianten 0).
    let priors: [[Double]]
    let byWords: [Int]
    let byEdge: [Int]
    var count: Int { words.count }

    private static let shelfLock = NSLock()
    nonisolated(unsafe) private static var shelf: [String: DepthGrid] = [:]

    static func cached(_ bands: [SoundingBand]) -> DepthGrid {
        let key = bands.map { "\($0.rankFrom)-\($0.rankTo)" }.joined(separator: ",")
        shelfLock.lock()
        defer { shelfLock.unlock() }
        if let known = shelf[key] { return known }
        let fresh = DepthGrid(bands)
        shelf[key] = fresh
        return fresh
    }

    private init(_ bands: [SoundingBand]) {
        let steps = DepthGrid.edgeSteps
        let (first, last) = DepthGrid.edgeRange
        let edgeGrid = (0..<steps).map { exp(log(first) + (log(last) - log(first)) * Double($0) / Double(steps - 1)) }
        let cells = bands.map { DepthGrid.slices($0) }
        func bandShare(_ band: Int, _ edge: Double, _ slope: Double) -> Double {
            var sum = 0.0
            for (rank, weight) in cells[band] { sum += weight / (1 + pow(rank / edge, slope)) }
            return sum
        }
        // [Band][Stufe] für den breiten Auslauf, [Steigung][Band][Stufe] für den Kern.
        let tailRows = bands.indices.map { band in
            edgeGrid.map { bandShare(band, $0 * DepthGrid.tailStretch, DepthGrid.tailSlope) }
        }
        let coreRows = DepthGrid.slopes.map { slope in
            bands.indices.map { band in edgeGrid.map { bandShare(band, $0, slope) } }
        }

        var nodeShare = bands.map { _ in [Double]() }
        var nodeWords: [Double] = []
        var nodeEdges: [Double] = []
        var nodePrior: [Double] = []
        var nodeTail: [Int] = []
        for (tailSlot, tail) in DepthGrid.tails.enumerated() {
            var block: [Double] = []
            for (slopeSlot, slope) in DepthGrid.slopes.enumerated() {
                var sizes = [Double](repeating: 0, count: steps)
                for band in bands.indices {
                    let row = vDSP.add(vDSP.multiply(1 - tail, coreRows[slopeSlot][band]), vDSP.multiply(tail, tailRows[band]))
                    nodeShare[band] += row
                    sizes = vDSP.add(sizes, vDSP.multiply(Double(bands[band].span), row))
                }
                // Vorwissen: jede Wortschatzgröße gleich möglich (leicht zu kleineren hin), Steigung um 2,5.
                var weights: [Double] = []
                for step in 0..<steps {
                    let left = max(0, step - 1)
                    let right = min(steps - 1, step + 1)
                    let width = abs(sizes[right] - sizes[left]) / Double(max(1, right - left))
                    weights.append(width / max(1, sizes[step]).squareRoot())
                }
                let total = max(vDSP.sum(weights), 1e-300)
                let offset = log(slope / DepthGrid.slopeCentre) / DepthGrid.slopeSpread
                block += vDSP.multiply(exp(-0.5 * offset * offset) / total, weights)
                nodeWords += sizes
                nodeEdges += edgeGrid
                nodeTail += Array(repeating: tailSlot, count: steps)
            }
            nodePrior += vDSP.divide(block, max(vDSP.sum(block), 1e-300))
        }

        // Jede Kurve mit jeder Raterate; die Rateraten liegen als Blöcke hintereinander.
        let guessTotal = DepthGrid.guessWeights.reduce(0, +)
        var flatShare = bands.map { _ in [Double]() }
        var flatYes = bands.map { _ in [Double]() }
        var flatWords: [Double] = []
        var flatEdges: [Double] = []
        var flatPrior = DepthGrid.tails.map { _ in [Double]() }
        var fakeYes: [Double] = []
        var fakeNo: [Double] = []
        for (guess, weight) in zip(DepthGrid.guesses, DepthGrid.guessWeights) {
            for band in bands.indices {
                flatShare[band] += nodeShare[band]
                flatYes[band] += vDSP.clip(vDSP.add(guess, vDSP.multiply(1 - guess, nodeShare[band])), to: 1e-6...(1 - 1e-6))
            }
            flatWords += nodeWords
            flatEdges += nodeEdges
            for tail in flatPrior.indices {
                flatPrior[tail] += nodePrior.indices.map { nodeTail[$0] == tail ? nodePrior[$0] * weight / guessTotal : 0 }
            }
            fakeYes += Array(repeating: log(guess), count: nodeWords.count)
            fakeNo += Array(repeating: log(1 - guess), count: nodeWords.count)
        }
        share = flatShare
        yes = flatYes
        logYes = flatYes.map { vForce.log($0) }
        logNo = flatYes.map { vForce.log(vDSP.add(1, vDSP.multiply(-1, $0))) }
        logFakeYes = fakeYes
        logFakeNo = fakeNo
        words = flatWords
        logWords = flatWords.map { log(max(1, $0)) }
        edges = flatEdges
        priors = flatPrior
        byWords = flatWords.indices.sorted { (flatWords[$0], $0) < (flatWords[$1], $1) }
        byEdge = flatEdges.indices.sorted { (flatEdges[$0], $0) < (flatEdges[$1], $1) }
    }

    /// Stützstellen eines Bandes (log-verteilt) mit dem Anteil der Ränge, den sie vertreten.
    private static func slices(_ band: SoundingBand, pieces: Int = 24) -> [(Double, Double)] {
        let low = Double(max(1, band.rankFrom)) - 0.5
        let high = Double(max(band.rankFrom, band.rankTo)) + 0.5
        var cuts: [(Double, Double)] = []
        var left = low
        for piece in 1...pieces {
            let right = low * pow(high / low, Double(piece) / Double(pieces))
            cuts.append(((left + right) / 2, (right - left) / (high - low)))
            left = right
        }
        return cuts
    }
}

/// Wahrscheinlichkeitsrechnung der Lotung (SPEC § 5): Welche Wortschatz-Kurve passt zu den Antworten?
///
/// Modell: Anteil bekannter Wörter auf Rang r = 1 / (1 + (r / a)^k), wahlweise mit einem breiteren Auslauf in die seltenen
/// Wörter. Ja bei einem Testwort = gekannt oder mit Rate f geraten; Ja bei einem erfundenen Wort = f.
/// Gerechnet wird auf einem festen Gitter aus a, k, Auslauf und f (Bayes, schwaches Vorwissen), ohne Zufall.
public struct DepthOdds: Sendable {
    /// Gewicht der drei Auslauf-Varianten: Wortwahl, Schätzwert, vorsichtiger Bereich.
    static let pickMix = [0.6, 0.25, 0.15]
    static let pointMix = [1.0, 0.0, 0.0]
    static let wideMix = [0.4, 0.3, 0.3]

    private let grid: DepthGrid
    private let bandCount: Int
    private let universe: Double
    private var score: [Double]
    public private(set) var yesCount = 0
    public private(set) var wordCount = 0

    public init(stock: SoundingStock) {
        grid = DepthGrid.cached(stock.bands)
        bandCount = stock.bands.count
        universe = Double(stock.universe)
        score = [Double](repeating: 0, count: grid.count)
    }

    // MARK: Antworten

    /// Antwort auf ein echtes Wort (Band) oder ein erfundenes (`nil`).
    public mutating func take(band: Int?, known: Bool, times: Int = 1) {
        guard times > 0 else { return }
        let row: [Double]
        if let band {
            guard band >= 0 && band < bandCount else { return }
            wordCount += times
            if known { yesCount += times }
            row = known ? grid.logYes[band] : grid.logNo[band]
        } else {
            row = known ? grid.logFakeYes : grid.logFakeNo
        }
        score = vDSP.add(score, vDSP.multiply(Double(times), row))
    }

    /// Nachwahrscheinlichkeit je Gitterpunkt für eine Mischung der Auslauf-Varianten (Summe 1).
    private func posterior(_ mix: [Double]) -> [Double] {
        let peak = vDSP.maximum(score)
        let likelihood = vForce.exp(vDSP.add(-peak, score))
        var prior = [Double](repeating: 0, count: grid.count)
        for (weight, part) in zip(mix, grid.priors) where weight > 0 { prior = vDSP.add(prior, vDSP.multiply(weight, part)) }
        let odds = vDSP.multiply(prior, likelihood)
        return vDSP.divide(odds, max(vDSP.sum(odds), 1e-300))
    }

    /// Band, dessen nächstes Wort die Wortschatzgröße am stärksten klärt: Cov(log N, Ja)² / Var(Ja).
    public func sharpestBand(among open: [Int]) -> Int? {
        guard !open.isEmpty else { return nil }
        let odds = posterior(DepthOdds.pickMix)
        let sized = vDSP.multiply(odds, grid.logWords)
        let meanSize = vDSP.sum(sized)
        var best = open[0]
        var bestGain = -1.0
        for band in open {
            let meanYes = vDSP.dot(odds, grid.yes[band])
            let covariance = vDSP.dot(sized, grid.yes[band]) - meanSize * meanYes
            let gain = covariance * covariance / max(1e-12, meanYes * (1 - meanYes))
            if gain > bestGain {
                bestGain = gain
                best = band
            }
        }
        return best
    }

    // MARK: Ergebnis

    public struct Finding: Sendable, Equatable {
        public let words: Double
        public let low: Double
        public let high: Double
        public let edge: Double
        public let shares: [Double]
    }

    /// Schätzwert = Median der einfachen Kurve. Bereich = der weitere aus zwei 90-%-Bereichen (einfache Kurve und
    /// Kurven mit Auslauf), damit er auch hält, wenn echtes Wissen nicht genau der Kurve folgt.
    public func finding() -> Finding {
        let plain = posterior(DepthOdds.pointMix)
        let wide = posterior(DepthOdds.wideMix)
        let inner = quantiles([0.05, 0.5, 0.95], odds: plain, order: grid.byWords, values: grid.words)
        let outer = quantiles([0.05, 0.95], odds: wide, order: grid.byWords, values: grid.words)
        let edge = quantiles([0.5], odds: plain, order: grid.byEdge, values: grid.edges)[0]
        return Finding(words: min(universe, inner[1]), low: max(0, min(inner[0], outer[0])),
                       high: min(universe, max(inner[2], outer[1])), edge: min(universe, edge),
                       shares: grid.share.map { vDSP.dot(plain, $0) })
    }

    /// Linear interpolierte Quantile (aufsteigende `levels`) einer Verteilung über die Gitterpunkte.
    private func quantiles(_ levels: [Double], odds: [Double], order: [Int], values: [Double]) -> [Double] {
        var found: [Double] = []
        var sum = 0.0
        var lastSum = 0.0
        var lastValue = values[order[0]]
        for node in order where odds[node] > 0 {
            lastSum = sum
            sum += odds[node]
            while found.count < levels.count, sum >= levels[found.count] {
                let part = sum > lastSum ? (levels[found.count] - lastSum) / (sum - lastSum) : 1
                found.append(lastValue + part * (values[node] - lastValue))
            }
            if found.count == levels.count { break }
            lastValue = values[node]
        }
        while found.count < levels.count { found.append(lastValue) }
        return found
    }
}
