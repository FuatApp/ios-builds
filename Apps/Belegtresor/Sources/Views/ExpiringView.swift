import SwiftUI
import SwiftData
import StudioKit

/// Tab „Ablaufend": Gesamtwert-Karte mit Share-Button (free), Liste der in den nächsten
/// 90 Tagen ablaufenden Garantien, Zähler-Zeile und Kategorien-Statistik (Pro).
struct ExpiringView: View {
    @Environment(\.appConfig) private var config
    @Query(sort: \PurchaseItem.createdAt, order: .reverse) private var items: [PurchaseItem]

    private let calendar = Calendar.current

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: StudioSpacing.lg) {
                    protectedCard
                    expiringSection
                    countsRow
                    CategoryStatsView(items: Array(items))
                }
                .padding(StudioSpacing.lg)
            }
            // Werbeleiste unter der Übersicht; Beleg-Details werden darüber gepusht und zeigen keine.
            .safeAreaInset(edge: .bottom, spacing: 0) { ShowcaseWindow() }
            .navigationTitle("tab.expiring")
        }
    }

    // MARK: - Gesamtwert-Karte + Share (free — kostenlose Vermarktung)

    private var protectedCard: some View {
        StudioCard {
            VStack(alignment: .leading, spacing: StudioSpacing.sm) {
                Text("expiring.protected \(formattedCurrency(protectedValue))")
                    .font(.studioTitle)
                Text("vault.header.count \(activeWarrantyItems.count)")
                    .font(.studioCaption)
                    .foregroundStyle(.secondary)
                ShareCardButton {
                    ProtectedValueCard(protectedValue: protectedValue,
                                       activeCount: activeWarrantyItems.count)
                }
            }
        }
    }

    // MARK: - Läuft bald ab (nächste 90 Tage)

    @ViewBuilder
    private var expiringSection: some View {
        VStack(alignment: .leading, spacing: StudioSpacing.sm) {
            Text("vault.section.expiring")
                .font(.studioHeadline)
                .frame(maxWidth: .infinity, alignment: .leading)
            if expiringItems.isEmpty {
                StudioCard {
                    HStack(spacing: StudioSpacing.sm) {
                        Image(systemName: "checkmark.shield")
                            .foregroundStyle(.green)
                        Text("expiring.empty")
                            .font(.studioCaption)
                            .foregroundStyle(.secondary)
                    }
                }
            } else {
                ForEach(expiringItems) { item in
                    NavigationLink {
                        PurchaseDetailView(item: item)
                    } label: {
                        StudioCard { PurchaseRow(item: item) }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var countsRow: some View {
        VStack(spacing: StudioSpacing.xs) {
            Text("expiring.counts \(activeWarrantyItems.count) \(expiredCount)")
            if receiptOnlyCount > 0 {
                // Steuerbelege & Co.: verwahrt, aber ohne Frist — ehrlich getrennt ausgewiesen.
                Text("expiring.receiptOnly \(receiptOnlyCount)")
            }
        }
        .font(.studioCaption)
        .foregroundStyle(.secondary)
    }

    // MARK: - Daten

    /// Nur echte Garantien (aktiv/bald ablaufend) — Nur-Beleg-Einträge zählen hier nicht.
    private var activeWarrantyItems: [PurchaseItem] {
        items.filter {
            let status = $0.warrantyStatus(now: .now, calendar: calendar)
            return status == .active || status == .expiringSoon
        }
    }

    private var expiringItems: [PurchaseItem] {
        items
            .filter { $0.warrantyStatus(now: .now, calendar: calendar) == .expiringSoon }
            .sorted { $0.warrantyEnd(calendar: calendar) < $1.warrantyEnd(calendar: calendar) }
    }

    private var expiredCount: Int {
        items.filter { $0.warrantyStatus(now: .now, calendar: calendar) == .expired }.count
    }

    private var receiptOnlyCount: Int {
        items.filter { $0.warrantyStatus(now: .now, calendar: calendar) == .receiptOnly }.count
    }

    private var protectedValue: Decimal {
        WarrantyMath.protectedValue(
            items: items
                .filter { $0.totalWarrantyMonths > 0 }
                .map { (price: $0.price, end: $0.warrantyEnd(calendar: calendar)) },
            now: .now,
            calendar: calendar
        )
    }
}
