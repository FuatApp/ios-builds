import SwiftUI
import SwiftData
import PDFKit
import UIKit
import StudioKit

/// KERN-Artefakt-Screen (§10, Pro): Jahr + Gewässer-Filter wählen, Vorschau der ersten
/// Seite, Export als `Fangliste-{Jahr}.pdf` via ShareLink (Mail/Drucken/Sichern).
/// Wird nur Pro-gated geöffnet (§6.2/§6.6).
struct ClubReportExportView: View {
    @Environment(\.dismiss) private var dismiss
    @Query private var catches: [Catch]
    @Query private var trips: [Trip]
    @Query(sort: [SortDescriptor(\Water.name)]) private var waters: [Water]

    // Nur für den PDF-Kopf (§6.7) — alles optional.
    @AppStorage("fangbuch.anglerName") private var anglerName = ""
    @AppStorage("fangbuch.clubName") private var clubName = ""
    @AppStorage("fangbuch.memberNumber") private var memberNumber = ""

    @State private var selectedYear = Calendar.current.component(.year, from: .now)
    @State private var selectedWaterID: UUID?
    @State private var previewImage: UIImage?
    @State private var exportURL: URL?

    private var calendar: Calendar { .current }
    private var inputs: [CatchInput] { catches.map(\.statsInput) }

    /// Alle Jahre mit Fängen ODER Ausflügen (Leermeldung!); Default = laufendes Jahr (§10).
    private var availableYears: [Int] {
        var years = Set(StatsEngine.years(of: inputs, calendar: calendar))
        for trip in trips {
            years.insert(calendar.component(.year, from: trip.date))
        }
        let current = calendar.component(.year, from: .now)
        let sorted = years.sorted(by: >)
        return sorted.isEmpty ? [current] : sorted
    }

    private var selectedWater: Water? {
        waters.first { $0.id == selectedWaterID }
    }

    private var rows: [ClubReportPDF.ReportRow] {
        ClubReportPDF.buildRows(catches: inputs, year: selectedYear,
                                waterName: selectedWater?.name, calendar: calendar)
    }

    private var totalFish: Int {
        rows.reduce(0) { $0 + $1.count }
    }

    /// B1: Angeltage + Schneidertage fürs PDF (nil, wenn keine Trips im Jahr/Filter).
    private var reportTripNumbers: (anglingDays: Int, blankTrips: Int)? {
        TripStatsEngine.reportNumbers(trips: trips.map(\.statsInput),
                                      catches: inputs, year: selectedYear,
                                      waterName: selectedWater?.name,
                                      calendar: calendar)
    }

    /// Leermeldung (B1): 0 Fänge, aber dokumentierte Angeltage — genau dafür da.
    private var isBlankReport: Bool {
        rows.isEmpty && reportTripNumbers != nil
    }

    /// Für `.task(id:)` — Neu-Rendern bei Jahr-/Filter-Wechsel.
    private var renderKey: String {
        "\(selectedYear)-\(selectedWaterID?.uuidString ?? "all")"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("report.year", selection: $selectedYear) {
                        ForEach(availableYears, id: \.self) { year in
                            Text(verbatim: "\(year)").tag(year)
                        }
                    }
                    // Viele Vereine wollen die Liste je Gewässer (§10).
                    Picker("catch.field.water", selection: $selectedWaterID) {
                        Text("report.allWaters").tag(UUID?.none)
                        ForEach(waters) { water in
                            Text(verbatim: water.name).tag(Optional(water.id))
                        }
                    }
                }

                Section("report.preview") {
                    if let previewImage {
                        Image(uiImage: previewImage)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: StudioRadius.sm,
                                                        style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: StudioRadius.sm,
                                                 style: .continuous)
                                    .stroke(Color.secondary.opacity(0.3), lineWidth: 0.5)
                            }
                    } else {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                    }
                }

                Section {
                    if rows.isEmpty, !isBlankReport {
                        // 0 Fänge UND 0 Angeltage im Jahr/Filter → Hinweis + kein Export (§10).
                        Text("report.empty")
                            .font(.studioCaption)
                            .foregroundStyle(.secondary)
                    } else if let exportURL {
                        ShareLink(item: exportURL) {
                            Label("report.export", systemImage: "square.and.arrow.up")
                        }
                        // Glücksmoment: fertige Fangliste wird geteilt (PDF lag
                        // zu diesem Zeitpunkt bereits erfolgreich auf der Platte).
                        .simultaneousGesture(TapGesture().onEnded {
                            ReviewMoment.celebrate()
                        })
                        .accessibilityIdentifier("report.export")
                    } else {
                        ProgressView()
                    }
                } footer: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("report.total \(rows.count) \(totalFish)")
                        if let numbers = reportTripNumbers {
                            Text("report.anglingDays \(numbers.anglingDays) \(numbers.blankTrips)")
                        }
                        if isBlankReport {
                            Text("report.blankNotice")
                        }
                    }
                }
            }
            .navigationTitle("report.button")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("common.cancel") { dismiss() }
                }
            }
            .task(id: renderKey) { regenerate() }
            .onAppear {
                // Default: laufendes Jahr; ohne Fänge darin → jüngstes Jahr mit Fängen.
                if !availableYears.contains(selectedYear) {
                    selectedYear = availableYears.first ?? selectedYear
                }
            }
        }
    }

    /// Rendert PDF-Daten, Vorschau (Seite 1) und die Temp-Datei für den ShareLink.
    private func regenerate() {
        let waterFilterLabel = selectedWater?.name ?? String(localized: "report.allWaters")
        let currentRows = rows
        let numbers = reportTripNumbers
        let data = ClubReportPDF.render(year: selectedYear, rows: currentRows,
                                        anglerName: anglerName.isEmpty ? nil : anglerName,
                                        clubName: clubName.isEmpty ? nil : clubName,
                                        memberNumber: memberNumber.isEmpty ? nil : memberNumber,
                                        waterFilterLabel: waterFilterLabel,
                                        anglingDays: numbers?.anglingDays,
                                        blankTrips: numbers?.blankTrips ?? 0)
        if let document = PDFDocument(data: data), let page = document.page(at: 0) {
            previewImage = page.thumbnail(of: CGSize(width: 420, height: 594), for: .mediaBox)
        } else {
            previewImage = nil
        }
        // Export auch als reine Leermeldung (0 Fänge, N Angeltage) — B1.
        let exportable = !currentRows.isEmpty || numbers != nil
        exportURL = !exportable ? nil : ClubReportPDF.writeTemporaryPDF(
            year: selectedYear, rows: currentRows,
            anglerName: anglerName.isEmpty ? nil : anglerName,
            clubName: clubName.isEmpty ? nil : clubName,
            memberNumber: memberNumber.isEmpty ? nil : memberNumber,
            waterFilterLabel: waterFilterLabel,
            anglingDays: numbers?.anglingDays,
            blankTrips: numbers?.blankTrips ?? 0)
    }
}

// MARK: - Kontext-Paywall beim PDF-Trigger (§8 Kaufmoment)

/// Free-Nutzer tippt „Fangliste": StudioKit-Paywall UNVERÄNDERT, nur mit dem
/// lokalisierten Kontext-Satz darüber („Dein Verein wartet auf die Fangliste? …").
struct ReportPaywallSheet: View {
    @Environment(\.appConfig) private var config

    var body: some View {
        VStack(spacing: 0) {
            Text("paywall.context.report")
                .font(.studioCaption)
                .multilineTextAlignment(.center)
                .padding(StudioSpacing.md)
                .frame(maxWidth: .infinity)
                .background(config.accent.opacity(0.12))
            PaywallView()
        }
    }
}
