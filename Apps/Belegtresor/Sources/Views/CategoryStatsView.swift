import SwiftUI
import StudioKit

/// Kategorien-Statistik (Pro): pro Kategorie Symbol, Anzahl, Preissumme und ein einfacher
/// horizontaler Balken (pure SwiftUI-`Rectangle`, kein Charts-Framework).
/// Free-Nutzer sehen die Karte geblurrt mit Freischalten-Overlay → Tap öffnet die Paywall.
struct CategoryStatsView: View {
    @Environment(SubscriptionManager.self) private var subs
    @Environment(\.appConfig) private var config

    let items: [PurchaseItem]

    @State private var showPaywall = false

    var body: some View {
        VStack(alignment: .leading, spacing: StudioSpacing.sm) {
            Text("stats.title")
                .font(.studioHeadline)
                .frame(maxWidth: .infinity, alignment: .leading)
            card
        }
        .paywall(isPresented: $showPaywall)
    }

    @ViewBuilder
    private var card: some View {
        if subs.isPro {
            statsCard
        } else {
            Button {
                showPaywall = true
            } label: {
                statsCard
                    .redacted(reason: .placeholder)
                    .blur(radius: 3)
                    .overlay {
                        VStack(spacing: StudioSpacing.xs) {
                            Image(systemName: "lock.fill")
                            Text("stats.locked")
                                .font(.studioCaption.weight(.semibold))
                        }
                        .foregroundStyle(config.accent)
                    }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("stats.locked")
        }
    }

    private var statsCard: some View {
        StudioCard {
            VStack(alignment: .leading, spacing: StudioSpacing.md) {
                if rows.isEmpty {
                    Text("stats.empty")
                        .font(.studioCaption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(rows, id: \.category.id) { row in
                        statRow(row)
                    }
                }
            }
        }
    }

    private func statRow(_ row: CategoryStat) -> some View {
        VStack(alignment: .leading, spacing: StudioSpacing.xs) {
            HStack {
                Label(LocalizedStringKey(row.category.titleKey),
                      systemImage: row.category.symbol)
                    .font(.studioCaption)
                Spacer()
                Text("stats.count \(row.count)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text(formattedCurrency(row.total))
                    .font(.studioCaption.weight(.semibold))
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Rectangle()
                        .fill(config.accent.opacity(0.12))
                    Rectangle()
                        .fill(config.accent)
                        .frame(width: geo.size.width * row.fraction)
                }
            }
            .frame(height: 6)
            .clipShape(Capsule())
        }
    }

    // MARK: - Daten

    private struct CategoryStat {
        let category: PurchaseCategory
        let count: Int
        let total: Decimal
        let fraction: CGFloat
    }

    private var rows: [CategoryStat] {
        var totals: [PurchaseCategory: (count: Int, total: Decimal)] = [:]
        for item in items {
            let entry = totals[item.category] ?? (0, 0)
            totals[item.category] = (entry.count + 1, entry.total + item.price)
        }
        let maxTotal = totals.values.map(\.total).max() ?? 0
        let maxDouble = NSDecimalNumber(decimal: maxTotal).doubleValue
        return PurchaseCategory.allCases.compactMap { category in
            guard let entry = totals[category] else { return nil }
            let fraction: CGFloat
            if maxDouble > 0 {
                let totalDouble = NSDecimalNumber(decimal: entry.total).doubleValue
                fraction = CGFloat(min(max(totalDouble / maxDouble, 0), 1))
            } else {
                fraction = 0
            }
            return CategoryStat(category: category, count: entry.count,
                                total: entry.total, fraction: fraction)
        }
    }
}
