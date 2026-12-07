import SwiftUI
import KrempelCore

/// Animierte Zahlenkette: Grundwert → Akt → Zustand → Boni → Multiplikatoren → Endwert.
/// Jede Stufe erscheint nacheinander; mit „Bewegung reduzieren“ sofort alle.
struct ChainView: View {
    @EnvironmentObject private var session: GameSession
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let steps: [ChainStep]
    @State private var shown = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                if index < shown {
                    row(step)
                        .transition(.asymmetric(insertion: .move(edge: .leading).combined(with: .opacity),
                                                removal: .opacity))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: steps) {
            await reveal()
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("chain.root")
    }

    private func reveal() async {
        if reduceMotion || session.switches.automated {
            shown = steps.count
            return
        }
        shown = 0
        for i in 1 ... max(steps.count, 1) {
            try? await Task.sleep(nanoseconds: 180_000_000)
            if Task.isCancelled { return }
            withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) { shown = i }
            if i == steps.count { session.feedback.play(.register) } else { session.feedback.tap() }
        }
    }

    private func row(_ step: ChainStep) -> some View {
        HStack(spacing: 8) {
            Text(label(step))
                .font(.body)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
            Spacer(minLength: 6)
            Text(operand(step))
                .font(Fleamark.pixel(18, relativeTo: .body))
                .foregroundStyle(color(step))
                .monospacedDigit()
            Text(step.valueAfter.grouped)
                .font(Fleamark.pixel(step.kind == .final ? 24 : 18, relativeTo: .body))
                .monospacedDigit()
                .frame(minWidth: 56, alignment: .trailing)
        }
        .padding(.vertical, 2)
        .padding(.horizontal, 6)
        .background(step.kind == .final ? Fleamark.awningCream : Color.clear)
    }

    private func operand(_ step: ChainStep) -> String {
        switch step.kind {
        case .base: return ""
        case .final: return "="
        case .bonus, .boost: return step.amount >= 0 ? "+\(step.amount) %" : "\(step.amount) %"
        case .act, .condition, .mult: return factorText(step.amount)
        }
    }

    private func color(_ step: ChainStep) -> Color {
        switch step.kind {
        case .bonus, .boost: return step.amount >= 0 ? Fleamark.moss : Fleamark.awning
        case .mult, .condition, .act: return step.amount >= 100 ? Fleamark.moss : Fleamark.awning
        default: return Fleamark.ink
        }
    }

    private func label(_ step: ChainStep) -> String {
        switch step.kind {
        case .base: return String(localized: "chain.base")
        case .act: return String(localized: "chain.act")
        case .final: return String(localized: "chain.final")
        case .condition:
            if let c = Condition(rawValue: step.source) { return session.conditionName(c) }
            return String(localized: "chain.condition")
        default:
            return ChainSource.name(step.source, session: session)
        }
    }
}

/// Lesbare Namen für Regel-IDs und Kuriositäten in der Zahlenkette.
enum ChainSource {
    @MainActor
    static func name(_ source: String, session: GameSession) -> String {
        if let curio = session.curioDef(source) { return curio.name(session.lang) }
        switch source {
        case "rule.vinylRow": return String(localized: "rule.vinylRow")
        case "rule.porcelain": return String(localized: "rule.porcelain")
        case "rule.toysFront": return String(localized: "rule.toysFront")
        case "rule.tools": return String(localized: "rule.tools")
        case "rule.clockCalm": return String(localized: "rule.clockCalm")
        case "rule.artWall": return String(localized: "rule.artWall")
        case "rule.artKitsch": return String(localized: "rule.artKitsch")
        case "rule.kitsch": return String(localized: "rule.kitsch")
        case "rule.books": return String(localized: "rule.books")
        default:
            if let c = Condition(rawValue: source) { return session.conditionName(c) }
            return source
        }
    }
}
