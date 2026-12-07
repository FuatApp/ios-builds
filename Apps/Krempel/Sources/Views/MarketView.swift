import SwiftUI
import KrempelCore

/// Markt: Kundschaft nacheinander, Feilsch-Karte (Annehmen / Nachlegen mit sichtbarem Absprung-% / Ablehnen)
/// und die Zahlenkette des gewünschten Stücks.
struct MarketView: View {
    @EnvironmentObject private var session: GameSession

    var body: some View {
        if let run = session.run {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("market.title")
                            .font(Fleamark.pixel(28, relativeTo: .title))
                        Spacer()
                        Text(String(format: String(localized: "market.progress"),
                                    min(run.visitCursor + 1, max(run.visits.count, 1)), run.visits.count))
                            .font(.subheadline)
                            .foregroundStyle(Fleamark.inkSoft)
                            .accessibilityIdentifier("market.progress")
                    }
                    if let sale = session.lastSale {
                        saleNote(sale)
                    }
                    if let quote = session.currentQuote {
                        haggleCard(quote, run: run)
                            .id(quote.visit.index)
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                    } else {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("market.closing")
                                .font(.headline)
                            Text(String(format: String(localized: "market.today"),
                                        run.today.revenue.grouped, run.today.sold))
                                .font(.body)
                        }
                        .plank()
                    }
                    Button {
                        session.closeMarket()
                    } label: {
                        Text(LocalizedStringKey(session.currentQuote == nil ? "market.close" : "market.closeEarly"))
                    }
                    .buttonStyle(session.currentQuote == nil ? SignButtonStyle() : SignButtonStyle(fill: Fleamark.paperDeep, text: Fleamark.ink))
                    .accessibilityIdentifier("market.close")
                }
                .padding(16)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
                .animation(.easeOut(duration: 0.25), value: run.visitCursor)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("market.root")
        }
    }

    private func saleNote(_ sale: SaleResult) -> some View {
        HStack(spacing: 8) {
            if sale.sold {
                PixelArt("ui-coin", size: 22, tint: Fleamark.coin, letter: "T")
                Text(String(format: String(localized: "market.sold"), sale.revenue.grouped))
                    .foregroundStyle(Fleamark.moss)
            } else if sale.walkedAway {
                Text("market.walked")
                    .foregroundStyle(Fleamark.awning)
            } else {
                Text("market.passed")
                    .foregroundStyle(Fleamark.inkSoft)
            }
        }
        .font(.headline)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("market.lastSale")
    }

    private func haggleCard(_ quote: VisitQuote, run: RunState) -> some View {
        let customer = session.customerDef(quote.visit.customerId)
        let piece: Owned? = quote.cell.flatMap { $0 < run.board.count ? run.board[$0] : nil }
        let def = piece.flatMap { session.item($0) }
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                PixelArt(ArtName.customer(quote.visit.customerId), size: 72, tint: Fleamark.slate,
                         letter: customer?.name(session.lang) ?? "?")
                VStack(alignment: .leading, spacing: 3) {
                    Text(customer?.name(session.lang) ?? quote.visit.customerId)
                        .font(Fleamark.pixel(22, relativeTo: .title3))
                    if let wish = quote.visit.wish {
                        Text(String(format: String(localized: "market.wish"), session.catalog.tagName(wish, session.lang)))
                            .font(.subheadline)
                    } else {
                        Text("market.wish.any")
                            .font(.subheadline)
                    }
                    HStack(spacing: 4) {
                        Text("market.budget")
                            .font(.subheadline)
                        CoinLabel(amount: quote.visit.budget, size: 18)
                    }
                }
            }
            if quote.cell == nil || def == nil {
                Text(wantedText(quote))
                    .font(.body)
                    .foregroundStyle(Fleamark.inkSoft)
                    .accessibilityIdentifier("market.nothing")
                Button {
                    session.respond(.decline)
                } label: {
                    Text("market.next")
                }
                .buttonStyle(.signQuiet)
                .accessibilityIdentifier("market.next")
            } else if let def {
                HStack(spacing: 10) {
                    PixelArt(ArtName.item(def), size: 52, tint: Fleamark.tagColor(def.tag), letter: def.name(session.lang))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(def.name(session.lang))
                            .font(.headline)
                        if let piece {
                            Text(verbatim: "\(session.catalog.tagName(def.tag, session.lang)) · \(session.conditionName(piece.condition))")
                                .font(.subheadline)
                                .foregroundStyle(Fleamark.inkSoft)
                        }
                    }
                }
                ChainView(steps: session.chain(forCell: quote.cell))
                    .plank(Fleamark.paperDeep)
                if quote.paysFull {
                    Text("market.paysFull")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Fleamark.moss)
                    Button {
                        session.respond(.accept)
                    } label: {
                        Text(String(format: String(localized: "market.sellFull"), quote.ask.grouped))
                    }
                    .buttonStyle(.signMoss)
                    .accessibilityIdentifier("market.accept")
                } else {
                    Button {
                        session.respond(.accept)
                    } label: {
                        Text(String(format: String(localized: "market.accept"), quote.offer.grouped))
                    }
                    .buttonStyle(.signMoss)
                    .accessibilityIdentifier("market.accept")

                    Button {
                        session.respond(.insist)
                    } label: {
                        VStack(spacing: 2) {
                            Text(String(format: String(localized: "market.insist"), quote.ask.grouped))
                            Text(String(format: String(localized: "market.walkChance"), quote.walk))
                                .font(.subheadline.weight(.bold))
                        }
                    }
                    .buttonStyle(.sign)
                    .accessibilityIdentifier("market.insist")

                    Button {
                        session.respond(.decline)
                    } label: {
                        Text("market.decline")
                    }
                    .buttonStyle(.signQuiet)
                    .accessibilityIdentifier("market.decline")
                }
            }
        }
        .plank()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("market.card")
    }

    private func wantedText(_ quote: VisitQuote) -> String {
        if let wish = quote.visit.wish {
            return String(format: String(localized: "market.wanted"), session.catalog.tagName(wish, session.lang))
        }
        return String(localized: "market.emptyStall")
    }
}
