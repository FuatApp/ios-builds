import Foundation
import SwiftData
import SwiftUI
import UIKit
import GebaerdeCore

/// Eine Übungsrunde: Warteschlange von Buchstaben, Kamera-Feed → Coach → Rückmeldung.
/// Bestätigt wird erst nach 0,6 s stabil richtiger Form (SPEC Abschnitt 2).
@MainActor
final class PracticeSession: ObservableObject {
    enum CoachPhase: Equatable {
        case waitingForHand
        case adjusting
        case holding
        case confirmed
        case finished
    }

    static let holdSeconds = 0.6
    static let hintMinSeconds = 1.0
    static let flatAdvanceSeconds = 0.8
    static let missAfterSeconds = 8.0

    @Published private(set) var phase: CoachPhase = .waitingForHand
    @Published private(set) var index = 0
    /// Ähnlichkeit 0…1 (geglättet) für den Ring.
    @Published private(set) var ring: Double = 0
    @Published private(set) var holdProgress: Double = 0
    @Published private(set) var hint: String?
    @Published private(set) var looksLike: String?
    @Published private(set) var hand: TrackedHand?
    @Published private(set) var cameraUnavailable = false
    @Published private(set) var confirmed: [LetterTemplate] = []

    let queue: [LetterTemplate]
    /// Buchstabierte Zeichen (Buchstabier-Modus), sonst leer.
    let spelled: [String]
    let feed: HandFeed
    private let coach: Coach
    private let context: ModelContext

    private var holdStart: Date?
    private var hintSince = Date.distantPast
    private var motionBuffer: [(time: Date, hand: HandObservation)] = []
    private var lastMotionCheck = Date.distantPast
    private var reliableSeconds = 0.0
    private var lastFrame: Date?
    private var lastLooksLike: String?
    private var leftTargetAfterConfirm = false
    private var flatSince: Date?
    private var autoAdvanceTask: Task<Void, Never>?

    /// Wird nach jeder Bestätigung aufgerufen (Paywall-Auslöser in der Ansicht).
    var onConfirmed: ((LetterTemplate) -> Void)?

    init(queue: [LetterTemplate], spelled: [String] = [], coach: Coach, feed: HandFeed, context: ModelContext) {
        self.queue = queue
        self.spelled = spelled
        self.coach = coach
        self.feed = feed
        self.context = context
    }

    var current: LetterTemplate? { index < queue.count ? queue[index] : nil }
    var isSpelling: Bool { !spelled.isEmpty }

    func begin() {
        feed.onHand = { [weak self] hand in self?.receive(hand) }
        feed.onUnavailable = { [weak self] in self?.cameraUnavailable = true }
        feed.start()
        focusCurrent()
    }

    func end() {
        autoAdvanceTask?.cancel()
        registerMissIfNeeded()
        feed.stop()
        feed.onHand = nil
        feed.onUnavailable = nil
    }

    func advance() {
        autoAdvanceTask?.cancel()
        guard phase != .finished else { return }
        index += 1
        resetLetterState()
        if index >= queue.count {
            phase = .finished
            feed.stop()
        } else {
            focusCurrent()
        }
    }

    func skip() {
        registerMissIfNeeded(force: true)
        advance()
    }

    // MARK: - Verarbeitung

    private func focusCurrent() {
        guard let t = current else { return }
        feed.focus(alphabet: t.alphabet, glyph: t.glyph)
    }

    private func resetLetterState() {
        phase = .waitingForHand
        ring = 0
        holdProgress = 0
        hint = nil
        looksLike = nil
        holdStart = nil
        motionBuffer.removeAll()
        reliableSeconds = 0
        lastFrame = nil
        lastLooksLike = nil
        leftTargetAfterConfirm = false
        flatSince = nil
    }

    private func receive(_ tracked: TrackedHand?) {
        hand = tracked
        guard let target = current, phase != .finished else { return }
        let now = Date()

        guard let tracked else {
            if target.isMotion, phase != .confirmed {
                evaluateMotion(target, now: now, force: true)
                motionBuffer.removeAll()
            }
            if phase != .confirmed {
                phase = .waitingForHand
                holdStart = nil
                holdProgress = 0
                ring *= 0.7
            }
            lastFrame = nil
            return
        }

        if let last = lastFrame, tracked.observation.isReliable() {
            reliableSeconds += min(now.timeIntervalSince(last), 0.2)
        }
        lastFrame = now

        if phase == .confirmed {
            watchAdvanceGesture(tracked.observation, target: target, now: now)
            return
        }
        if target.isMotion {
            motionBuffer.append((now, tracked.observation))
            motionBuffer.removeAll { now.timeIntervalSince($0.time) > 2.4 }
            evaluateMotion(target, now: now, force: false)
            return
        }

        let verdict = coach.check(tracked.observation, target: target.glyph)
        ring = ring * 0.6 + verdict.score * 0.4
        switch verdict.state {
        case .noReliableHand:
            phase = .waitingForHand
            holdStart = nil
            holdProgress = 0
            setHint(String(localized: "practice.hint.visibility"), now: now, force: true)
        case .correct:
            let start = holdStart ?? now
            holdStart = start
            phase = .holding
            holdProgress = min(1, now.timeIntervalSince(start) / Self.holdSeconds)
            if now.timeIntervalSince(start) >= Self.holdSeconds {
                confirm(target)
            }
        case .adjust:
            holdStart = nil
            holdProgress = 0
            phase = .adjusting
            if let first = verdict.hints.first {
                setHint(Lang.pick(de: first.de, en: first.en), now: now, force: false)
            }
            looksLike = verdict.looksLike
            if let l = verdict.looksLike { lastLooksLike = l }
        }
    }

    /// Genau ein Hinweis zur Zeit; er bleibt mindestens eine Sekunde stehen (kein Flackern).
    private func setHint(_ text: String, now: Date, force: Bool) {
        guard text != hint else { return }
        if force || hint == nil || now.timeIntervalSince(hintSince) >= Self.hintMinSeconds {
            hint = text
            hintSince = now
        }
    }

    private func evaluateMotion(_ target: LetterTemplate, now: Date, force: Bool) {
        guard force || now.timeIntervalSince(lastMotionCheck) >= 0.3 else { return }
        lastMotionCheck = now
        var best: CoachVerdict?
        for window in [1.0, 1.5, 2.0, 2.4] {
            let frames = motionBuffer.filter { now.timeIntervalSince($0.time) <= window }.map { $0.hand }
            guard frames.count >= 8 else { continue }
            let v = coach.check(frames, target: target.glyph)
            if v.state == .correct {
                confirm(target)
                return
            }
            if v.state != .noReliableHand, v.score > (best?.score ?? -1) { best = v }
        }
        if let best {
            phase = .adjusting
            ring = ring * 0.5 + best.score * 0.5
            if let first = best.hints.first {
                setHint(Lang.pick(de: first.de, en: first.en), now: now, force: false)
            }
        } else if motionBuffer.count < 8 {
            phase = .waitingForHand
        }
    }

    private func confirm(_ target: LetterTemplate) {
        phase = .confirmed
        ring = 1
        holdProgress = 1
        hint = nil
        looksLike = nil
        Ledger.success(target, in: context)
        confirmed.append(target)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        AccessibilityNotification.Announcement(String(localized: "practice.state.correct")).post()
        onConfirmed?(target)

        // Buchstabieren: sichere Buchstaben gehen ohne Zwischenschritt weiter (Tempo steigt).
        if isSpelling, Ledger.record(target, in: context).level >= 3 {
            autoAdvanceTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 450_000_000)
                guard !Task.isCancelled else { return }
                self?.advance()
            }
        }
    }

    /// „Weiter“ per Geste: nach dem Treffer die Form lösen und die Hand kurz flach halten.
    private func watchAdvanceGesture(_ observation: HandObservation, target: LetterTemplate, now: Date) {
        if !leftTargetAfterConfirm {
            if coach.check(observation, target: target.glyph).state != .correct { leftTargetAfterConfirm = true }
            return
        }
        guard let f = FeatureExtractor.features(observation, calibration: coach.calibration) else {
            flatSince = nil
            return
        }
        let flat = Finger.allCases.allSatisfy { f[Feature.curl($0)] < 0.25 }
            && f[.spreadIM] < 0.35 && f[.spreadMR] < 0.35 && f[.spreadRL] < 0.35
        if flat {
            let start = flatSince ?? now
            flatSince = start
            if now.timeIntervalSince(start) >= Self.flatAdvanceSeconds { advance() }
        } else {
            flatSince = nil
        }
    }

    private func registerMissIfNeeded(force: Bool = false) {
        guard let t = current, phase != .confirmed, phase != .finished else { return }
        // Überspringen zählt nur als Fehlversuch, wenn wirklich geübt wurde.
        guard reliableSeconds >= (force ? 2 : Self.missAfterSeconds) else { return }
        Ledger.miss(t, confusedWith: lastLooksLike, in: context)
        reliableSeconds = 0
    }
}
