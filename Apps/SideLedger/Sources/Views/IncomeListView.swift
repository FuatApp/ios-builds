import SwiftUI
import SwiftData
import StudioKit

/// Tab 1 — Einnahmen-Liste, nach Kalendermonat gruppiert (§7).
struct IncomeListView: View {
    @Environment(\.modelContext) private var context
    @Environment(TaxSettings.self) private var settings
    @Environment(SubscriptionManager.self) private var subs
    @Query(sort: [SortDescriptor(\IncomeEntry.date, order: .reverse),
                  SortDescriptor(\IncomeEntry.createdAt, order: .reverse)])
    private var entries: [IncomeEntry]

    @State private var showAdd = false
    @State private var editingEntry: IncomeEntry?

    private var calendar: Calendar { .current }

    private struct MonthGroup: Identifiable {
        let id: Date
        let entries: [IncomeEntry]
        var grossCents: Int { entries.reduce(0) { $0 + $1.amountCents } }
    }

    private var groups: [MonthGroup] {
        let grouped = Dictionary(grouping: entries) { entry in
            calendar.dateInterval(of: .month, for: entry.date)?.start
                ?? calendar.startOfDay(for: entry.date)
        }
        return grouped.keys.sorted(by: >).map { MonthGroup(id: $0, entries: grouped[$0] ?? []) }
    }

    /// Einnahmen im AKTUELLEN Kalendermonat (für den Free-Limit-Hinweis).
    private var currentMonthCount: Int {
        TaxEstimator.entryCount(inMonthOf: .now, dates: entries.map(\.date), calendar: calendar)
    }

    private var showVatBadge: Bool {
        settings.mode == .germanTariff && !settings.isKleinunternehmer
    }

    var body: some View {
        NavigationStack {
            Group {
                if entries.isEmpty {
                    emptyState
                } else {
                    list
                }
            }
            .navigationTitle("tab.income")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showAdd = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityIdentifier("income.add")
                }
            }
            .sheet(isPresented: $showAdd) { QuickAddSheet() }
            .sheet(item: $editingEntry) { QuickAddSheet(entry: $0) }
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("income.empty.title", systemImage: "tray.fill")
        } description: {
            Text("income.empty.subtitle")
        } actions: {
            Button("income.empty.cta") { showAdd = true }
                .buttonStyle(.studio)
                .frame(maxWidth: 260)
                .accessibilityIdentifier("income.empty.cta")
        }
    }

    private var list: some View {
        List {
            ForEach(groups) { group in
                Section {
                    ForEach(group.entries) { entry in
                        Button {
                            editingEntry = entry
                        } label: {
                            IncomeRow(entry: entry,
                                      currencyCode: settings.snapshot.currencyCode,
                                      showVatBadge: showVatBadge)
                        }
                        .buttonStyle(.plain)
                        .swipeActions {
                            Button("common.delete", systemImage: "trash", role: .destructive) {
                                delete(entry)
                            }
                        }
                    }
                } header: {
                    HStack {
                        Text(group.id, format: .dateTime.month(.wide).year())
                        Spacer()
                        // Monatssumme rollt, wenn Einnahmen dazukommen oder wegfallen.
                        Text(group.grossCents.asCurrency(code: settings.snapshot.currencyCode))
                            .contentTransition(.numericText(value: Double(group.grossCents)))
                            .animation(.spring(response: 0.5, dampingFraction: 0.9), value: group.grossCents)
                    }
                }
            }
            // Dezenter Free-Limit-Hinweis bei 8–10 Einträgen im aktuellen Monat (§7).
            if !subs.isPro, (8...10).contains(currentMonthCount) {
                Section {
                } footer: {
                    Text("income.freeLimit.hint \(currentMonthCount)")
                        .font(.studioCaption)
                        .foregroundStyle(.secondary)
                }
            }
            // Gratisversion: Werbeplatz ganz am Ende der Übersicht, scrollt mit, überdeckt nichts.
            AdSlotSection()
        }
    }

    private func delete(_ entry: IncomeEntry) {
        withAnimation {
            context.delete(entry)
        }
        WidgetBridge.refresh(context, settings: settings.snapshot)
    }
}

private struct IncomeRow: View {
    let entry: IncomeEntry
    let currencyCode: String
    let showVatBadge: Bool

    var body: some View {
        HStack(spacing: StudioSpacing.md) {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.amountCents.asCurrency(code: currencyCode))
                    .font(.studioHeadline)
                Text(subtitle)
                    .font(.studioCaption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if showVatBadge {
                Text(verbatim: "\(entry.vatRateRaw) %")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, StudioSpacing.sm)
                    .padding(.vertical, StudioSpacing.xs)
                    .background(Capsule().fill(Color(.tertiarySystemFill)))
            }
        }
        .padding(.vertical, 2)
    }

    private var subtitle: String {
        let dateText = entry.date.formatted(date: .abbreviated, time: .omitted)
        if let client = entry.client, !client.isEmpty {
            return "\(client) · \(dateText)"
        }
        return dateText
    }
}
