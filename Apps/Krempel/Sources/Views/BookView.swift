import SwiftUI
import KrempelCore

/// Sammelbuch: Stempel je gefundenem Stück, Statistik, Stand-Ausbauten, Tageslauf-Ergebnisse.
/// Banner (nur Gratis) unten wie auf dem Start.
struct BookView: View {
    @EnvironmentObject private var session: GameSession
    @EnvironmentObject private var shop: ProShop

    var body: some View {
        VStack(spacing: 0) {
            AwningStripe()
            HStack {
                Button {
                    session.route = .start
                } label: {
                    Label("plain.back", systemImage: "chevron.left")
                        .font(.headline)
                }
                .accessibilityIdentifier("book.back")
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("book.title")
                        .font(Fleamark.pixel(30, relativeTo: .title))
                    stats
                    upgrades
                    daily
                    ForEach(session.catalog.tags, id: \.id) { tag in
                        tagSection(tag)
                    }
                }
                .padding(16)
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
            }
            CrierPost(venue: .album)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("book.root")
    }

    private var stats: some View {
        let meta = session.meta
        return VStack(alignment: .leading, spacing: 6) {
            row("book.stamps", "\(meta.stamps.count)/\(session.catalog.items.count)")
            row("book.runs", meta.runs.grouped)
            row("book.wins", meta.wins.grouped)
            row("book.bestAct", "\(meta.bestAct)")
            row("book.bestEarned", meta.bestEarned.grouped)
            row("book.difficulty", "\(meta.difficultyUnlocked)")
        }
        .plank()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("book.stats")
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

    private var upgrades: some View {
        let unlocked = Set(session.meta.unlockedUpgrades(catalog: session.catalog))
        return VStack(alignment: .leading, spacing: 8) {
            Text("book.upgrades")
                .font(.headline)
            ForEach(session.catalog.upgrades) { up in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: unlocked.contains(up.id) ? "checkmark.seal.fill" : "lock.fill")
                        .foregroundStyle(unlocked.contains(up.id) ? Fleamark.moss : Fleamark.inkSoft)
                        .font(.title3)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(up.name(session.lang))
                            .font(.headline)
                        Text(up.desc(session.lang))
                            .font(.subheadline)
                            .foregroundStyle(Fleamark.inkSoft)
                        if !unlocked.contains(up.id) {
                            Text(String(format: String(localized: "book.upgrade.need"), up.stamps))
                                .font(.subheadline)
                                .foregroundStyle(Fleamark.inkSoft)
                        }
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .plank(Fleamark.paperDeep)
    }

    @ViewBuilder
    private var daily: some View {
        let results = session.meta.dailyResults.sorted { $0.key > $1.key }.prefix(10)
        VStack(alignment: .leading, spacing: 6) {
            Text("book.daily")
                .font(.headline)
            if results.isEmpty {
                Text(LocalizedStringKey(shop.proInHand ? "book.daily.none" : "book.daily.pro"))
                    .font(.subheadline)
                    .foregroundStyle(Fleamark.inkSoft)
            } else {
                ForEach(Array(results), id: \.key) { key, result in
                    HStack {
                        Text(verbatim: Self.dayLabel(key))
                            .font(.body)
                        Spacer()
                        Text(String(format: String(localized: "book.daily.act"), result.act))
                            .font(.subheadline)
                            .foregroundStyle(Fleamark.inkSoft)
                        CoinLabel(amount: result.earned, size: 18)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .plank()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("book.daily")
    }

    /// "20261207" → lokales Datum.
    static func dayLabel(_ key: String) -> String {
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.dateFormat = "yyyyMMdd"
        guard let date = parser.date(from: key) else { return key }
        return date.formatted(date: .abbreviated, time: .omitted)
    }

    private func tagSection(_ tag: TagDef) -> some View {
        let items = session.catalog.items.filter { $0.tag == tag.id }
        let found = items.filter { session.meta.stamps.contains($0.id) }.count
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(tag.name(session.lang))
                    .font(Fleamark.pixel(22, relativeTo: .title3))
                Spacer()
                Text(verbatim: "\(found)/\(items.count)")
                    .font(Fleamark.pixel(18, relativeTo: .headline))
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], spacing: 8) {
                ForEach(items) { item in
                    stampTile(item)
                }
            }
        }
        .plank()
    }

    private func stampTile(_ item: ItemDef) -> some View {
        let stamped = session.meta.stamps.contains(item.id)
        let collectible = UnlockRules.itemCollectible(item, pro: shop.proInHand)
        return VStack(spacing: 4) {
            ZStack(alignment: .bottomTrailing) {
                PixelArt(ArtName.item(item), size: 48, tint: Fleamark.tagColor(item.tag), letter: item.name(session.lang))
                    .opacity(stamped ? 1 : 0.18)
                if stamped {
                    PixelArt("ui-stamp", size: 22, tint: Fleamark.awning, letter: "✓")
                        .rotationEffect(.degrees(-12))
                }
            }
            Text(stamped ? item.name(session.lang) : "???")
                .font(.subheadline)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.85)
            if !stamped && !collectible {
                Text("book.proItem")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Fleamark.awning)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 110)
        .padding(4)
        .background(stamped ? Fleamark.awningCream : Fleamark.paperDeep)
        .overlay(Rectangle().strokeBorder(Fleamark.woodDark, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}
