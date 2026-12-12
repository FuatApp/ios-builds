import Foundation
import JarCore
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Worüber der Begleiter Bescheid weiß, ohne dass etwas das Gerät verlässt.
struct BuddyContext: Equatable {
    var vice: Vice
    var dayNumber: Int
    var length: Int
    var kept: Int
    var slips: Int
    var german: Bool
}

/// Eine Stimme des Begleiters: das Sprachmodell auf dem Gerät oder der eigene Leitfaden.
@MainActor
protocol BuddyVoice: AnyObject {
    var onDevice: Bool { get }
    func reply(to message: String, context: BuddyContext) async -> String
}

/// Leitfaden ohne Modell: Thema erkennen (TopicSorter), passende Antwort aus den Strings wählen.
/// Wechselt zwischen drei Fassungen je Thema, damit es nicht wie ein Automat klingt.
@MainActor
final class GuideVoice: BuddyVoice {
    let onDevice = false
    private var turns: [Topic: Int] = [:]

    func reply(to message: String, context: BuddyContext) async -> String {
        let topic = TopicSorter.sort(message)
        return GuideVoice.line(for: topic, turn: next(for: topic), context: context)
    }

    private func next(for topic: Topic) -> Int {
        let turn = turns[topic, default: 0]
        turns[topic] = turn + 1
        return turn % 3
    }

    static func line(for topic: Topic, turn: Int, context: BuddyContext) -> String {
        let template = Phrase.lookup("guide.\(topic.rawValue).\(turn + 1)")
        return template
            .replacingOccurrences(of: "{day}", with: String(max(1, context.dayNumber)))
            .replacingOccurrences(of: "{kept}", with: String(context.kept))
            .replacingOccurrences(of: "{thing}", with: Phrase.lookup("vice.\(context.vice.rawValue).thing"))
    }
}

#if canImport(FoundationModels)
/// Apple Foundation Models auf dem Gerät (iOS 26, Apple Intelligence an). Kein Netzwerk, keine Kosten je Nachricht.
/// Jede Sitzung kennt nur den heutigen Stand; bei Fehlern (Sprache, Schutzregel, Kontext voll) übernimmt der Leitfaden.
@available(iOS 26.0, *)
@MainActor
final class DeviceVoice: BuddyVoice {
    let onDevice = true
    private var session: LanguageModelSession?
    private var sessionKey = ""
    private let fallback = GuideVoice()

    static var ready: Bool { SystemLanguageModel.default.isAvailable }

    func reply(to message: String, context: BuddyContext) async -> String {
        let key = "\(context.vice.rawValue)-\(context.dayNumber)-\(context.german)"
        if session == nil || sessionKey != key {
            session = LanguageModelSession(instructions: DeviceVoice.instructions(for: context))
            sessionKey = key
        }
        guard let session, !session.isResponding else { return await fallback.reply(to: message, context: context) }
        do {
            let answer = try await session.respond(to: message, options: GenerationOptions(temperature: 0.7, maximumResponseTokens: 180))
            let text = answer.content.trimmingCharacters(in: .whitespacesAndNewlines)
            if text.isEmpty { return await fallback.reply(to: message, context: context) }
            return text
        } catch {
            // Kontext voll oder Schutzregel: neue Sitzung beim nächsten Mal, jetzt der Leitfaden.
            self.session = nil
            return await fallback.reply(to: message, context: context)
        }
    }

    static func instructions(for context: BuddyContext) -> String {
        let thing: String
        switch context.vice {
        case .sugar: thing = "added sugar and sweets"
        case .alcohol: thing = "alcohol"
        case .scrolling: thing = "endless scrolling on the phone"
        case .custom: thing = "a habit they chose"
        }
        return """
        You are Skipjar's buddy: a warm, brief, practical friend for someone taking a break from \(thing). \
        They are on day \(context.dayNumber) of \(context.length), with \(context.kept) days kept and \(context.slips) slips. \
        Reply in \(context.german ? "German, using du" : "English"), in at most 3 short sentences. \
        Offer one concrete thing to do in the next 10 minutes (water, a walk, a breathing wave, texting a friend in the round). \
        Never shame. A slip is data, not failure. \
        Do not give medical, nutritional or diagnostic advice, do not promise health effects, and do not mention calories or weight. \
        If the person mentions physical withdrawal symptoms, self-harm or crisis, tell them to contact a doctor or emergency services right away.
        """
    }
}
#endif

/// Wählt die Stimme: Modell nur, wenn das Gerät es kann und kein Testlauf läuft.
@MainActor
enum BuddyCasting {
    static func voice(rehearsal: Bool) -> BuddyVoice {
        #if canImport(FoundationModels)
        if !rehearsal, #available(iOS 26.0, *), DeviceVoice.ready {
            return DeviceVoice()
        }
        #endif
        return GuideVoice()
    }
}
