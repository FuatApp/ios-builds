import Foundation

/// Ergebnis einer Lotung (SPEC § 5, Schritte 3–9).
public struct SoundingReading: Codable, Sendable, Equatable {
    public enum Trust: String, Codable, Sendable {
        /// Rateneigung ≤ 0,25.
        case solid
        /// 0,25 < Rateneigung ≤ 0,40: Ergebnis mit Hinweis „unsicher“.
        case shaky
        /// Rateneigung > 0,40: kein Ergebnis, Bitte um neue Lotung.
        case void
    }

    public let trust: Trust
    public let guessRate: Double
    public let shares: [Double]
    public let estimate: Int
    public let low: Int
    public let high: Int
    public let edgeRank: Int
    public let universe: Int
    public let itemCount: Int

    public var depthStage: Int { DepthScale.stage(estimate: estimate, universe: universe) }
}

/// Tiefenstufen nach Anteil am Universum. Bewusst keine Vergleiche mit anderen Testern.
public enum DepthScale {
    /// Obergrenzen der Stufen 0…5 als Anteil; Stufe 6 = darüber.
    public static let bounds: [Double] = [0.08, 0.16, 0.26, 0.38, 0.52, 0.68]
    public static let stageCount = 7

    public static func stage(estimate: Int, universe: Int) -> Int {
        guard universe > 0 else { return 0 }
        let share = Double(estimate) / Double(universe)
        return bounds.firstIndex(where: { share < $0 }) ?? bounds.count
    }
}

public enum SoundingScore {
    public static let resamples = 300
    public static let shakyAbove = 0.25
    public static let voidAbove = 0.40

    /// Rateneigung f = (Ja bei Pseudowörtern + 0,5) / (Anzahl Pseudowörter + 1).
    public static func guessRate(yes: Int, of total: Int) -> Double {
        (Double(yes) + 0.5) / (Double(total) + 1)
    }

    /// p = clamp((h − f) / (1 − f), 0, 1).
    public static func corrected(hit: Double, guess: Double) -> Double {
        guard guess < 1 else { return 0 }
        return min(1, max(0, (hit - guess) / (1 - guess)))
    }

    /// Pool-Adjacent-Violators für eine monoton fallende Folge, gewichtet.
    public static func monotoneFalling(_ values: [Double], weights: [Double]) -> [Double] {
        precondition(values.count == weights.count, "PAV braucht je Wert ein Gewicht")
        var means: [Double] = []
        var masses: [Double] = []
        var lengths: [Int] = []
        for (value, weight) in zip(values, weights) {
            means.append(value)
            masses.append(max(weight, 1e-9))
            lengths.append(1)
            while means.count > 1 && means[means.count - 2] < means[means.count - 1] {
                let lastMass = masses.removeLast()
                let lastMean = means.removeLast()
                let lastLength = lengths.removeLast()
                let tail = means.count - 1
                let joined = masses[tail] + lastMass
                means[tail] = (means[tail] * masses[tail] + lastMean * lastMass) / joined
                masses[tail] = joined
                lengths[tail] += lastLength
            }
        }
        var flat: [Double] = []
        flat.reserveCapacity(values.count)
        for (mean, length) in zip(means, lengths) {
            flat.append(contentsOf: Array(repeating: mean, count: length))
        }
        return flat
    }

    /// Antworten je Band + Pseudowörter, als Zähler.
    public struct AnswerSheet: Sendable, Equatable {
        public var bandYes: [Int]
        public var bandTotal: [Int]
        public var fakeYes: Int
        public var fakeTotal: Int
    }

    public static func tally(_ answers: [SoundingAnswer], bandCount: Int) -> AnswerSheet {
        var tally = AnswerSheet(bandYes: Array(repeating: 0, count: bandCount), bandTotal: Array(repeating: 0, count: bandCount),
                          fakeYes: 0, fakeTotal: 0)
        for answer in answers {
            if let band = answer.item.band {
                guard band >= 0 && band < bandCount else { continue }
                tally.bandTotal[band] += 1
                if answer.known { tally.bandYes[band] += 1 }
            } else {
                tally.fakeTotal += 1
                if answer.known { tally.fakeYes += 1 }
            }
        }
        return tally
    }

    public struct Curve: Sendable, Equatable {
        public let guess: Double
        public let raw: [Double]
        public let smoothed: [Double]
    }

    public static func profile(answers: [SoundingAnswer], bandCount: Int) -> Curve {
        profile(tally: tally(answers, bandCount: bandCount))
    }

    public static func profile(tally: AnswerSheet) -> Curve {
        let guess = guessRate(yes: tally.fakeYes, of: tally.fakeTotal)
        var raw: [Double] = []
        var carried = 1.0
        for (yes, total) in zip(tally.bandYes, tally.bandTotal) {
            // Band ohne Antworten: Wert des Vorgängers, Gewicht ~0 (beeinflusst die Glättung nicht).
            let share = total > 0 ? corrected(hit: Double(yes) / Double(total), guess: guess) : carried
            raw.append(share)
            carried = share
        }
        let smoothed = monotoneFalling(raw, weights: tally.bandTotal.map(Double.init))
        return Curve(guess: guess, raw: raw, smoothed: smoothed)
    }

    /// N = Σ Bandgröße × p̂ (ungerundet, höchstens Universum). Ränge vor dem ersten Band zählen mit p̂ des ersten Bandes.
    public static func vocabulary(shares: [Double], stock: SoundingStock) -> Double {
        var total = 0.0
        if let first = stock.bands.first, let firstShare = shares.first {
            total += Double(max(0, first.rankFrom - 1)) * firstShare
        }
        for (band, share) in zip(stock.bands, shares) {
            total += Double(band.span) * share
        }
        return min(Double(stock.universe), max(0, total))
    }

    public static func hundreds(_ value: Double) -> Int {
        Int((value / 100).rounded()) * 100
    }

    /// Rang, an dem p̂ 0,5 kreuzt (log-linear zwischen Bandmitten).
    public static func edgeRank(shares: [Double], stock: SoundingStock) -> Int {
        let bands = stock.bands
        guard !bands.isEmpty, shares.count == bands.count else { return 0 }
        let ceiling = Double(max(1, stock.universe))
        var points: [(Double, Double)] = [(log(Double(max(1, bands[0].rankFrom))), 1.0)]
        for (band, share) in zip(bands, shares) {
            points.append((band.logMiddle, share))
        }
        points.append((log(Double(max(1, bands[bands.count - 1].rankTo))), 0.0))
        for index in 1..<points.count {
            let (leftLog, leftShare) = points[index - 1]
            let (rightLog, rightShare) = points[index]
            guard leftShare >= 0.5 && rightShare < 0.5 else { continue }
            let step = leftShare - rightShare
            let t = step > 0 ? (leftShare - 0.5) / step : 0
            let rank = exp(leftLog + t * (rightLog - leftLog))
            return Int(min(ceiling, max(1, rank)).rounded())
        }
        return Int(ceiling)
    }

    /// Vollständige Auswertung inklusive Bootstrap-Bereich.
    public static func read(answers: [SoundingAnswer], stock: SoundingStock, resamples: Int = SoundingScore.resamples) -> SoundingReading {
        let bandCount = stock.bands.count
        let counts = tally(answers, bandCount: bandCount)
        let main = profile(tally: counts)
        let pointValue = vocabulary(shares: main.smoothed, stock: stock)
        let point = min(stock.universe, hundreds(pointValue))

        // Bootstrap: Antworten je Band und Pseudowörter mit Zurücklegen ziehen.
        var perBand: [[Bool]] = Array(repeating: [], count: bandCount)
        var fakes: [Bool] = []
        for answer in answers {
            if let band = answer.item.band {
                if band >= 0 && band < bandCount { perBand[band].append(answer.known) }
            } else {
                fakes.append(answer.known)
            }
        }
        var rng = Plumb64(seed: seed(for: answers))
        var samples: [Double] = []
        samples.reserveCapacity(resamples)
        for _ in 0..<max(0, resamples) {
            var drawn = AnswerSheet(bandYes: [], bandTotal: [], fakeYes: 0, fakeTotal: fakes.count)
            for flags in perBand {
                drawn.bandTotal.append(flags.count)
                drawn.bandYes.append(resampleYes(flags, rng: &rng))
            }
            drawn.fakeYes = resampleYes(fakes, rng: &rng)
            samples.append(vocabulary(shares: profile(tally: drawn).smoothed, stock: stock))
        }
        samples.sort()
        let low = min(point, hundreds(percentile(samples, 0.05, fallback: pointValue)))
        let high = max(point, min(stock.universe, hundreds(percentile(samples, 0.95, fallback: pointValue))))

        let trust: SoundingReading.Trust
        if main.guess > voidAbove {
            trust = .void
        } else if main.guess > shakyAbove {
            trust = .shaky
        } else {
            trust = .solid
        }
        return SoundingReading(trust: trust, guessRate: main.guess, shares: main.smoothed, estimate: point,
                               low: max(0, low), high: high, edgeRank: edgeRank(shares: main.smoothed, stock: stock),
                               universe: stock.universe, itemCount: answers.count)
    }

    static func resampleYes(_ flags: [Bool], rng: inout Plumb64) -> Int {
        guard !flags.isEmpty else { return 0 }
        var yes = 0
        for _ in flags.indices {
            let pick = rng.below(flags.count)
            if flags[pick] { yes += 1 }
        }
        return yes
    }

    /// Linear interpolierendes Perzentil einer sortierten Liste.
    static func percentile(_ sorted: [Double], _ fraction: Double, fallback: Double) -> Double {
        guard !sorted.isEmpty else { return fallback }
        let position = fraction * Double(sorted.count - 1)
        let lower = Int(position.rounded(.down))
        let upper = min(sorted.count - 1, lower + 1)
        let weight = position - Double(lower)
        return sorted[lower] * (1 - weight) + sorted[upper] * weight
    }

    /// Gleiche Antworten → gleicher Bootstrap (deterministisch).
    static func seed(for answers: [SoundingAnswer]) -> UInt64 {
        let trace = answers.map { "\($0.item.band.map(String.init) ?? "p")|\($0.item.text)|\($0.known ? 1 : 0)" }
        return Plumb64.fingerprint(trace.joined(separator: ";"))
    }
}
