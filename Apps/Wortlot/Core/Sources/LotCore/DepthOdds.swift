import Foundation

/// Wahrscheinlichkeitsrechnung der Lotung (SPEC § 5): Welche Wortschatz-Kurve passt zu den Antworten?
///
/// Modell: Anteil bekannter Wörter auf Rang r = 1 / (1 + (r / a)^k), wahlweise mit einem breiteren Auslauf in die seltenen
/// Wörter. Ja bei einem Testwort = gekannt oder mit Rate f geraten; Ja bei einem erfundenen Wort = f.
/// Gerechnet wird auf einem festen Gitter aus a, k, Auslauf und f (Bayes, schwaches Vorwissen), ohne Zufall.
public struct DepthOdds: Sendable {
    // Gitter. Werte auf anderen Zufallsstartwerten bestimmt als die Endprüfung (docs/wortlot/AENDERUNGEN.md).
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
    /// Gewicht der drei Auslauf-Varianten: Wortwahl, Schätzwert, vorsichtiger Bereich.
    static let pickMix = [0.6, 0.25, 0.15]
    static let pointMix = [1.0, 0.0, 0.0]
    static let wideMix = [0.4, 0.3, 0.3]

    let bandCount: Int
    let nodeCount: Int
    let universe: Double
    /// Je Band hintereinander: P(Ja) für jeden Gitterpunkt, dazu die Logarithmen.
    private let yes: [Double]
    private let logYes: [Double]
    private let logNo: [Double]
    private let logFakeYes: [Double]
    private let logFakeNo: [Double]
    private let words: [Double]
    private let logWords: [Double]
    private let edges: [Double]
    private let shares: [Double]
    private let prior: [Double]
    private let tailIndex: [Int]
    private let byWords: [Int]
    private let byEdge: [Int]
    private var score: [Double]
    public private(set) var yesCount = 0
    public private(set) var wordCount = 0

    public init(stock: SoundingStock) {
        let bands = stock.bands
        let bandTotal = bands.count
        bandCount = bandTotal
        universe = Double(stock.universe)
        let (first, last) = DepthOdds.edgeRange
        let edgeGrid = (0..<DepthOdds.edgeSteps).map {
            exp(log(first) + (log(last) - log(first)) * Double($0) / Double(DepthOdds.edgeSteps - 1))
        }
        let cells = bands.map { DepthOdds.slices($0) }
        let spans = bands.map { Double($0.span) }
        func bandShare(_ band: Int, _ edge: Double, _ slope: Double) -> Double {
            var sum = 0.0
            for (rank, weight) in cells[band] { sum += weight / (1 + pow(rank / edge, slope)) }
            return sum
        }

        var nodeShares: [[Double]] = []
        var nodeWords: [Double] = []
        var nodeEdges: [Double] = []
        var nodePrior: [Double] = []
        var nodeTail: [Int] = []
        let tailCurves = edgeGrid.map { edge in
            (0..<bandTotal).map { bandShare($0, edge * DepthOdds.tailStretch, DepthOdds.tailSlope) }
        }
        let coreCurves = DepthOdds.slopes.map { slope in
            edgeGrid.map { edge in (0..<bandTotal).map { bandShare($0, edge, slope) } }
        }
        for (tailSlot, tail) in DepthOdds.tails.enumerated() {
            var blockShares: [[Double]] = []
            var blockWords: [Double] = []
            var blockEdges: [Double] = []
            var blockPrior: [Double] = []
            for (slopeSlot, slope) in DepthOdds.slopes.enumerated() {
                let curves = edgeGrid.indices.map { step in
                    (0..<bandTotal).map { (1 - tail) * coreCurves[slopeSlot][step][$0] + tail * tailCurves[step][$0] }
                }
                let sizes = curves.map { curve in zip(curve, spans).map(*).reduce(0, +) }
                // Vorwissen: jede Wortschatzgröße gleich möglich (leicht zu kleineren hin), Steigung um 2,5.
                var weights: [Double] = []
                for step in sizes.indices {
                    let left = max(0, step - 1)
                    let right = min(sizes.count - 1, step + 1)
                    let width = abs(sizes[right] - sizes[left]) / Double(max(1, right - left))
                    weights.append(width / max(1, sizes[step]).squareRoot())
                }
                let total = max(weights.reduce(0, +), 1e-300)
                let offset = log(slope / DepthOdds.slopeCentre) / DepthOdds.slopeSpread
                let slopeWeight = exp(-0.5 * offset * offset)
                blockShares += curves
                blockWords += sizes
                blockEdges += edgeGrid
                blockPrior += weights.map { $0 / total * slopeWeight }
            }
            let blockTotal = max(blockPrior.reduce(0, +), 1e-300)
            nodeShares += blockShares
            nodeWords += blockWords
            nodeEdges += blockEdges
            nodePrior += blockPrior.map { $0 / blockTotal }
            nodeTail += Array(repeating: tailSlot, count: blockWords.count)
        }

        let guessTotal = DepthOdds.guessWeights.reduce(0, +)
        let count = nodeWords.count * DepthOdds.guesses.count
        nodeCount = count
        var flatYes = [Double](repeating: 0, count: count * bandTotal)
        var flatShares = [Double](repeating: 0, count: count * bandTotal)
        var flatWords: [Double] = [], flatEdges: [Double] = [], flatPrior: [Double] = [], flatTail: [Int] = []
        var fakeYes: [Double] = [], fakeNo: [Double] = []
        for node in nodeWords.indices {
            for (guessSlot, guess) in DepthOdds.guesses.enumerated() {
                let place = flatWords.count
                for band in 0..<bandTotal {
                    let share = nodeShares[node][band]
                    flatShares[band * count + place] = share
                    flatYes[band * count + place] = min(1 - 1e-6, max(1e-6, guess + (1 - guess) * share))
                }
                flatWords.append(nodeWords[node])
                flatEdges.append(nodeEdges[node])
                flatPrior.append(nodePrior[node] * DepthOdds.guessWeights[guessSlot] / guessTotal)
                flatTail.append(nodeTail[node])
                fakeYes.append(log(guess))
                fakeNo.append(log(1 - guess))
            }
        }
        yes = flatYes
        shares = flatShares
        logYes = flatYes.map { log($0) }
        logNo = flatYes.map { log(1 - $0) }
        logFakeYes = fakeYes
        logFakeNo = fakeNo
        words = flatWords
        logWords = flatWords.map { log(max(1, $0)) }
        edges = flatEdges
        prior = flatPrior
        tailIndex = flatTail
        byWords = flatWords.indices.sorted { (flatWords[$0], $0) < (flatWords[$1], $1) }
        byEdge = flatEdges.indices.sorted { (flatEdges[$0], $0) < (flatEdges[$1], $1) }
        score = [Double](repeating: 0, count: count)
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

    // MARK: Antworten

    /// Antwort auf ein echtes Wort (Band) oder ein erfundenes (`nil`).
    public mutating func take(band: Int?, known: Bool, times: Int = 1) {
        guard times > 0 else { return }
        let factor = Double(times)
        if let band {
            guard band >= 0 && band < bandCount else { return }
            wordCount += times
            if known { yesCount += times }
            let start = band * nodeCount
            let table = known ? logYes : logNo
            table.withUnsafeBufferPointer { source in
                score.withUnsafeMutableBufferPointer { target in
                    for node in 0..<target.count { target[node] += factor * source[start + node] }
                }
            }
        } else {
            let table = known ? logFakeYes : logFakeNo
            table.withUnsafeBufferPointer { source in
                score.withUnsafeMutableBufferPointer { target in
                    for node in 0..<target.count { target[node] += factor * source[node] }
                }
            }
        }
    }

    /// Nachwahrscheinlichkeit je Gitterpunkt für eine Mischung der Auslauf-Varianten (Summe 1).
    func posterior(_ mix: [Double]) -> [Double] {
        let peak = score.max() ?? 0
        var odds = [Double](repeating: 0, count: nodeCount)
        var total = 0.0
        odds.withUnsafeMutableBufferPointer { out in
            for node in 0..<out.count {
                let weight = prior[node] * mix[tailIndex[node]]
                guard weight > 0 else { continue }
                let value = weight * exp(score[node] - peak)
                out[node] = value
                total += value
            }
            let scale = 1 / max(total, 1e-300)
            for node in 0..<out.count { out[node] *= scale }
        }
        return odds
    }

    /// Band, dessen nächstes Wort die Wortschatzgröße am stärksten klärt: Cov(log N, Ja)² / Var(Ja).
    public func sharpestBand(among open: [Int]) -> Int? {
        guard !open.isEmpty else { return nil }
        let odds = posterior(DepthOdds.pickMix)
        var best = open[0]
        var bestGain = -1.0
        odds.withUnsafeBufferPointer { odds in
            logWords.withUnsafeBufferPointer { size in
                yes.withUnsafeBufferPointer { yes in
                    var meanSize = 0.0
                    for node in 0..<odds.count { meanSize += odds[node] * size[node] }
                    for band in open {
                        let start = band * nodeCount
                        var meanYes = 0.0
                        var joint = 0.0
                        for node in 0..<odds.count {
                            let part = odds[node] * yes[start + node]
                            meanYes += part
                            joint += part * size[node]
                        }
                        let covariance = joint - meanSize * meanYes
                        let gain = covariance * covariance / max(1e-12, meanYes * (1 - meanYes))
                        if gain > bestGain {
                            bestGain = gain
                            best = band
                        }
                    }
                }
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
        let middle = quantile(0.5, odds: plain, order: byWords, values: words)
        let low = min(quantile(0.05, odds: plain, order: byWords, values: words),
                      quantile(0.05, odds: wide, order: byWords, values: words))
        let high = max(quantile(0.95, odds: plain, order: byWords, values: words),
                       quantile(0.95, odds: wide, order: byWords, values: words))
        var curve = [Double](repeating: 0, count: bandCount)
        for band in 0..<bandCount {
            for node in 0..<nodeCount where plain[node] > 0 { curve[band] += plain[node] * shares[band * nodeCount + node] }
        }
        return Finding(words: min(universe, middle), low: max(0, low), high: min(universe, high),
                       edge: min(universe, quantile(0.5, odds: plain, order: byEdge, values: edges)), shares: curve)
    }

    private func quantile(_ level: Double, odds: [Double], order: [Int], values: [Double]) -> Double {
        var sum = 0.0
        var lastSum = 0.0
        var lastValue = values[order[0]]
        for node in order where odds[node] > 0 {
            lastSum = sum
            sum += odds[node]
            if sum >= level {
                let part = sum > lastSum ? (level - lastSum) / (sum - lastSum) : 1
                return lastValue + part * (values[node] - lastValue)
            }
            lastValue = values[node]
        }
        return lastValue
    }
}
