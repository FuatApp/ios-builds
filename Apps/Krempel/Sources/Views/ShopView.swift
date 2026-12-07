import SwiftUI
import KrempelCore

/// Prozentanteile, die immer genau 100 ergeben (größter Rest bekommt die Rundungspunkte).
enum OddsMath {
    static func percents(_ weights: [Int]) -> [Int] {
        let total = weights.reduce(0, +)
        guard total > 0 else { return weights.map { _ in 0 } }
        var base = weights.map { $0 * 100 / total }
        let rest = 100 - base.reduce(0, +)
        let order = weights.indices.sorted { a, b in
            let ra = weights[a] * 100 % total, rb = weights[b] * 100 % total
            return ra == rb ? a < b : ra > rb
        }
        for i in 0 ..< max(rest, 0) where weights[order[i % order.count]] > 0 {
            base[order[i % order.count]] += 1
        }
        return base
    }
}

/// Einkauf: drei Kisten mit offenen Quoten, eine Versteigerung mit Siegchance, „Kisten nachfüllen“.
struct ShopView: View {
    @EnvironmentObject private var session: GameSession
    @EnvironmentObject private var shop: ProShop
    @EnvironmentObject private var desk: HoardingDesk
    @State private var bidAmount: Int = 0

    var body: some View {
        if let run = session.run {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("shop.title")
                        .font(Fleamark.pixel(28, relativeTo: .title))
                    Text("shop.hint")
                        .font(.subheadline)
                        .foregroundStyle(Fleamark.inkSoft)
                    ForEach(Array(run.offers.enumerated()), id: \.offset) { index, offer in
                        crateCard(index: index, offer: offer, cash: run.cash)
                    }
                    refillButton(run)
                    if let lot = run.auction {
                        auctionCard(lot: lot, cash: run.cash)
                    }
                    Button {
                        session.finishShopping()
                    } label: {
                        Text("shop.done")
                    }
                    .buttonStyle(.sign)
                    .accessibilityIdentifier("shop.done")
                }
                .padding(16)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("shop.root")
        }
    }

    // MARK: Kiste

    private func crateCard(index: Int, offer: CrateOffer, cash: Int) -> some View {
        let def = session.crateDef(offer.crateId)
        let affordable = cash >= offer.price && !offer.bought
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                PixelArt(ArtName.crate(offer.crateId), size: 64, tint: Fleamark.wood, letter: def?.name(session.lang) ?? "?")
                VStack(alignment: .leading, spacing: 2) {
                    Text(def?.name(session.lang) ?? offer.crateId)
                        .font(Fleamark.pixel(22, relativeTo: .title3))
                    if let def {
                        Text(String(format: String(localized: "shop.crate.count"), def.count))
                            .font(.subheadline)
                            .foregroundStyle(Fleamark.inkSoft)
                    }
                }
                Spacer(minLength: 4)
                CoinLabel(amount: offer.price, size: 24)
            }
            if let def {
                oddsRow(def)
            }
            Button {
                session.buyCrate(at: index)
            } label: {
                Text(LocalizedStringKey(offer.bought ? "shop.crate.bought" : "shop.crate.buy"))
            }
            .buttonStyle(SignButtonStyle(fill: affordable ? Fleamark.moss : Fleamark.paperDeep,
                                         text: affordable ? .white : Fleamark.inkSoft))
            .disabled(!affordable)
            .accessibilityIdentifier("shop.crate.\(index)")
        }
        .plank(offer.bought ? Fleamark.paperDeep : Fleamark.paper)
    }

    /// Offene Quoten: Kategorien und Seltenheit in Prozent.
    private func oddsRow(_ def: CrateDef) -> some View {
        let tagPct = OddsMath.percents(def.tagOdds.map(\.weight))
        let rarityPct = OddsMath.percents(def.rarityOdds.map(\.weight))
        return VStack(alignment: .leading, spacing: 6) {
            FlowRow(spacing: 6) {
                ForEach(Array(def.tagOdds.enumerated()), id: \.offset) { i, odds in
                    if odds.weight > 0 {
                        Text(verbatim: "\(session.catalog.tagName(odds.key, session.lang)) \(tagPct[i]) %")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Fleamark.tagColor(odds.key))
                    }
                }
            }
            FlowRow(spacing: 6) {
                ForEach(Array(def.rarityOdds.enumerated()), id: \.offset) { i, odds in
                    if odds.weight > 0 {
                        Text(verbatim: "\(rarityName(odds.key)) \(rarityPct[i]) %")
                            .font(.subheadline)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .overlay(Rectangle().strokeBorder(Fleamark.inkSoft, lineWidth: 1))
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("shop.odds")
    }

    private func rarityName(_ r: Rarity) -> String {
        switch r {
        case .common: return String(localized: "rarity.common")
        case .uncommon: return String(localized: "rarity.uncommon")
        case .rare: return String(localized: "rarity.rare")
        }
    }

    // MARK: Nachfüllen

    @ViewBuilder
    private func refillButton(_ run: RunState) -> some View {
        switch desk.refillOffer(shopping: run.phase == .shopping, rerollUsed: run.rerollUsed, pro: shop.isPro) {
        case .none:
            EmptyView()
        case .free:
            Button {
                session.reroll()
            } label: {
                Label("shop.refill", systemImage: "arrow.triangle.2.circlepath")
            }
            .buttonStyle(.signWood)
            .accessibilityIdentifier("shop.refill")
        case .video:
            Button {
                desk.playRewarded { granted in
                    if granted { session.reroll() }
                }
            } label: {
                VStack(spacing: 2) {
                    Label("shop.refill", systemImage: "play.rectangle")
                    Text("shop.refill.video")
                        .font(.subheadline)
                }
            }
            .buttonStyle(.signWood)
            .disabled(desk.presenting)
            .accessibilityIdentifier("shop.refill")
        }
    }

    // MARK: Versteigerung

    private func auctionCard(lot: AuctionLot, cash: Int) -> some View {
        let def = session.itemDef(lot.itemId)
        let maxBid = max(cash, 1)
        let bid = min(max(bidAmount == 0 ? min(cash, (lot.low + lot.high) / 2 + 1) : bidAmount, 1), maxBid)
        let chance = session.auctionChance(bid: bid)
        return VStack(alignment: .leading, spacing: 10) {
            Text("shop.auction")
                .font(Fleamark.pixel(22, relativeTo: .title3))
            HStack(spacing: 12) {
                if let def {
                    PixelArt(ArtName.item(def), size: 56, tint: Fleamark.tagColor(def.tag), letter: def.name(session.lang))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(def?.name(session.lang) ?? lot.itemId)
                        .font(.headline)
                    Text(verbatim: "\(session.conditionName(lot.condition)) · \(def.map { session.catalog.tagName($0.tag, session.lang) } ?? "")")
                        .font(.subheadline)
                        .foregroundStyle(Fleamark.inkSoft)
                    Text(String(format: String(localized: "shop.auction.value"), lot.value.grouped))
                        .font(.subheadline)
                }
            }
            Text(String(format: String(localized: "shop.auction.rival"), lot.low.grouped, lot.high.grouped))
                .font(.subheadline)
                .accessibilityIdentifier("shop.auction.rival")
            if lot.closed {
                Text(LocalizedStringKey(lot.won == true ? "shop.auction.won" : "shop.auction.lost"))
                    .font(.headline)
                    .foregroundStyle(lot.won == true ? Fleamark.moss : Fleamark.awning)
                    .accessibilityIdentifier("shop.auction.result")
            } else if cash < 1 {
                Text("shop.auction.broke")
                    .font(.subheadline)
            } else {
                HStack(spacing: 8) {
                    stepButton("−10", bid: bid, delta: -10, maxBid: maxBid)
                    stepButton("−1", bid: bid, delta: -1, maxBid: maxBid)
                    CoinLabel(amount: bid, size: 26)
                        .frame(maxWidth: .infinity)
                    stepButton("+1", bid: bid, delta: 1, maxBid: maxBid)
                    stepButton("+10", bid: bid, delta: 10, maxBid: maxBid)
                }
                Text(String(format: String(localized: "shop.auction.chance"), chance))
                    .font(Fleamark.pixel(20, relativeTo: .headline))
                    .foregroundStyle(chance >= 50 ? Fleamark.moss : Fleamark.awning)
                    .accessibilityIdentifier("shop.auction.chance")
                Button {
                    session.bid(bid)
                    bidAmount = 0
                } label: {
                    Text(String(format: String(localized: "shop.auction.bid"), bid.grouped))
                }
                .buttonStyle(.signWood)
                .accessibilityIdentifier("shop.auction.bid")
            }
        }
        .plank(Fleamark.awningCream)
    }

    private func stepButton(_ title: String, bid: Int, delta: Int, maxBid: Int) -> some View {
        Button {
            bidAmount = min(max(bid + delta, 1), maxBid)
        } label: {
            Text(title)
                .font(.headline)
                .frame(minWidth: 44, minHeight: 44)
        }
        .buttonStyle(.bordered)
        .tint(Fleamark.woodDark)
    }
}

/// Einfache Zeilen-Umbruch-Anordnung für Quoten-Chips.
struct FlowRow: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, lineHeight: CGFloat = 0, widest: CGFloat = 0
        for sub in subviews {
            let size = sub.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                y += lineHeight + spacing
                x = 0
                lineHeight = 0
            }
            x += size.width + spacing
            widest = max(widest, x - spacing)
            lineHeight = max(lineHeight, size.height)
        }
        return CGSize(width: proposal.width ?? widest, height: y + lineHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, lineHeight: CGFloat = 0
        for sub in subviews {
            let size = sub.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                y += lineHeight + spacing
                x = bounds.minX
                lineHeight = 0
            }
            sub.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            lineHeight = max(lineHeight, size.height)
        }
    }
}
