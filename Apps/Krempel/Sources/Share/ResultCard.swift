import SwiftUI
import UIKit
import KrempelCore

/// Was auf der Ergebniskarte steht, fertig übersetzt (reiner Wert, Tests/AppShareTests.swift).
struct CardFacts: Equatable {
    let headline: String
    let merchantId: String
    let merchantName: String
    /// „Stufe 1 · Akt 2, Tag 3“
    let detail: String
    let earned: Int
    let best: Treasure?
    let code: String
    /// Unterzeile unten: Aufforderung oder Ergebnis gegen das Ziel.
    let dare: String
    /// Text, der beim Teilen mitgeht (mit Link).
    let message: String
    let link: URL
    /// Kurzfassung für VoiceOver.
    let summary: String

    struct Treasure: Equatable {
        let itemId: String
        let art: [String]
        let name: String
        let line: String
    }

    /// Karte zu einem beendeten Lauf. `challenge`: die angenommene Herausforderung, falls dieser Lauf eine war.
    static func make(run: RunState, catalog: Catalog, lang: Lang, challenge: ChallengeLink?) -> CardFacts {
        let merchant = catalog.merchants.first(where: { $0.id == run.merchantId })
        let merchantName = merchant?.name(lang) ?? run.merchantId
        let link = ChallengeLink(run: run)
        let target = (challenge?.seed == run.seed) ? challenge?.target : nil

        let headline: String
        if let target {
            let key = ChallengeRules.beaten(earned: run.earned, target: target) ? "card.head.beaten" : "card.head.missed"
            headline = NSLocalizedString(key, comment: "")
        } else if run.daily {
            headline = String(localized: "card.head.daily")
        } else {
            headline = NSLocalizedString(outcomeKey(run), comment: "")
        }

        let detail = String(format: String(localized: "card.detail"), run.difficulty, run.act, run.day)

        var treasure: Treasure?
        if let best = run.bestSale, let def = catalog.items.first(where: { $0.id == best.itemId }) {
            let line = String(format: String(localized: "card.best.line"), conditionName(best.condition),
                              best.revenue.grouped)
            treasure = Treasure(itemId: def.id, art: ArtName.item(def), name: def.name(lang), line: line)
        }

        let dare: String
        if let target {
            dare = String(format: String(localized: "card.dare.vs"), target.grouped)
        } else {
            dare = String(localized: "card.dare")
        }
        let message = String(format: String(localized: "card.share.message"), run.earned.grouped,
                             link.webURL.absoluteString)
        let summary = String(format: String(localized: "card.a11y"), headline, run.earned.grouped,
                             treasure?.name ?? "–", link.code)
        return CardFacts(headline: headline, merchantId: run.merchantId, merchantName: merchantName, detail: detail,
                         earned: run.earned, best: treasure, code: link.code, dare: dare, message: message,
                         link: link.webURL, summary: summary)
    }

    private static func outcomeKey(_ run: RunState) -> String {
        switch run.outcome {
        case .paywall: return "end.title.paywall"
        case .evicted: return run.seasonWon ? "end.title.endless" : "end.title.evicted"
        case .won: return "end.title.won"
        case .abandoned: return "end.title.abandoned"
        case .none: return "end.title.evicted"
        }
    }

    private static func conditionName(_ c: Condition) -> String {
        switch c {
        case .chipped: return String(localized: "condition.chipped")
        case .good: return String(localized: "condition.good")
        case .mint: return String(localized: "condition.mint")
        }
    }
}

/// Die teilbare Karte im Stil des Spiels: Markise, Holzrahmen, Pixel-Sprites. 360 × 450 pt → 1080 × 1350 px
/// (4:5, passt in Story, Feed und Chat). App-Name nur dezent unten rechts.
struct ResultCard: View {
    let facts: CardFacts

    static let size = CGSize(width: 360, height: 450)
    static let scale: CGFloat = 3

    var body: some View {
        VStack(spacing: 0) {
            AwningStripe()
            VStack(spacing: 12) {
                Text(facts.headline)
                    .font(.custom("PixelifySans-Regular", fixedSize: 30))
                    .foregroundStyle(Fleamark.woodDark)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                    .padding(.top, 6)

                HStack(alignment: .center, spacing: 10) {
                    PixelArt(ArtName.merchant(facts.merchantId), size: 56, tint: Fleamark.awning,
                             letter: facts.merchantName)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(facts.merchantName)
                            .font(.system(size: 17, weight: .semibold))
                        Text(facts.detail)
                            .font(.system(size: 13))
                            .foregroundStyle(Fleamark.inkSoft)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    Spacer(minLength: 4)
                    VStack(alignment: .trailing, spacing: 0) {
                        HStack(spacing: 4) {
                            PixelArt("ui-coin", size: 20, tint: Fleamark.coin, letter: "T")
                            Text(facts.earned.grouped)
                                .font(.custom("PixelifySans-Regular", fixedSize: 30))
                                .monospacedDigit()
                                .lineLimit(1)
                                .minimumScaleFactor(0.5)
                        }
                        Text("card.earned")
                            .font(.system(size: 12))
                            .foregroundStyle(Fleamark.inkSoft)
                    }
                }
                .plank(Fleamark.paperDeep)

                treasure

                Spacer(minLength: 0)

                Text(facts.dare)
                    .font(.system(size: 15, weight: .semibold))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 8)

            HStack(alignment: .lastTextBaseline) {
                Text(facts.code)
                    .font(.custom("PixelifySans-Regular", fixedSize: 15))
                    .foregroundStyle(Fleamark.inkSoft)
                Spacer()
                // Wasserzeichen: dezent, nur der App-Name.
                Text(verbatim: "Krempel")
                    .font(.custom("PixelifySans-Regular", fixedSize: 15))
                    .foregroundStyle(Fleamark.woodDark.opacity(0.45))
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 12)
        }
        .foregroundStyle(Fleamark.ink)
        .frame(width: Self.size.width, height: Self.size.height)
        .background(Fleamark.paper)
        .overlay(Rectangle().strokeBorder(Fleamark.woodDark, lineWidth: 4))
        .environment(\.dynamicTypeSize, .large)
    }

    @ViewBuilder
    private var treasure: some View {
        if let best = facts.best {
            VStack(spacing: 6) {
                Text("card.best.title")
                    .font(.custom("PixelifySans-Regular", fixedSize: 18))
                    .foregroundStyle(Fleamark.awning)
                HStack(spacing: 12) {
                    PixelArt(best.art, size: 84, tint: Fleamark.wood, letter: best.name)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(best.name)
                            .font(.system(size: 18, weight: .bold))
                            .lineLimit(2)
                            .minimumScaleFactor(0.7)
                        Text(best.line)
                            .font(.system(size: 14))
                            .foregroundStyle(Fleamark.inkSoft)
                            .lineLimit(2)
                            .minimumScaleFactor(0.8)
                    }
                    Spacer(minLength: 0)
                }
            }
            .plank(Fleamark.awningCream)
        } else {
            VStack(spacing: 6) {
                PixelArt("ui-stamp", size: 64, tint: Fleamark.awning, letter: "K")
                Text("card.best.none")
                    .font(.system(size: 15))
                    .foregroundStyle(Fleamark.inkSoft)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .plank(Fleamark.awningCream)
        }
    }
}

/// Druckt die Karte als Bild (auf dem Gerät, nichts verlässt es, bis der Spieler selbst teilt).
@MainActor
enum CardPress {
    static func press(_ facts: CardFacts) -> UIImage? {
        let renderer = ImageRenderer(content: ResultCard(facts: facts))
        renderer.scale = ResultCard.scale
        renderer.isOpaque = true
        return renderer.uiImage
    }
}
