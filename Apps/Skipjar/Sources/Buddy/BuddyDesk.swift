import Foundation
import JarCore
import Observation

/// Eine Zeile im Gespräch.
struct ChatLine: Identifiable, Equatable {
    enum Speaker: Equatable { case me, buddy, safety }
    let id = UUID()
    let speaker: Speaker
    let text: String
}

/// Gespräch mit dem Begleiter. Die Sicherheitsweiche läuft vor jeder Stimme; das Gespräch selbst wird nicht
/// gespeichert (nur die Zahl der Nachrichten für die Gratis-Grenze).
@MainActor
@Observable
final class BuddyDesk {
    private(set) var lines: [ChatLine] = []
    private(set) var thinking = false
    /// Hilfe-Seite soll sich öffnen (Krise oder Entzugszeichen erkannt).
    var helpRequested = false

    @ObservationIgnored let voice: BuddyVoice

    init(voice: BuddyVoice) {
        self.voice = voice
    }

    var onDevice: Bool { voice.onDevice }

    enum SendResult: Equatable { case answered, blocked, limit, empty }

    /// Schickt eine Nachricht. `left` = verbleibende Gratis-Nachrichten (nil = Pro).
    func send(_ raw: String, context: BuddyContext, left: Int?, counted: () -> Void) async -> SendResult {
        let message = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !message.isEmpty, !thinking else { return .empty }
        let topic = TopicSorter.sort(message)
        lines.append(ChatLine(speaker: .me, text: message))
        if topic.needsHelpLines {
            lines.append(ChatLine(speaker: .safety, text: Phrase.lookup(topic == .crisis ? "buddy.safety.crisis" : "buddy.safety.withdrawal")))
            helpRequested = true
            return .blocked
        }
        if let left, left <= 0 {
            lines.append(ChatLine(speaker: .buddy, text: Phrase.lookup("buddy.limit.reached")))
            return .limit
        }
        counted()
        thinking = true
        let answer = await voice.reply(to: message, context: context)
        thinking = false
        lines.append(ChatLine(speaker: .buddy, text: answer))
        return .answered
    }

    func clear() { lines.removeAll() }
}
