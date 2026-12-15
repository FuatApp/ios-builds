import SwiftUI
import SwiftData
import StudioKit
import UserNotifications
import UIKit   // UIApplication.openSettingsURLString

/// Tab „Tresor": Gesamtwert-Karte, Suche, Sektionen nach Garantiestatus, Add-Button mit
/// Free-Limit-Gate (10 Einträge), Swipe-to-Delete und Notification-Denied-Banner.
struct VaultListView: View {
    @Environment(\.modelContext) private var context
    @Environment(SubscriptionManager.self) private var subs
    @Environment(\.appConfig) private var config
    @Environment(\.openURL) private var openURL
    @Query(sort: \PurchaseItem.createdAt, order: .reverse) private var items: [PurchaseItem]

    @State private var searchText = ""
    @State private var showAdd = false
    @State private var showPaywall = false
    @State private var itemToDelete: PurchaseItem?
    @State private var notificationsDenied = false
    @State private var archiveExpanded = false
    @AppStorage("belegtresor.deniedBanner.dismissed") private var bannerDismissed = false

    private let calendar = Calendar.current

    var body: some View {
        NavigationStack {
            Group {
                if items.isEmpty {
                    emptyState
                } else {
                    list
                }
            }
            // Werbeleiste nur auf dieser Übersicht: gepushte Beleg-Details liegen außerhalb, und
            // solange Formular oder Paywall offen sind, bleibt sie ausgeblendet.
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !showAdd && !showPaywall {
                    ShowcaseWindow()
                }
            }
            .navigationTitle("tab.vault")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        addTapped()
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityIdentifier("vault.add")
                }
            }
            .sheet(isPresented: $showAdd) { AddPurchaseView(item: nil) }
            .paywall(isPresented: $showPaywall)
            .confirmationDialog("delete.confirm.title",
                                isPresented: deleteDialogBinding,
                                titleVisibility: .visible,
                                presenting: itemToDelete) { item in
                Button("common.delete", role: .destructive) {
                    VaultActions.delete(item: item, context: context)
                }
                Button("common.cancel", role: .cancel) {}
            } message: { _ in
                Text("delete.confirm.message")
            }
            .task { await refreshNotificationStatus() }
        }
    }

    // MARK: - Liste

    private var list: some View {
        List {
            if notificationsDenied && !bannerDismissed {
                Section { deniedBanner }
            }
            Section { headerCard }
            purchaseSection("vault.section.expiring", expiringItems)
            purchaseSection("vault.section.active", activeItems)
            purchaseSection("vault.section.receiptOnly", receiptOnlyItems)
            archiveSection
        }
        .searchable(text: $searchText, prompt: Text("vault.search.prompt"))
        // Neue Belege gleiten solide in die Liste, gelöschte sauber hinaus — kurze, feste Feder.
        .animation(.spring(duration: 0.35), value: items.count)
    }

    @ViewBuilder
    private func purchaseSection(_ titleKey: LocalizedStringKey, _ sectionItems: [PurchaseItem]) -> some View {
        if !sectionItems.isEmpty {
            Section(titleKey) {
                ForEach(sectionItems) { item in
                    row(for: item)
                }
            }
        }
    }

    @ViewBuilder
    private var archiveSection: some View {
        if !expiredItems.isEmpty {
            Section {
                DisclosureGroup("vault.section.expired", isExpanded: $archiveExpanded) {
                    ForEach(expiredItems) { item in
                        row(for: item)
                    }
                }
            }
        }
    }

    private func row(for item: PurchaseItem) -> some View {
        NavigationLink {
            PurchaseDetailView(item: item)
        } label: {
            PurchaseRow(item: item)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                itemToDelete = item
            } label: {
                Label("common.delete", systemImage: "trash")
            }
        }
    }

    // MARK: - Kopfzeile / Banner / Empty State

    private var headerCard: some View {
        StudioCard {
            VStack(alignment: .leading, spacing: StudioSpacing.xs) {
                HStack(spacing: StudioSpacing.xs) {
                    // „Sicher verwahrt“: das Schloss nickt kurz, wenn ein Beleg dazukommt.
                    Image(systemName: "lock.fill")
                        .font(.studioCaption)
                        .foregroundStyle(.secondary)
                        .symbolEffect(.bounce, value: items.count)
                    Text("vault.header.title")
                        .font(.studioCaption)
                        .foregroundStyle(.secondary)
                }
                Text(formattedCurrency(protectedValue))
                    .font(.studioLargeTitle)
                    .foregroundStyle(config.accent)
                    // Geschützter Wert rollt ziffernweise auf den neuen Stand.
                    .contentTransition(.numericText())
                Text("vault.header.count \(activeWarrantyCount)")
                    .font(.studioCaption)
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
                if receiptOnlyCount > 0 {
                    // Nur-Beleg-Einträge (z. B. Steuerbelege) zählen als verwahrte Belege,
                    // nicht in den geschützten Garantie-Wert.
                    Text("vault.header.receiptOnly \(receiptOnlyCount)")
                        .font(.studioCaption)
                        .foregroundStyle(.secondary)
                        .contentTransition(.numericText())
                }
            }
            // Eine Feder für Wert + Zähler — solide, ohne Nachwackeln.
            .animation(.spring(duration: 0.35), value: protectedValue)
            .animation(.spring(duration: 0.35), value: activeWarrantyCount)
            .animation(.spring(duration: 0.35), value: receiptOnlyCount)
        }
        .accessibilityIdentifier("vault.headerCard")
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.clear)
    }

    private var deniedBanner: some View {
        StudioCard {
            VStack(alignment: .leading, spacing: StudioSpacing.sm) {
                HStack(alignment: .top, spacing: StudioSpacing.sm) {
                    Image(systemName: "exclamationmark.bell")
                        .foregroundStyle(config.accentSecondary)
                    Text("notifications.denied.banner")
                        .font(.studioCaption)
                    Spacer()
                    Button {
                        bannerDismissed = true
                    } label: {
                        Image(systemName: "xmark")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                Button("common.openSettings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                }
                .font(.studioCaption.weight(.semibold))
            }
        }
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.clear)
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("vault.empty.title", systemImage: "archivebox")
        } description: {
            Text("vault.empty.subtitle")
        } actions: {
            Button("add.first") { showAdd = true }
                .buttonStyle(.studio)
                .frame(maxWidth: 260)
        }
    }

    // MARK: - Daten

    private var filteredItems: [PurchaseItem] {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return Array(items) }
        // Case-/diakritik-insensitiv über Name, Händler, Notiz UND lokalisierten Kategorie-Namen.
        return items.filter { item in
            item.name.localizedStandardContains(query)
                || item.retailer.localizedStandardContains(query)
                || item.note.localizedStandardContains(query)
                || item.serialNumber.localizedStandardContains(query)
                || item.category.localizedTitle.localizedStandardContains(query)
        }
    }

    private var expiringItems: [PurchaseItem] {
        filteredItems
            .filter { $0.warrantyStatus(now: .now, calendar: calendar) == .expiringSoon }
            .sorted { $0.warrantyEnd(calendar: calendar) < $1.warrantyEnd(calendar: calendar) }
    }

    private var activeItems: [PurchaseItem] {
        filteredItems
            .filter { $0.warrantyStatus(now: .now, calendar: calendar) == .active }
            .sorted { $0.warrantyEnd(calendar: calendar) < $1.warrantyEnd(calendar: calendar) }
    }

    private var expiredItems: [PurchaseItem] {
        filteredItems
            .filter { $0.warrantyStatus(now: .now, calendar: calendar) == .expired }
            .sorted { $0.warrantyEnd(calendar: calendar) > $1.warrantyEnd(calendar: calendar) }
    }

    /// „Nur Beleg" (0 Garantie-Monate): eigene Sektion, KEIN Archiv — neueste zuerst.
    private var receiptOnlyItems: [PurchaseItem] {
        filteredItems
            .filter { $0.warrantyStatus(now: .now, calendar: calendar) == .receiptOnly }
            .sorted { $0.purchaseDate > $1.purchaseDate }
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

    private var activeWarrantyCount: Int {
        items.filter {
            let status = $0.warrantyStatus(now: .now, calendar: calendar)
            return status == .active || status == .expiringSoon
        }.count
    }

    private var receiptOnlyCount: Int {
        items.filter { $0.warrantyStatus(now: .now, calendar: calendar) == .receiptOnly }.count
    }

    // MARK: - Aktionen

    private func addTapped() {
        // Free-Limit: ab 10 Items (egal welchen Status) öffnet der Add-Button die Paywall.
        if !subs.isPro && items.count >= FreeLimits.maxItems {
            showPaywall = true
        } else {
            showAdd = true
        }
    }

    @MainActor
    private func refreshNotificationStatus() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        notificationsDenied = settings.authorizationStatus == .denied
    }

    private var deleteDialogBinding: Binding<Bool> {
        Binding(
            get: { itemToDelete != nil },
            set: { if !$0 { itemToDelete = nil } }
        )
    }
}

// MARK: - Zeile + Badge (auch in der Ablaufend-Übersicht verwendet)

struct PurchaseRow: View {
    let item: PurchaseItem
    @Environment(\.appConfig) private var config

    private let calendar = Calendar.current

    var body: some View {
        HStack(spacing: StudioSpacing.md) {
            Image(systemName: item.category.symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(config.accent)
                .frame(width: 38, height: 38)
                .background(Circle().fill(config.accent.opacity(0.12)))
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(.studioHeadline)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text(subtitleText)
                    .font(.studioCaption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                Text(formattedCurrency(item.price))
                    .font(.studioCaption.weight(.semibold))
                ExpiryBadge(item: item)
            }
        }
        .padding(.vertical, 2)
    }

    private var subtitleText: String {
        let dateText = item.purchaseDate.formatted(date: .abbreviated, time: .omitted)
        return item.retailer.isEmpty ? dateText : "\(item.retailer) · \(dateText)"
    }
}

/// Ablauf-Badge (Kapsel): grau abgelaufen · petrol „Nur Beleg" · rot 0–7 · orange 8–30 ·
/// gelb 31–90 · grün > 90.
struct ExpiryBadge: View {
    let item: PurchaseItem
    var prominent: Bool = false

    private let calendar = Calendar.current

    var body: some View {
        let days = item.daysRemaining(now: .now, calendar: calendar)
        let status = item.warrantyStatus(now: .now, calendar: calendar)
        badgeText(days: days, status: status)
            .font(prominent ? .studioHeadline : .caption2.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, prominent ? StudioSpacing.md : StudioSpacing.sm)
            .padding(.vertical, prominent ? 6 : 3)
            .background(Capsule().fill(color(days: days, status: status)))
    }

    private func badgeText(days: Int, status: WarrantyStatus) -> Text {
        switch status {
        case .expired:
            return Text("badge.expired")
        case .receiptOnly:
            return Text("badge.receiptOnly")
        case .active, .expiringSoon:
            switch days {
            case 0:
                return Text("badge.today")
            case 1...90:
                return Text("badge.days \(days)")
            default:
                let end = item.warrantyEnd(calendar: calendar)
                return Text("badge.until \(end.formatted(date: .numeric, time: .omitted))")
            }
        }
    }

    private func color(days: Int, status: WarrantyStatus) -> Color {
        switch status {
        case .expired:     return .gray
        case .receiptOnly: return .teal
        case .active, .expiringSoon:
            switch days {
            case 0...7:   return .red
            case 8...30:  return .orange
            case 31...90: return .yellow
            default:      return .green
            }
        }
    }
}

/// Preisformatierung überall gleich: Landeswährung des Nutzers, keine eigene Währungslogik.
func formattedCurrency(_ value: Decimal) -> String {
    value.formatted(.currency(code: Locale.current.currency?.identifier ?? "EUR"))
}
