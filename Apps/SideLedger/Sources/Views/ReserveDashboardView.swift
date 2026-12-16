import SwiftUI
import SwiftData
import Charts
import StudioKit

/// Tab 2 — Rücklagen-Dashboard (§7): Hero-Zahlen, Ring-Chart, Aufschlüsselung,
/// Jahresprognose (Pro), Report-Button und dauerhaft sichtbarer Disclaimer.
struct ReserveDashboardView: View {
    @Environment(TaxSettings.self) private var settings
    @Environment(SubscriptionManager.self) private var subs
    @Environment(\.appConfig) private var config
    @Query private var entries: [IncomeEntry]
    @Binding var selectedTab: AppTab

    enum Period: Hashable {
        case month
        case year
    }

    @State private var period: Period = .month
    @State private var showPaywall = false
    @State private var showReport = false
    @State private var ringAppeared = false   // Ring-Chart tritt beim ersten Rendern sanft auf.

    private var calendar: Calendar { .current }

    // §15.3: Zeitfenster IMMER relativ zum aktuellen Datum mit Calendar.current.
    private var yearEntries: [IncomeEntry] {
        entries.filter { calendar.isDate($0.date, equalTo: .now, toGranularity: .year) }
    }

    private var periodEntries: [IncomeEntry] {
        switch period {
        case .month:
            entries.filter { calendar.isDate($0.date, equalTo: .now, toGranularity: .month) }
        case .year:
            yearEntries
        }
    }

    private var summary: ReserveSummary {
        TaxEstimator.summary(periodEntries: periodEntries,
                             yearEntries: yearEntries,
                             settings: settings.snapshot)
    }

    private var currencyCode: String { settings.snapshot.currencyCode }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: StudioSpacing.lg) {
                    periodPicker
                    heroCard
                    ringChart
                    breakdown
                    projectionSection
                    reportButton
                    if periodEntries.isEmpty {
                        emptyHint
                    }
                }
                .padding(StudioSpacing.lg)
            }
            .navigationTitle("tab.reserve")
            .safeAreaInset(edge: .bottom) {
                // Pflicht-Disclaimer, dauerhaft sichtbar (§0).
                Text("disclaimer.short")
                    .font(.studioCaption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, StudioSpacing.xs)
                    .background(.bar)
            }
            .paywall(isPresented: $showPaywall)
            .sheet(isPresented: $showReport) {
                NavigationStack { ReserveReportCard() }
            }
        }
    }

    // MARK: - Zeitraum

    private var periodPicker: some View {
        Picker("tab.reserve", selection: $period) {
            Text("reserve.period.month").tag(Period.month)
            if subs.isPro {
                Text("reserve.period.year").tag(Period.year)
            } else {
                Label("reserve.period.year", systemImage: "lock.fill").tag(Period.year)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .accessibilityIdentifier("reserve.periodPicker")
        .onChange(of: period) { _, new in
            // „Jahr" ist Pro (§8) — Free-Nutzer landen auf der Paywall.
            if new == .year, !subs.isPro {
                period = .month
                showPaywall = true
            }
        }
    }

    // MARK: - Hero

    private var heroCard: some View {
        StudioCard {
            VStack(alignment: .leading, spacing: StudioSpacing.md) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("reserve.gross")
                        .font(.studioCaption)
                        .foregroundStyle(.secondary)
                    Text(summary.grossCents.asCurrency(code: currencyCode))
                        .font(.studioTitle)
                        .contentTransition(.numericText(value: Double(summary.grossCents)))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("reserve.setAside")
                        .font(.studioCaption)
                        .foregroundStyle(.secondary)
                    Text(summary.totalReserveCents.asCurrency(code: currencyCode))
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                        .foregroundStyle(config.accent)
                        .contentTransition(.numericText(value: Double(summary.totalReserveCents)))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("reserve.yours")
                        .font(.studioCaption)
                        .foregroundStyle(.secondary)
                    Text(summary.yoursCents.asCurrency(code: currencyCode))
                        .font(.studioTitle)
                        .contentTransition(.numericText(value: Double(summary.yoursCents)))
                }
            }
        }
        // Beträge rollen elegant, wenn Zeitraum oder Einnahmen sich ändern.
        .animation(.spring(response: 0.5, dampingFraction: 0.9), value: summary.grossCents)
        .animation(.spring(response: 0.5, dampingFraction: 0.9), value: summary.totalReserveCents)
        .animation(.spring(response: 0.5, dampingFraction: 0.9), value: summary.yoursCents)
    }

    // MARK: - Ring-Chart

    private var reserveShare: Double {
        summary.grossCents > 0
            ? Double(summary.totalReserveCents) / Double(summary.grossCents)
            : 0
    }

    private var ringChart: some View {
        ZStack {
            if summary.grossCents > 0 {
                Chart {
                    SectorMark(angle: .value(String(localized: "reserve.yours"),
                                             Double(summary.yoursCents)),
                               innerRadius: .ratio(0.65))
                        .foregroundStyle(config.accent)
                    SectorMark(angle: .value(String(localized: "reserve.setAside"),
                                             Double(summary.totalReserveCents)),
                               innerRadius: .ratio(0.65))
                        .foregroundStyle(config.accentSecondary)
                }
                Text(reserveShare.formatted(.percent.precision(.fractionLength(0))))
                    .font(.studioTitle)
                    .contentTransition(.numericText(value: reserveShare))
                    .animation(.spring(response: 0.5, dampingFraction: 0.9), value: reserveShare)
            } else {
                Chart {
                    SectorMark(angle: .value(String(localized: "reserve.setAside"), 1),
                               innerRadius: .ratio(0.65))
                        .foregroundStyle(Color(.tertiarySystemFill))
                }
                Text(verbatim: "–")
                    .font(.studioTitle)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(height: 180)
        // Dezenter Auftritt des Rings beim Erscheinen (scale + opacity, kein Verspieltsein).
        .scaleEffect(ringAppeared ? 1 : 0.88)
        .opacity(ringAppeared ? 1 : 0)
        .onAppear {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.85)) {
                ringAppeared = true
            }
        }
    }

    // MARK: - Aufschlüsselung

    @ViewBuilder
    private var breakdown: some View {
        let hasRows = settings.mode == .flatRate
            || summary.incomeTaxReserveCents > 0
            || summary.vatReserveCents > 0
            || summary.tradeTaxReserveCents > 0
        if hasRows {
            StudioCard {
                VStack(spacing: StudioSpacing.sm) {
                    if settings.mode == .flatRate {
                        breakdownRow(Text("reserve.breakdown.flat \(flatPercentText)"),
                                     summary.totalReserveCents)
                    } else {
                        if summary.incomeTaxReserveCents > 0 {
                            breakdownRow(Text("reserve.breakdown.incomeTax"),
                                         summary.incomeTaxReserveCents)
                        }
                        if summary.vatReserveCents > 0 {
                            breakdownRow(Text("reserve.breakdown.vat"),
                                         summary.vatReserveCents)
                        }
                        if summary.tradeTaxReserveCents > 0 {
                            breakdownRow(Text("reserve.breakdown.tradeTax"),
                                         summary.tradeTaxReserveCents)
                        }
                    }
                }
            }
        }
    }

    private func breakdownRow(_ label: Text, _ cents: Int) -> some View {
        HStack {
            label.font(.studioBody)
            Spacer()
            Text(cents.asCurrency(code: currencyCode))
                .font(.studioBody.weight(.semibold))
                .contentTransition(.numericText(value: Double(cents)))
                .animation(.spring(response: 0.5, dampingFraction: 0.9), value: cents)
        }
    }

    private var flatPercentText: String {
        (settings.flatRatePercent / 100).formatted(.percent.precision(.fractionLength(0)))
    }

    // MARK: - Jahresprognose (Pro)

    @ViewBuilder
    private var projectionSection: some View {
        if subs.isPro {
            StudioCard {
                YearProjectionView(projection: TaxEstimator.yearProjection(yearEntries: yearEntries,
                                                                           settings: settings.snapshot),
                                   mode: settings.mode,
                                   currencyCode: currencyCode)
            }
        } else {
            // Statische Dummy-Zahlen hinter dem Blur — es scheint nichts Echtes durch (§7).
            StudioCard {
                YearProjectionView(projection: .lockedPlaceholder,
                                   mode: settings.mode,
                                   currencyCode: currencyCode)
            }
            .blur(radius: 6)
            .overlay {
                Button("reserve.projection.unlock") { showPaywall = true }
                    .buttonStyle(.studio)
                    .frame(maxWidth: 240)
                    .accessibilityIdentifier("reserve.projection.unlock")
            }
        }
    }

    // MARK: - Report & Empty State

    private var reportButton: some View {
        Button {
            showReport = true
        } label: {
            Label("reserve.report.button", systemImage: "square.and.arrow.up")
        }
        .buttonStyle(.studioSecondary)
    }

    private var emptyHint: some View {
        VStack(spacing: StudioSpacing.md) {
            Text("reserve.empty.hint")
                .font(.studioBody)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("income.empty.cta") { selectedTab = .income }
                .buttonStyle(.studioSecondary)
                .frame(maxWidth: 260)
        }
        .padding(.top, StudioSpacing.sm)
    }
}
