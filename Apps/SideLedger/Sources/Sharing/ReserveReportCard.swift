import SwiftUI
import SwiftData
import StudioKit

/// Karten-Designs des Rücklagen-Reports (§9). Nur `classic` ist frei.
enum ReportStyle: String, CaseIterable, Identifiable {
    case classic
    case minimal
    case bold

    var id: String { rawValue }
    var isPro: Bool { self != .classic }

    var nameKey: LocalizedStringKey {
        switch self {
        case .classic: "report.style.classic"
        case .minimal: "report.style.minimal"
        case .bold: "report.style.bold"
        }
    }
}

/// Screen „Rücklagen-Report" (§9): Karten-Vorschau, Zeitraum-/Design-Wahl,
/// Teilen als Bild (Free: „Klassisch") und PDF-Export (Pro).
struct ReserveReportCard: View {
    @Environment(TaxSettings.self) private var settings
    @Environment(SubscriptionManager.self) private var subs
    @Environment(\.appConfig) private var config
    @Environment(\.dismiss) private var dismiss
    @Query private var entries: [IncomeEntry]

    enum ReportPeriod: Hashable {
        case quarter
        case year
    }

    @State private var period: ReportPeriod = .quarter
    @State private var style: ReportStyle = .classic
    @State private var showPaywall = false
    @State private var pdfURL: URL?
    @State private var showExportFailed = false

    private var calendar: Calendar { .current }

    var body: some View {
        ScrollView {
            VStack(spacing: StudioSpacing.lg) {
                periodPicker
                ShareCard { cardContent }
                stylePicker
                ShareCardButton { cardContent }
                exportPDFButton
                if let pdfURL {
                    ShareLink(item: pdfURL) {
                        Label("share.button", systemImage: "doc.richtext")
                    }
                    .buttonStyle(.studioSecondary)
                }
            }
            .padding(StudioSpacing.lg)
        }
        .navigationTitle("report.title")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("common.ok") { dismiss() }
            }
        }
        .paywall(isPresented: $showPaywall)
        .alert("report.exportFailed", isPresented: $showExportFailed) {
            Button("common.ok", role: .cancel) {}
        }
    }

    // MARK: - Zeitraum (Kalenderquartal / Kalenderjahr des heutigen Datums)

    private var periodPicker: some View {
        Picker("report.title", selection: $period) {
            Text("report.period.quarter").tag(ReportPeriod.quarter)
            Text("report.period.year").tag(ReportPeriod.year)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .onChange(of: period) { _, _ in pdfURL = nil }
    }

    private var periodInterval: DateInterval {
        let now = Date.now
        switch period {
        case .year:
            return calendar.dateInterval(of: .year, for: now)
                ?? DateInterval(start: now, duration: 0)
        case .quarter:
            let month = calendar.component(.month, from: now)
            let year = calendar.component(.year, from: now)
            var comps = DateComponents()
            comps.year = year
            comps.month = ((month - 1) / 3) * 3 + 1
            comps.day = 1
            guard let start = calendar.date(from: comps),
                  let end = calendar.date(byAdding: .month, value: 3, to: start) else {
                return calendar.dateInterval(of: .month, for: now)
                    ?? DateInterval(start: now, duration: 0)
            }
            return DateInterval(start: start, end: end)
        }
    }

    private var periodLabel: String {
        let now = Date.now
        let year = String(calendar.component(.year, from: now))
        switch period {
        case .year:
            return year
        case .quarter:
            let quarter = (calendar.component(.month, from: now) - 1) / 3 + 1
            return "Q\(quarter) \(year)"
        }
    }

    private var periodEntries: [IncomeEntry] {
        let interval = periodInterval
        return entries.filter { $0.date >= interval.start && $0.date < interval.end }
    }

    private var yearEntries: [IncomeEntry] {
        entries.filter { calendar.isDate($0.date, equalTo: .now, toGranularity: .year) }
    }

    private var summary: ReserveSummary {
        TaxEstimator.summary(periodEntries: periodEntries,
                             yearEntries: yearEntries,
                             settings: settings.snapshot)
    }

    // MARK: - Design-Wahl

    private var stylePicker: some View {
        HStack(spacing: StudioSpacing.md) {
            ForEach(ReportStyle.allCases) { candidate in
                Button {
                    if candidate.isPro, !subs.isPro {
                        showPaywall = true
                    } else {
                        style = candidate
                        pdfURL = nil
                        Haptics.selection()
                    }
                } label: {
                    VStack(spacing: StudioSpacing.xs) {
                        ZStack(alignment: .topTrailing) {
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .fill(thumbnailFill(for: candidate))
                                .frame(width: 64, height: 44)
                                .overlay {
                                    RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                        .stroke(style == candidate ? config.accent : Color.secondary.opacity(0.3),
                                                lineWidth: style == candidate ? 2 : 1)
                                }
                            if candidate.isPro, !subs.isPro {
                                Image(systemName: "lock.fill")
                                    .font(.system(size: 10))
                                    .foregroundStyle(.secondary)
                                    .padding(3)
                            }
                        }
                        Text(candidate.nameKey)
                            .font(.studioCaption)
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func thumbnailFill(for candidate: ReportStyle) -> AnyShapeStyle {
        switch candidate {
        case .classic: AnyShapeStyle(config.accent.opacity(0.25))
        case .minimal: AnyShapeStyle(Color(.tertiarySystemFill))
        case .bold: AnyShapeStyle(config.accent)
        }
    }

    // MARK: - Karteninhalt

    private var cardContent: some View {
        ReportCardContent(style: style,
                          periodLabel: periodLabel,
                          summary: summary,
                          mode: settings.mode,
                          includeTradeTax: settings.includeTradeTax,
                          flatPercentText: flatPercentText,
                          currencyCode: settings.snapshot.currencyCode)
    }

    private var flatPercentText: String {
        (settings.flatRatePercent / 100).formatted(.percent.precision(.fractionLength(0)))
    }

    // MARK: - PDF-Export (Pro, §9)

    private var exportPDFButton: some View {
        // Button für Free-Nutzer sichtbar lassen (Upsell) — Tap führt zur Paywall.
        Button {
            exportPDF()
        } label: {
            Label("report.exportPDF", systemImage: "doc.badge.arrow.up")
        }
        .buttonStyle(.studioSecondary)
    }

    private func exportPDF() {
        guard subs.isPro else {
            showPaywall = true
            return
        }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("SideLedger-Report.pdf")
        let card = ShareCard { cardContent }.appConfig(config)
        if ReportPDF.renderPDF(card, to: url) {
            pdfURL = url
        } else {
            // §15.9: CGContext-Fehler ⇒ kein Crash, einfacher Alert.
            pdfURL = nil
            showExportFailed = true
        }
    }
}

// MARK: - PDF-Renderer (§9)

@MainActor
enum ReportPDF {
    /// Rendert die View als einseitiges PDF (Karte auf 360 pt Breite).
    /// Gibt `false` zurück, wenn der PDF-Kontext nicht erzeugt werden konnte.
    @discardableResult
    static func renderPDF<V: View>(_ view: V, to url: URL) -> Bool {
        let renderer = ImageRenderer(content: view)
        renderer.proposedSize = .init(width: 360, height: nil)
        var success = false
        renderer.render { size, draw in
            var box = CGRect(origin: .zero, size: size)
            guard let ctx = CGContext(url as CFURL, mediaBox: &box, nil) else { return }
            ctx.beginPDFPage(nil)
            draw(ctx)
            ctx.endPDFPage()
            ctx.closePDF()
            success = true
        }
        return success
    }
}

// MARK: - Karteninhalt (wertgetrieben, wird auch off-screen gerendert)

struct ReportCardContent: View {
    @Environment(\.appConfig) private var config

    let style: ReportStyle
    let periodLabel: String
    let summary: ReserveSummary
    let mode: TaxMode
    let includeTradeTax: Bool
    let flatPercentText: String
    let currencyCode: String

    var body: some View {
        VStack(spacing: StudioSpacing.md) {
            VStack(spacing: StudioSpacing.xs) {
                Text("report.title")
                    .font(titleFont)
                    .foregroundStyle(titleColor)
                Text(periodLabel)
                    .font(.studioCaption)
                    .foregroundStyle(.secondary)
            }

            VStack(spacing: StudioSpacing.sm) {
                if mode == .germanTariff {
                    row("reserve.gross", summary.grossCents)
                    row("reserve.breakdown.vat", summary.vatReserveCents)
                    row("reserve.breakdown.incomeTax", summary.incomeTaxReserveCents)
                    if includeTradeTax {
                        row("reserve.breakdown.tradeTax", summary.tradeTaxReserveCents)
                    }
                    emphasizedRow("reserve.setAside", summary.totalReserveCents)
                    emphasizedRow("reserve.yours", summary.yoursCents)
                } else {
                    row("reserve.gross", summary.grossCents)
                    HStack {
                        Text("reserve.breakdown.flat \(flatPercentText)").font(rowFont)
                        Spacer()
                        Text(summary.totalReserveCents.asCurrency(code: currencyCode))
                            .font(rowFont.weight(.semibold))
                    }
                    emphasizedRow("reserve.yours", summary.yoursCents)
                }
            }

            Text("report.entries \(summary.entryCount)")
                .font(.studioCaption)
                .foregroundStyle(.secondary)

            VStack(spacing: 2) {
                // Pflicht-Disclaimer im gerenderten Artefakt (§0).
                Text("disclaimer.short")
                Text(Date.now, format: .dateTime.day().month().year())
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
        }
    }

    private func row(_ key: LocalizedStringKey, _ cents: Int) -> some View {
        HStack {
            Text(key).font(rowFont)
            Spacer()
            Text(cents.asCurrency(code: currencyCode))
                .font(rowFont.weight(.semibold))
        }
    }

    private func emphasizedRow(_ key: LocalizedStringKey, _ cents: Int) -> some View {
        HStack {
            Text(key).font(emphasisFont)
            Spacer()
            Text(cents.asCurrency(code: currencyCode))
                .font(emphasisFont)
                .foregroundStyle(emphasisColor)
        }
    }

    // Drei seriöse Design-Varianten — keine Emojis, cleane Typo (§9).
    private var titleFont: Font {
        switch style {
        case .classic: .studioTitle
        case .minimal: .system(.title3, design: .default, weight: .light)
        case .bold: .system(.title, design: .rounded, weight: .heavy)
        }
    }

    private var titleColor: Color {
        switch style {
        case .classic: config.accent
        case .minimal: .primary
        case .bold: config.accent
        }
    }

    private var rowFont: Font {
        switch style {
        case .classic: .studioBody
        case .minimal: .system(.callout, design: .default)
        case .bold: .system(.body, design: .rounded, weight: .medium)
        }
    }

    private var emphasisFont: Font {
        switch style {
        case .classic: .studioHeadline
        case .minimal: .system(.body, design: .default, weight: .semibold)
        case .bold: .system(.title3, design: .rounded, weight: .heavy)
        }
    }

    private var emphasisColor: Color {
        switch style {
        case .minimal: .primary
        case .classic, .bold: config.accent
        }
    }
}
