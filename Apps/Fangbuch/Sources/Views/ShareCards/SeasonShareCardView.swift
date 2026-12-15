import SwiftUI

/// Saison-Rückblick-Card (1.1, 9:16): Jahres-Stats aus `SeasonRecapEngine` als
/// teilbares Artefakt — Fänge gesamt groß, größter Fang, Top-Gewässer, Angeltage,
/// Erfolgsquote. Reine Wert-View, deterministisch renderbar.
struct SeasonShareCardView: View {
    let design: ShareCardDesign
    let recap: SeasonRecap

    var body: some View {
        VStack(spacing: 0) {
            // ----- Kopf: „Saison 2026" -----
            VStack(spacing: 2) {
                Text("share.season.title")
                    .font(.system(size: 15, weight: .semibold, design: design.fontDesign))
                    .foregroundStyle(design.textSecondary)
                    .kerning(2)
                    .textCase(.uppercase)
                Text(verbatim: String(recap.year))
                    .font(.system(size: 54, weight: .heavy, design: design.fontDesign))
                    .foregroundStyle(design.textPrimary)
            }
            .padding(.top, 44)

            // ----- Hero-Zahl: Fische gesamt -----
            VStack(spacing: 0) {
                Text(verbatim: String(recap.fishTotal))
                    .font(.system(size: 88, weight: .heavy, design: design.fontDesign))
                    .foregroundStyle(design.accent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text("stats.fish")
                    .font(.system(size: 16, weight: .semibold, design: design.fontDesign))
                    .foregroundStyle(design.textSecondary)
            }
            .padding(.top, 20)

            ShareCardDivider(design: design)
                .frame(width: 240)
                .padding(.top, 26)
                .padding(.bottom, 6)

            // ----- Kennzahlen-Zeilen -----
            VStack(spacing: 16) {
                if let biggest = recap.biggest {
                    statRow(labelKey: "stats.biggest", value: biggestText(biggest))
                }
                if let topWater = recap.topWater {
                    statRow(labelKey: "share.season.topWater",
                            value: topWater.name,
                            detail: Text("stats.trips.days \(topWater.dayCount)"))
                }
                statRow(labelKey: "stats.trips.anglingDays",
                        value: String(recap.anglingDayCount))
                if let rate = recap.successRatePercent {
                    statRow(labelKey: "stats.trips.successRate", value: "\(rate) %")
                }
            }
            .padding(.horizontal, 40)
            .padding(.top, 20)

            Spacer(minLength: 0)

            ShareCardBranding(design: design)
                .padding(.bottom, 30)
        }
        .frame(width: ShareCardDesign.size.width, height: ShareCardDesign.size.height)
        .background { design.background }
    }

    private func biggestText(_ biggest: BiggestCatch) -> String {
        if let measurements = CatchFormatters.measurementsShort(
            lengthCm: biggest.lengthCm, weightGrams: biggest.weightGrams) {
            return biggest.speciesName + " · " + measurements
        }
        return biggest.speciesName
    }

    private func statRow(labelKey: LocalizedStringKey, value: String,
                         detail: Text? = nil) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(labelKey)
                .font(.system(size: 12, weight: .semibold, design: design.fontDesign))
                .foregroundStyle(design.textSecondary)
                .kerning(1)
                .textCase(.uppercase)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(verbatim: value)
                    .font(.system(size: 21, weight: .bold, design: design.fontDesign))
                    .foregroundStyle(design.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if let detail {
                    detail
                        .font(.system(size: 14, weight: .regular,
                                      design: design.fontDesign))
                        .foregroundStyle(design.textSecondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
