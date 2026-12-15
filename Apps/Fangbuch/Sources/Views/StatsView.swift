import SwiftUI
import SwiftData
import Charts
import StudioKit

/// Tab 3 — Statistik (§6.6): Jahres-Picker (frühere Jahre + „Alle Jahre" = Pro),
/// Zusammenfassung, Arten, beste Monate, beste Köder — alles aus `StatsEngine`.
struct StatsView: View {
    @Environment(SubscriptionManager.self) private var subs
    @Environment(\.appConfig) private var config
    @Query private var catches: [Catch]
    @Query private var trips: [Trip]

    enum StatsPeriod: Hashable {
        case year(Int)
        case allYears
    }

    @State private var selectedPeriod: StatsPeriod
        = .year(Calendar.current.component(.year, from: .now))
    @State private var showPaywall = false
    @State private var showExport = false
    @State private var showReportPaywall = false
    @State private var showSeasonShare = false

    private var calendar: Calendar { .current }
    private var currentYear: Int { calendar.component(.year, from: .now) }

    private var inputs: [CatchInput] { catches.map(\.statsInput) }

    /// Frühere Jahre mit Fängen (ohne das laufende Jahr), absteigend.
    private var earlierYears: [Int] {
        StatsEngine.years(of: inputs, calendar: calendar).filter { $0 != currentYear }
    }

    private var stats: CatchStats {
        switch selectedPeriod {
        case .year(let year):
            return StatsEngine.stats(catches: inputs, year: year, calendar: calendar)
        case .allYears:
            return StatsEngine.stats(catches: inputs, year: nil, calendar: calendar)
        }
    }

    /// Jahr des gewählten Zeitraums; nil = alle Jahre (Pro-Gate liegt im Picker).
    private var selectedYear: Int? {
        switch selectedPeriod {
        case .year(let year): return year
        case .allYears: return nil
        }
    }

    /// B1: Ausflug-Kennzahlen des gewählten Zeitraums.
    private var tripStats: TripStats {
        TripStatsEngine.stats(trips: trips.map(\.statsInput), catches: inputs,
                              year: selectedYear, calendar: calendar)
    }

    /// B2: Personal Bests im gewählten Zeitraum (laufendes Jahr = Free; Allzeit = Pro
    /// über das bestehende Zeitraum-Gate).
    private var personalBests: [PersonalBests.SpeciesBest] {
        PersonalBests.bests(catches: StatsEngine.filter(catches: inputs,
                                                        year: selectedYear,
                                                        calendar: calendar))
    }

    /// B4: Bedingungs-Muster des gewählten Zeitraums.
    private var conditions: ConditionStatsEngine.Stats {
        ConditionStatsEngine.stats(catches: inputs, year: selectedYear, calendar: calendar)
    }

    /// 1.1 Share-Cards: Saison-Rückblick des gewählten JAHRES (bei „Alle Jahre" kein
    /// Saison-Begriff → kein Button). nil auch ohne jeglichen Inhalt.
    private var seasonRecap: SeasonRecap? {
        guard case .year(let year) = selectedPeriod else { return nil }
        let recap = SeasonRecapEngine.recap(catches: inputs,
                                            trips: trips.map(\.statsInput),
                                            year: year, calendar: calendar)
        return recap.hasContent ? recap : nil
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: StudioSpacing.md) {
                    periodPicker
                    summaryCard
                    // 1.1 Share-Cards: „Saison teilen" — FREE, unser Wachstumskanal.
                    if seasonRecap != nil {
                        Button {
                            showSeasonShare = true
                        } label: {
                            Label("share.season.button", systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(.studio)
                        .accessibilityIdentifier("stats.shareSeason")
                    }
                    if tripStats.tripCount > 0 {
                        tripsCard
                    }
                    if stats.entryCount < 3 {
                        StudioCard {
                            Text("stats.empty.hint")
                                .font(.studioBody)
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        if !personalBests.isEmpty {
                            personalBestsCard
                        }
                        speciesCard
                        monthsCard
                        if !stats.baitRanking.isEmpty {
                            baitsCard
                        }
                        patternsHeader
                        timeOfDayCard
                        conditionsCard
                        if !conditions.baitBySpecies.isEmpty {
                            baitBySpeciesCard
                        }
                    }
                }
                .padding(StudioSpacing.md)
            }
            .navigationTitle("tab.stats")
            // Gratisversion: Banner unter der Statistik, nie über Paywall, Export oder Teilen.
            .jettyBoard(suppressedWhile: showExport || showReportPaywall || showSeasonShare || showPaywall)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        if subs.isPro {
                            showExport = true
                        } else {
                            showReportPaywall = true
                        }
                    } label: {
                        Label("report.button", systemImage: "doc.text")
                    }
                    .accessibilityIdentifier("stats.reportButton")
                }
            }
            .sheet(isPresented: $showExport) { ClubReportExportView() }
            .sheet(isPresented: $showReportPaywall) { ReportPaywallSheet() }
            .sheet(isPresented: $showSeasonShare) {
                if let recap = seasonRecap {
                    ShareCardPreviewSheet { design in
                        SeasonShareCardView(design: design, recap: recap)
                    }
                }
            }
            .paywall(isPresented: $showPaywall)
        }
    }

    // MARK: - Jahres-Picker (§6.6: alles außer dem laufenden Jahr ist Pro)

    private var periodPicker: some View {
        Menu {
            Button {
                // withAnimation, damit die .numericText()-Zahlen im Summary rollen.
                withAnimation(.snappy) { selectedPeriod = .year(currentYear) }
            } label: {
                Text(verbatim: "\(currentYear)")
            }
            ForEach(earlierYears, id: \.self) { year in
                Button {
                    if subs.isPro {
                        withAnimation(.snappy) { selectedPeriod = .year(year) }
                    } else {
                        showPaywall = true
                    }
                } label: {
                    if subs.isPro {
                        Text(verbatim: "\(year)")
                    } else {
                        Label {
                            Text(verbatim: "\(year)")
                        } icon: {
                            Image(systemName: "lock.fill")
                        }
                    }
                }
            }
            Button {
                if subs.isPro {
                    withAnimation(.snappy) { selectedPeriod = .allYears }
                } else {
                    showPaywall = true
                }
            } label: {
                if subs.isPro {
                    Text("stats.allYears")
                } else {
                    Label("stats.allYears", systemImage: "lock.fill")
                }
            }
        } label: {
            HStack(spacing: StudioSpacing.xs) {
                periodLabel
                    .font(.studioHeadline)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption)
            }
            .padding(.horizontal, StudioSpacing.md)
            .padding(.vertical, StudioSpacing.sm)
            .background(Color.studioSecondaryBackground,
                        in: Capsule())
        }
        .accessibilityIdentifier("stats.yearPicker")
    }

    private var periodLabel: Text {
        switch selectedPeriod {
        case .year(let year):
            return Text(verbatim: "\(year)")
        case .allYears:
            return Text("stats.allYears")
        }
    }

    // MARK: - 1. Zusammenfassung

    private var summaryCard: some View {
        StudioCard {
            VStack(alignment: .leading, spacing: StudioSpacing.sm) {
                Text("stats.summary")
                    .font(.studioHeadline)
                    .accessibilityIdentifier("stats.summary")
                HStack(alignment: .firstTextBaseline) {
                    Text("stats.entries")
                        .font(.studioCaption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(verbatim: "\(stats.entryCount)")
                        .font(.studioBody)
                        // Jahres-Wechsel: Zahl rollt statt hart zu springen.
                        .contentTransition(.numericText())
                }
                HStack(alignment: .firstTextBaseline) {
                    Text("stats.fish")
                        .font(.studioCaption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(verbatim: "\(stats.fishCount)")
                        .font(.studioBody)
                        // Fang-Zahl rollt mit — der Stolz-Moment der Statistik.
                        .contentTransition(.numericText())
                }
                if let biggest = stats.biggest {
                    HStack(alignment: .firstTextBaseline) {
                        Text("stats.biggest")
                            .font(.studioCaption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(verbatim: biggestText(biggest))
                            .font(.studioBody)
                            .multilineTextAlignment(.trailing)
                    }
                }
            }
        }
    }

    private func biggestText(_ biggest: BiggestCatch) -> String {
        if let measurements = CatchFormatters.measurementsShort(
            lengthCm: biggest.lengthCm, weightGrams: biggest.weightGrams) {
            return biggest.speciesName + " · " + measurements
        }
        return biggest.speciesName
    }

    // MARK: - 2. Arten (Top 8 + „Weitere")

    private struct ChartItem: Identifiable {
        let id: String
        let label: String
        let fishCount: Int
    }

    private var speciesItems: [ChartItem] {
        let top = stats.speciesCounts.prefix(8).map {
            ChartItem(id: $0.name, label: $0.name, fishCount: $0.fishCount)
        }
        let restCount = stats.speciesCounts.dropFirst(8).reduce(0) { $0 + $1.fishCount }
        guard restCount > 0 else { return Array(top) }
        let otherLabel = String(localized: "stats.species.other")
        return top + [ChartItem(id: "stats.species.other", label: otherLabel,
                                fishCount: restCount)]
    }

    private var speciesCard: some View {
        StudioCard {
            VStack(alignment: .leading, spacing: StudioSpacing.sm) {
                Text("stats.species")
                    .font(.studioHeadline)
                Chart(speciesItems) { item in
                    BarMark(
                        x: .value("Count", item.fishCount),
                        y: .value("Species", item.label)
                    )
                    .foregroundStyle(config.accent)
                    .annotation(position: .trailing, alignment: .leading) {
                        Text(verbatim: "\(item.fishCount)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .chartXAxis(.hidden)
                .frame(height: CGFloat(speciesItems.count) * 34 + 16)
            }
        }
    }

    // MARK: - 3. Beste Monate

    private var monthsCard: some View {
        let labels = calendar.shortStandaloneMonthSymbols
        let best = StatsEngine.bestMonth(monthCounts: stats.monthCounts)
        return StudioCard {
            VStack(alignment: .leading, spacing: StudioSpacing.sm) {
                Text("stats.months")
                    .font(.studioHeadline)
                Chart(0..<12, id: \.self) { index in
                    BarMark(
                        x: .value("Month", labels[index]),
                        y: .value("Fish", stats.monthCounts[index])
                    )
                    .foregroundStyle(index == best
                                     ? config.accentSecondary
                                     : config.accent.opacity(0.45))
                }
                .chartXScale(domain: labels)
                .frame(height: 180)
            }
        }
    }

    // MARK: - B1: Ausflüge & Erfolgsquote

    private var tripsCard: some View {
        StudioCard {
            VStack(alignment: .leading, spacing: StudioSpacing.sm) {
                Text("stats.trips")
                    .font(.studioHeadline)
                    .accessibilityIdentifier("stats.trips")
                if let rate = tripStats.successRatePercent {
                    HStack(alignment: .firstTextBaseline) {
                        Text("stats.trips.successRate")
                            .font(.studioCaption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(verbatim: "\(rate) %")
                            .font(.studioHeadline)
                            .foregroundStyle(config.accentSecondary)
                            .contentTransition(.numericText())
                    }
                }
                statRow(labelKey: "stats.trips.count", value: "\(tripStats.tripCount)")
                statRow(labelKey: "stats.trips.blank", value: "\(tripStats.blankCount)")
                statRow(labelKey: "stats.trips.anglingDays",
                        value: "\(tripStats.anglingDayCount)")
                if tripStats.tripCount > 0 {
                    statRow(labelKey: "stats.trips.fishPerTrip", value: fishPerTripText)
                }
                if !tripStats.perWater.isEmpty {
                    Divider()
                    Text("stats.trips.perWater")
                        .font(.studioCaption)
                        .foregroundStyle(.secondary)
                    ForEach(tripStats.perWater.prefix(5), id: \.name) { item in
                        HStack {
                            Text(verbatim: item.name)
                                .font(.studioBody)
                                .lineLimit(1)
                            Spacer()
                            Text("stats.trips.days \(item.dayCount)")
                                .font(.studioCaption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    private var fishPerTripText: String {
        guard tripStats.tripCount > 0 else { return "–" }
        let value = Double(tripStats.fishTotal) / Double(tripStats.tripCount)
        return value.formatted(.number.precision(.fractionLength(1)))
    }

    private func statRow(labelKey: LocalizedStringKey, value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(labelKey)
                .font(.studioCaption)
                .foregroundStyle(.secondary)
            Spacer()
            Text(verbatim: value)
                .font(.studioBody)
                .contentTransition(.numericText())
        }
    }

    // MARK: - B2: Personal Bests

    private var personalBestsCard: some View {
        StudioCard {
            VStack(alignment: .leading, spacing: StudioSpacing.sm) {
                HStack(spacing: StudioSpacing.xs) {
                    Image(systemName: "trophy.fill")
                        .foregroundStyle(.yellow)
                    Text("stats.pb")
                        .font(.studioHeadline)
                        .accessibilityIdentifier("stats.pb")
                }
                ForEach(personalBests.prefix(10), id: \.speciesName) { best in
                    HStack(alignment: .firstTextBaseline) {
                        Text(verbatim: best.speciesName)
                            .font(.studioBody)
                            .lineLimit(1)
                        Spacer()
                        Text(verbatim: bestText(best))
                            .font(.studioCaption)
                            .foregroundStyle(.secondary)
                    }
                }
                if case .year = selectedPeriod {
                    Text("stats.pb.footer")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func bestText(_ best: PersonalBests.SpeciesBest) -> String {
        CatchFormatters.measurementsShort(lengthCm: best.bestLengthCm,
                                          weightGrams: best.bestWeightGrams) ?? "–"
    }

    // MARK: - B4: „Wann beißt es bei DIR?" — ehrliche Muster, kein Beißindex

    private var patternsHeader: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("stats.patterns.title")
                .font(.studioHeadline)
                .accessibilityIdentifier("stats.patterns")
            Text("stats.patterns.subtitle")
                .font(.studioCaption)
                .foregroundStyle(.secondary)
        }
        .padding(.top, StudioSpacing.sm)
    }

    private var timeOfDayCard: some View {
        let buckets = conditions.hourBuckets
        let best = ConditionStatsEngine.bestHourBucket(buckets)
        let labels = (0..<ConditionStatsEngine.hourBucketCount)
            .map(ConditionStatsEngine.hourBucketLabel)
        return StudioCard {
            VStack(alignment: .leading, spacing: StudioSpacing.sm) {
                Text("stats.timeOfDay")
                    .font(.studioHeadline)
                Chart(0..<ConditionStatsEngine.hourBucketCount, id: \.self) { index in
                    BarMark(
                        x: .value("Hours", labels[index]),
                        y: .value("Fish", buckets[index])
                    )
                    .foregroundStyle(index == best
                                     ? config.accentSecondary
                                     : config.accent.opacity(0.45))
                }
                .chartXScale(domain: labels)
                .frame(height: 160)
            }
        }
    }

    private var conditionsCard: some View {
        StudioCard {
            VStack(alignment: .leading, spacing: StudioSpacing.sm) {
                if !conditions.weatherCounts.isEmpty {
                    Text("stats.weather")
                        .font(.studioHeadline)
                    ForEach(conditions.weatherCounts, id: \.condition.rawValue) { item in
                        // Konvention: Key erst materialisieren, dann LocalizedStringKey.
                        let conditionKey = item.condition.localizedKey
                        HStack {
                            Image(systemName: item.condition.systemImage)
                                .frame(width: 28)
                                .foregroundStyle(config.accent)
                            Text(LocalizedStringKey(conditionKey))
                                .font(.studioBody)
                            Spacer()
                            Text(verbatim: "\(item.fishCount)")
                                .font(.studioHeadline)
                        }
                    }
                    Divider()
                }
                Text("stats.moon")
                    .font(.studioHeadline)
                ForEach(conditions.moonCounts, id: \.phase.rawValue) { item in
                    // Konvention: Key erst materialisieren, dann LocalizedStringKey.
                    let phaseKey = item.phase.localizedKey
                    HStack {
                        Image(systemName: item.phase.systemImage)
                            .frame(width: 28)
                            .foregroundStyle(config.accent)
                        Text(LocalizedStringKey(phaseKey))
                            .font(.studioBody)
                        Spacer()
                        Text(verbatim: "\(item.fishCount)")
                            .font(.studioHeadline)
                    }
                }
            }
        }
    }

    private var baitBySpeciesCard: some View {
        StudioCard {
            VStack(alignment: .leading, spacing: StudioSpacing.sm) {
                Text("stats.baitBySpecies")
                    .font(.studioHeadline)
                ForEach(conditions.baitBySpecies, id: \.speciesName) { item in
                    HStack(alignment: .firstTextBaseline) {
                        Text(verbatim: item.speciesName)
                            .font(.studioBody)
                            .lineLimit(1)
                        Spacer()
                        Text(verbatim: "\(item.baitName) · \(item.fishCount)")
                            .font(.studioCaption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
        }
    }

    // MARK: - 4. Beste Köder (Top 5 als Ranking-Zeilen mit Balken)

    private var baitsCard: some View {
        let maxCount = stats.baitRanking.map(\.fishCount).max() ?? 1
        return StudioCard {
            VStack(alignment: .leading, spacing: StudioSpacing.sm) {
                Text("stats.baits")
                    .font(.studioHeadline)
                ForEach(stats.baitRanking, id: \.name) { item in
                    HStack {
                        Text(verbatim: item.name)
                            .font(.studioBody)
                            .lineLimit(1)
                        Spacer()
                        Text(verbatim: "\(item.fishCount)")
                            .font(.studioHeadline)
                    }
                    .padding(.horizontal, StudioSpacing.sm)
                    .padding(.vertical, 6)
                    .background(alignment: .leading) {
                        GeometryReader { geo in
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .fill(config.accent.opacity(0.15))
                                .frame(width: geo.size.width
                                       * CGFloat(item.fishCount) / CGFloat(max(maxCount, 1)))
                        }
                    }
                }
            }
        }
    }
}
