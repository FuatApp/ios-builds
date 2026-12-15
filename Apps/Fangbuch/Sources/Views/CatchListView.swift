import SwiftUI
import SwiftData
import UIKit
import StudioKit

/// Tab 1 — Fang-Liste, nach Monat gruppiert (§6.2), mit Fangliste-Export-Einstieg.
struct CatchListView: View {
    @Environment(\.modelContext) private var context
    @Environment(SubscriptionManager.self) private var subs
    @Query(sort: [SortDescriptor(\Catch.date, order: .reverse),
                  SortDescriptor(\Catch.createdAt, order: .reverse)])
    private var catches: [Catch]

    @State private var showAdd = false
    @State private var showExport = false
    @State private var showReportPaywall = false
    @State private var pendingDelete: Catch?
    /// Trigger für den einmaligen Fisch-Bounce im Empty-State.
    @State private var emptyFishBounce = false

    private var calendar: Calendar { .current }

    private struct MonthGroup: Identifiable {
        let id: Date
        let catches: [Catch]
        var fishCount: Int { catches.reduce(0) { $0 + $1.count } }
    }

    private var groups: [MonthGroup] {
        let grouped = Dictionary(grouping: catches) { entry in
            calendar.dateInterval(of: .month, for: entry.date)?.start
                ?? calendar.startOfDay(for: entry.date)
        }
        return grouped.keys.sorted(by: >).map { MonthGroup(id: $0, catches: grouped[$0] ?? []) }
    }

    /// B2: Fänge, die aktuell einen Allzeit-Rekord ihrer Art halten (Länge oder Gewicht).
    private var recordIDs: Set<UUID> {
        PersonalBests.recordIDs(catches: catches.map(\.statsInput))
    }

    /// Einträge im Kalenderjahr des heutigen Datums (Free-Limit-Hinweis, §6.2).
    private var entriesThisYear: Int {
        let year = calendar.component(.year, from: .now)
        return catches.reduce(0) { total, entry in
            calendar.component(.year, from: entry.date) == year ? total + 1 : total
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if catches.isEmpty {
                    emptyState
                } else {
                    list
                }
            }
            .navigationTitle("tab.catches")
            // Gratisversion: Banner unter der Liste, ausgeblendet solange ein Sheet offen ist.
            .jettyBoard(suppressedWhile: showAdd || showExport || showReportPaywall)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        if subs.isPro {
                            showExport = true
                        } else {
                            showReportPaywall = true
                        }
                    } label: {
                        Label("report.button", systemImage: "doc.text")
                    }
                    .accessibilityIdentifier("catch.list.reportButton")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showAdd = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityIdentifier("catch.list.add")
                }
            }
            .sheet(isPresented: $showAdd) { AddEditCatchView() }
            .sheet(isPresented: $showExport) { ClubReportExportView() }
            .sheet(isPresented: $showReportPaywall) { ReportPaywallSheet() }
            .confirmationDialog("catch.delete.confirm",
                                isPresented: deleteDialogBinding,
                                titleVisibility: .visible) {
                Button("common.delete", role: .destructive) {
                    if let entry = pendingDelete {
                        withAnimation { context.delete(entry) }
                    }
                    pendingDelete = nil
                }
                Button("common.cancel", role: .cancel) { pendingDelete = nil }
            }
            .navigationDestination(for: Catch.self) { entry in
                CatchDetailView(entry: entry)
            }
        }
    }

    private var deleteDialogBinding: Binding<Bool> {
        Binding(get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } })
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("catch.empty.title", systemImage: "fish.circle.fill")
                // Der Fisch begrüßt mit einem kurzen Bounce — Vorfreude auf den ersten Fang.
                .symbolEffect(.bounce, value: emptyFishBounce)
        } description: {
            Text("catch.empty.subtitle")
        } actions: {
            Button("catch.empty.cta") { showAdd = true }
                .buttonStyle(.studio)
                .frame(maxWidth: 260)
                .accessibilityIdentifier("catch.empty.cta")
        }
        .onAppear { emptyFishBounce.toggle() }
    }

    private var list: some View {
        let records = recordIDs
        return List {
            ForEach(groups) { group in
                Section {
                    ForEach(group.catches) { entry in
                        NavigationLink(value: entry) {
                            CatchRow(entry: entry, isRecord: records.contains(entry.id))
                        }
                        // Stolzer Fang-Moment: neuer Eintrag ploppt von 0.8 auf volle Größe.
                        .transition(.scale(scale: 0.8).combined(with: .opacity))
                        .swipeActions {
                            Button("common.delete", systemImage: "trash", role: .destructive) {
                                pendingDelete = entry
                            }
                        }
                    }
                } header: {
                    HStack {
                        Text(group.id, format: .dateTime.month(.wide).year())
                        Spacer()
                        Text(verbatim: "×\(group.fishCount)")
                            // Monats-Zähler rollt beim neuen Fang mit.
                            .contentTransition(.numericText())
                    }
                }
            }
            // Dezenter Free-Limit-Hinweis bei 12–15 Einträgen im laufenden Jahr (§6.2).
            if !subs.isPro, FreeLimit.hintRange.contains(entriesThisYear) {
                Section {
                } footer: {
                    Text("catch.freeLimit.hint \(entriesThisYear)")
                        .font(.studioCaption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        // Spring-Feder für den Fang-Moment: Einträge erscheinen/verschwinden mit Stolz-Pop.
        .animation(.spring(response: 0.4, dampingFraction: 0.7), value: catches.count)
    }
}

// MARK: - Zeile (§6.2)

private struct CatchRow: View {
    let entry: Catch
    let isRecord: Bool

    var body: some View {
        HStack(spacing: StudioSpacing.md) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: StudioSpacing.xs) {
                    // Test-Lektion: Identifier auf dem Text, NIE auf dem Zellen-Container.
                    Text(verbatim: titleText)
                        .font(.studioHeadline)
                        .lineLimit(1)
                        .accessibilityIdentifier("catch.row")
                    if isRecord {
                        // B2: der Fang hält aktuell den Arten-Rekord (Länge oder Gewicht).
                        Label("catch.pb.badge", systemImage: "trophy.fill")
                            .labelStyle(.iconOnly)
                            .font(.caption)
                            .foregroundStyle(.yellow)
                            .accessibilityIdentifier("catch.row.pb")
                    }
                }
                if let waterName = entry.water?.name {
                    Text(verbatim: waterName)
                        .font(.studioCaption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Text(entry.date, format: .dateTime.day(.twoDigits).month(.twoDigits).year())
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if let measurements = CatchFormatters.measurementsShort(
                lengthCm: entry.lengthCm, weightGrams: entry.weightGrams) {
                Text(verbatim: measurements)
                    .font(.studioCaption)
                    .foregroundStyle(.secondary)
            }
            if let data = entry.photoData, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
            }
        }
        .padding(.vertical, 2)
    }

    private var titleText: String {
        entry.count > 1 ? "\(entry.speciesName) ×\(entry.count)" : entry.speciesName
    }
}
