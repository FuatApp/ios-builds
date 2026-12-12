import SwiftUI
import KrempelCore

/// Laufende: Ergebnis, Gutschrift fürs Sammelbuch, Sofort-Neustart. Gratis nach bezahlter Akt-1-Miete:
/// Freischalt-Karte („Akt 2: neue Kisten, Miete …“) → Paywall. Einziger Ort für ein Vollbild.
/// 1.1: Ergebniskarte als Bild zum Teilen, mit Herausforderungs-Link (Sources/Share).
struct RunEndView: View {
    @EnvironmentObject private var session: GameSession
    @EnvironmentObject private var shop: ProShop
    @Environment(Crier.self) private var crier
    @State private var counted = false
    /// Gedruckte Ergebniskarte (einmal beim Erscheinen, auf dem Gerät).
    @State private var card: PrintedCard?

    private struct PrintedCard {
        let facts: CardFacts
        let image: Image
    }

    var body: some View {
        if let run = session.run {
            ScrollView {
                VStack(spacing: 16) {
                    PixelArt("ui-stamp", size: 72, tint: Fleamark.awning, letter: "K")
                    Text(LocalizedStringKey(titleKey(run)))
                        .font(Fleamark.pixel(32, relativeTo: .title))
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("end.title")
                    Text(LocalizedStringKey(bodyKey(run)))
                        .font(.body)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    results(run)
                    if UnlockRules.showsUnlockCard(outcome: run.outcome, pro: shop.proInHand) {
                        unlockCard(run)
                    }
                    shareCard
                    Button {
                        session.restart()
                    } label: {
                        Text("end.restart")
                    }
                    .buttonStyle(.sign)
                    .accessibilityIdentifier("end.restart")
                    Button {
                        session.closeEndedRun()
                    } label: {
                        Text("end.home")
                    }
                    .buttonStyle(.signQuiet)
                    .accessibilityIdentifier("end.home")
                }
                .padding(20)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("end.root")
            .onAppear {
                printCard()
                guard !counted else { return }
                counted = true
                session.feedback.play(.stamp)
                // Pausen-Takt des Marktschreiers (höchstens jeder 2. Lauf, ≥ 3 min Abstand). Nicht vor der Freischalt-Karte,
                // damit der Moment der Entscheidung nicht von einer Anzeige verdeckt wird.
                if !UnlockRules.showsUnlockCard(outcome: run.outcome, pro: shop.proInHand) {
                    crier.closingBell()
                }
            }
        }
    }

    private func titleKey(_ run: RunState) -> String {
        switch run.outcome {
        case .paywall: return "end.title.paywall"
        case .evicted: return run.seasonWon ? "end.title.endless" : "end.title.evicted"
        case .won: return "end.title.won"
        case .abandoned: return "end.title.abandoned"
        case .none: return "end.title.evicted"
        }
    }

    private func bodyKey(_ run: RunState) -> String {
        switch run.outcome {
        case .paywall: return "end.body.paywall"
        case .evicted: return "end.body.evicted"
        case .won: return "end.body.won"
        case .abandoned: return "end.body.abandoned"
        case .none: return "end.body.evicted"
        }
    }

    private func results(_ run: RunState) -> some View {
        VStack(spacing: 8) {
            row("end.earned", run.earned.grouped)
            row("end.reached", String(format: String(localized: "end.reached.value"), run.act, run.day))
            row("end.stamps", "\(session.meta.stamps.count)/\(session.catalog.items.count)")
            if run.daily {
                row("end.daily", String(localized: "end.daily.saved"))
            }
        }
        .plank()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("end.results")
    }

    private func row(_ key: LocalizedStringKey, _ value: String) -> some View {
        HStack {
            Text(key).font(.body)
            Spacer()
            Text(value)
                .font(Fleamark.pixel(20, relativeTo: .body))
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }

    private func printCard() {
        guard card == nil, let facts = session.cardFacts(), let ui = CardPress.press(facts) else { return }
        card = PrintedCard(facts: facts, image: Image(uiImage: ui))
    }

    /// Ergebniskarte: Vorschau und Teilen (Bild + Text mit Link). Nichts geht raus, bis der Spieler teilt.
    @ViewBuilder
    private var shareCard: some View {
        if let card {
            VStack(spacing: 12) {
                Text("end.share.title")
                    .font(Fleamark.pixel(22, relativeTo: .title3))
                card.image
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(ResultCard.size.width / ResultCard.size.height, contentMode: .fit)
                    .frame(maxWidth: 300)
                    .accessibilityElement()
                    .accessibilityLabel(card.facts.summary)
                    .accessibilityAddTraits(.isImage)
                    .accessibilityIdentifier("end.card")
                ShareLink(item: card.image,
                          subject: Text(card.facts.headline),
                          message: Text(card.facts.message),
                          preview: SharePreview(card.facts.headline, image: card.image)) {
                    Label("end.share.button", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.signMoss)
                .accessibilityIdentifier("end.share")
                Text("end.share.hint")
                    .font(.subheadline)
                    .foregroundStyle(Fleamark.inkSoft)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .plank(Fleamark.paperDeep)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("end.shareCard")
        }
    }

    /// Freischalt-Karte: Akt 1 geschafft, Akt 2 wartet.
    private func unlockCard(_ run: RunState) -> some View {
        let rent = UnlockRules.nextActRent(difficulty: run.difficulty, curios: run.curios, catalog: session.catalog)
        return VStack(alignment: .leading, spacing: 10) {
            Text("unlock.title")
                .font(Fleamark.pixel(24, relativeTo: .title2))
            Text(String(format: String(localized: "unlock.body"), rent.grouped))
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("unlock.rent")
            Text("unlock.keep")
                .font(.subheadline)
                .foregroundStyle(Fleamark.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                session.showPaywall = true
            } label: {
                Text("unlock.cta")
            }
            .buttonStyle(.signMoss)
            .accessibilityIdentifier("unlock.cta")
        }
        .plank(Fleamark.awningCream)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("unlock.card")
    }
}
