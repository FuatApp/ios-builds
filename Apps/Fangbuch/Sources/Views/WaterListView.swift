import SwiftUI
import SwiftData
import StudioKit

/// Tab 2 — Gewässer-Liste (§6.5). Anlage ist Free und unbegrenzt.
struct WaterListView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: [SortDescriptor(\Water.name)]) private var waters: [Water]

    @State private var showAdd = false
    @State private var pendingDelete: Water?
    @State private var blockedWater: Water?

    var body: some View {
        NavigationStack {
            Group {
                if waters.isEmpty {
                    emptyState
                } else {
                    list
                }
            }
            .navigationTitle("tab.waters")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showAdd = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityIdentifier("water.list.add")
                }
            }
            .sheet(isPresented: $showAdd) { AddEditWaterView() }
            .confirmationDialog("water.delete.confirm", isPresented: deleteDialogBinding,
                                titleVisibility: .visible) {
                Button("common.delete", role: .destructive) {
                    if let water = pendingDelete {
                        withAnimation { context.delete(water) }
                    }
                    pendingDelete = nil
                }
                Button("common.cancel", role: .cancel) { pendingDelete = nil }
            }
            // §4.2: Gewässer mit Fängen kann NICHT gelöscht werden — erklärender Dialog.
            .alert("water.delete.blocked.title", isPresented: blockedAlertBinding) {
                Button("common.ok", role: .cancel) { blockedWater = nil }
            } message: {
                Text("water.delete.blocked \(blockedWater?.name ?? "") \(blockedWater?.catches.count ?? 0)")
            }
            .navigationDestination(for: Water.self) { water in
                WaterDetailView(water: water)
            }
            // Fänge-Links aus dem Gewässer-Detail (gleicher NavigationStack).
            .navigationDestination(for: Catch.self) { entry in
                CatchDetailView(entry: entry)
            }
        }
    }

    private var deleteDialogBinding: Binding<Bool> {
        Binding(get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } })
    }

    private var blockedAlertBinding: Binding<Bool> {
        Binding(get: { blockedWater != nil },
                set: { if !$0 { blockedWater = nil } })
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("water.empty.title", systemImage: "drop.fill")
        } description: {
            Text("water.empty.subtitle")
        } actions: {
            Button("water.empty.cta") { showAdd = true }
                .buttonStyle(.studio)
                .frame(maxWidth: 260)
                .accessibilityIdentifier("water.empty.cta")
        }
    }

    private var list: some View {
        List {
            ForEach(waters) { water in
                NavigationLink(value: water) {
                    WaterRow(water: water)
                }
                .swipeActions {
                    Button("common.delete", systemImage: "trash", role: .destructive) {
                        if water.catches.isEmpty {
                            pendingDelete = water
                        } else {
                            blockedWater = water
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Zeile (§6.5)

private struct WaterRow: View {
    let water: Water

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: water.name)
                .font(.studioHeadline)
                .lineLimit(1)
                .accessibilityIdentifier("water.row")
            Text(verbatim: subtitle)
                .font(.studioCaption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }

    private var subtitle: String {
        let countText = String(localized: "water.row.catches \(water.catches.count)")
        if let lastDate = water.catches.map(\.date).max() {
            let dateText = lastDate.formatted(date: .abbreviated, time: .omitted)
            return countText + " · " + String(localized: "water.row.last \(dateText)")
        }
        return countText
    }
}
