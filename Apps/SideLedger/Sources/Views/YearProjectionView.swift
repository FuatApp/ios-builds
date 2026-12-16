import SwiftUI
import StudioKit

/// Pro-Sektion „Jahresprognose" in Tab 2 (§6.6/§6.7). Reine Anzeige-View —
/// die Werte kommen aus `TaxEstimator.yearProjection`.
struct YearProjectionView: View {
    let projection: YearProjection
    let mode: TaxMode
    let currencyCode: String

    var body: some View {
        VStack(alignment: .leading, spacing: StudioSpacing.sm) {
            Text("reserve.projection.title")
                .font(.studioHeadline)

            if mode == .germanTariff {
                row("reserve.projection.profit", projection.projectedProfitCents)
                row("reserve.breakdown.incomeTax", projection.incomeTaxCents)
                if projection.tradeTaxCents > 0 {
                    row("reserve.breakdown.tradeTax", projection.tradeTaxCents)
                }
                row("reserve.breakdown.vat", projection.vatCents)
                if projection.usesUserProfit {
                    // §6.6: bei Nutzer-Gewinnvorgabe wird die USt NICHT hochgerechnet.
                    Text("reserve.projection.vatHint")
                        .font(.studioCaption)
                        .foregroundStyle(.secondary)
                }
            }

            HStack {
                Text("reserve.projection.total")
                    .font(.studioBody.weight(.semibold))
                Spacer()
                Text(projection.totalCents.asCurrency(code: currencyCode))
                    .font(.studioHeadline)
            }
        }
    }

    private func row(_ key: LocalizedStringKey, _ cents: Int) -> some View {
        HStack {
            Text(key).font(.studioBody)
            Spacer()
            Text(cents.asCurrency(code: currencyCode))
                .font(.studioBody.weight(.semibold))
        }
    }
}

extension YearProjection {
    /// Statische Dummy-Werte für die geblurte Free-Ansicht (§7) —
    /// bewusst KEINE echten Nutzerdaten hinter dem Blur.
    static let lockedPlaceholder = YearProjection(projectedProfitCents: 1_234_500,
                                                  incomeTaxCents: 345_600,
                                                  tradeTaxCents: 0,
                                                  vatCents: 234_500,
                                                  totalCents: 580_100,
                                                  usesUserProfit: false)
}
