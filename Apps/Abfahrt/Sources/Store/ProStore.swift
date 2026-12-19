import Foundation
import StoreKit
import WidgetKit

/// Die drei Wege zu „Dashlight Pro". Monat + Jahr sind Auto-Renew-Abos in EINER Gruppe,
/// Lifetime ist der frühere Einmalkauf (Non-Consumable, gleiche Produkt-ID wie vorher).
/// Kein Probeabo, kein Einführungsangebot.
enum ProPlan: String, CaseIterable, Identifiable {
    case yearly, lifetime, monthly // Reihenfolge = Anzeige: Lifetime direkt neben Jahr

    var id: String { rawValue }

    var productID: String {
        switch self {
        case .monthly: return "de.appsjedewoche.abfahrt.pro.monthly"
        case .yearly: return "de.appsjedewoche.abfahrt.pro.yearly"
        case .lifetime: return "de.appsjedewoche.abfahrt.pro"
        }
    }

    var isSubscription: Bool { self != .lifetime }

    /// Reihenfolge, falls mehrere Berechtigungen gleichzeitig bestehen: Lifetime schlägt Abo.
    var rank: Int {
        switch self {
        case .lifetime: return 3
        case .yearly: return 2
        case .monthly: return 1
        }
    }

    init?(productID: String) {
        guard let plan = ProPlan.allCases.first(where: { $0.productID == productID }) else { return nil }
        self = plan
    }
}

/// Ein anzeigbares Angebot: Preise kommen ausschließlich aus StoreKit (`displayPrice`).
struct PlanOffer: Identifiable, Equatable {
    let plan: ProPlan
    let price: Decimal
    let displayPrice: String
    /// Nur Jahresabo: rechnerischer Monatspreis im Format des Produkts.
    let perMonthText: String?

    var id: String { plan.rawValue }
}

/// „Dashlight Pro" über StoreKit 2: Monats-/Jahresabo oder Lifetime. Kein Server.
/// Quelle der Wahrheit: `Transaction.currentEntitlements`; gespiegelt nach
/// `SharedStore.isPro`, damit Widgets (und die Werbung) ohne StoreKit entscheiden können.
@MainActor
final class ProStore: ObservableObject {
    /// Abwärtskompatibel: die Lifetime-ID ist die alte Einmalkauf-ID.
    nonisolated static let productID = ProPlan.lifetime.productID
    nonisolated static let allProductIDs = ProPlan.allCases.map(\.productID)

    enum Activity: Equatable { case purchasing, restoring }
    enum LoadState: Equatable { case idle, loading, loaded, failed }

    @Published private(set) var offers: [ProPlan: PlanOffer] = [:]
    @Published private(set) var loadState: LoadState = .idle
    @Published private(set) var isPro: Bool
    /// Welche Berechtigung Pro gerade trägt (nil = gratis oder unbekannt).
    @Published private(set) var activePlan: ProPlan?
    @Published private(set) var activity: Activity?
    @Published var selectedPlan: ProPlan = .yearly
    @Published var message: String?

    private var products: [ProPlan: Product] = [:]
    /// Gesetzt in UI-Tests/Screenshots: fester Status, kein StoreKit-Zugriff.
    private let fixedStatus: Bool?
    /// UI-Test `-uitestStoreFail`: Produktabruf schlägt fest fehl (prüft „Neu laden").
    private let fixedLoadFails: Bool
    private var listener: Task<Void, Never>?

    init(fixedStatus: Bool?, fixedLoadFails: Bool = false) {
        self.fixedStatus = fixedStatus
        self.fixedLoadFails = fixedLoadFails
        if let fixedStatus {
            isPro = fixedStatus
            activePlan = fixedStatus ? .yearly : nil
            SharedStore.shared.isPro = fixedStatus
            return
        }
        isPro = SharedStore.shared.isPro
        listener = Task { [weak self] in
            for await update in Transaction.updates {
                if case .verified(let transaction) = update {
                    await transaction.finish()
                }
                await self?.syncEntitlement()
            }
        }
    }

    deinit { listener?.cancel() }

    var isLoadingProducts: Bool { loadState == .loading || loadState == .idle }
    var productsFailed: Bool { loadState == .failed }
    var selectedOffer: PlanOffer? { offers[selectedPlan] }

    /// Ersparnis des Jahresabos gegenüber 12 × Monat, in ganzen Prozent (nur wenn > 0).
    var yearlySavingsPercent: Int? {
        guard let y = offers[.yearly]?.price, let m = offers[.monthly]?.price else { return nil }
        return ProStore.savingsPercent(yearly: y, monthly: m)
    }

    func start() async {
        await syncEntitlement()
        await loadOffersIfMissing()
    }

    /// Preise übers Netz (`Product.products`). Seit 1.1 getrennt vom Kaufstatus, damit Werbung und
    /// iOS-Tracking-Abfrage beim Start nicht auf das Netz warten (`syncEntitlement` ist lokal).
    func loadOffersIfMissing() async {
        guard fixedStatus == nil else {
            if offers.isEmpty { await loadProducts() }
            return
        }
        if offers.count < ProPlan.allCases.count { await loadProducts() }
    }

    func loadProducts() async {
        guard loadState != .loading else { return }
        loadState = .loading
        if fixedStatus != nil {
            loadFixture()
            return
        }
        do {
            let loaded = try await Product.products(for: Self.allProductIDs)
            var map: [ProPlan: Product] = [:]
            for product in loaded {
                if let plan = ProPlan(productID: product.id) { map[plan] = product }
            }
            products = map
            offers = Dictionary(uniqueKeysWithValues: map.map { ($0.key, Self.offer(for: $0.key, product: $0.value)) })
            // Kein einziges Produkt = gescheitert → „Neu laden"; fehlt nur eins, wird ein anderes vorgewählt.
            loadState = map.isEmpty ? .failed : .loaded
            if offers[selectedPlan] == nil, let first = ProPlan.allCases.first(where: { offers[$0] != nil }) {
                selectedPlan = first
            }
        } catch {
            loadState = .failed
        }
    }

    /// NUR Automation (`-uitest`/`-uiScreenshots`): kein StoreKit im Simulator-Test. Die Werte
    /// spiegeln Abfahrt.storekit; im echten Betrieb kommt jeder Preis aus `Product.displayPrice`.
    private func loadFixture() {
        guard !fixedLoadFails else {
            offers = [:]
            loadState = .failed
            return
        }
        let style = Decimal.FormatStyle.Currency(code: Locale.current.currency?.identifier ?? "EUR")
        let fixture: [(ProPlan, String)] = [(.monthly, "5.99"), (.yearly, "34.99"), (.lifetime, "39.99")]
        var map: [ProPlan: PlanOffer] = [:]
        for (plan, raw) in fixture {
            let price = Decimal(string: raw) ?? 0
            map[plan] = PlanOffer(plan: plan, price: price, displayPrice: price.formatted(style),
                                  perMonthText: plan == .yearly ? Self.monthlyEquivalent(of: price).formatted(style) : nil)
        }
        offers = map
        loadState = .loaded
    }

    private static func offer(for plan: ProPlan, product: Product) -> PlanOffer {
        let perMonth: String? = plan == .yearly
            ? monthlyEquivalent(of: product.price).formatted(product.priceFormatStyle)
            : nil
        return PlanOffer(plan: plan, price: product.price, displayPrice: product.displayPrice, perMonthText: perMonth)
    }

    // MARK: Reine Rechnungen (Unit-Tests)

    nonisolated static func monthlyEquivalent(of yearly: Decimal) -> Decimal {
        yearly / 12
    }

    nonisolated static func savingsPercent(yearly: Decimal, monthly: Decimal) -> Int? {
        let full = monthly * 12
        guard full > 0, yearly < full else { return nil }
        let ratio = NSDecimalNumber(decimal: (full - yearly) / full).doubleValue
        let percent = Int((ratio * 100).rounded(.down))
        return percent > 0 ? percent : nil
    }

    /// Gibt diese Transaktion Pro? Lifetime: solange nicht erstattet. Abo: zusätzlich nicht abgelaufen.
    nonisolated static func grantsPro(productID: String, revocationDate: Date?, expirationDate: Date?, now: Date) -> Bool {
        guard ProPlan(productID: productID) != nil, revocationDate == nil else { return false }
        if let expirationDate { return expirationDate > now }
        return true
    }

    /// Stärkster Plan unter den gültigen Berechtigungen.
    nonisolated static func strongestPlan(_ plans: [ProPlan]) -> ProPlan? {
        plans.max { $0.rank < $1.rank }
    }

    // MARK: Berechtigung

    /// Kaufstatus allein aus den lokal gespeicherten StoreKit-Transaktionen — ohne Produktabruf.
    func syncEntitlement() async {
        guard fixedStatus == nil else { return }
        var plans: [ProPlan] = []
        let now = Date()
        for await entitlement in Transaction.currentEntitlements {
            guard case .verified(let t) = entitlement,
                  Self.grantsPro(productID: t.productID, revocationDate: t.revocationDate,
                                 expirationDate: t.expirationDate, now: now),
                  let plan = ProPlan(productID: t.productID) else { continue }
            plans.append(plan)
        }
        apply(Self.strongestPlan(plans))
    }

    private func apply(_ plan: ProPlan?) {
        let owned = plan != nil
        let changed = owned != isPro || SharedStore.shared.isPro != owned
        isPro = owned
        activePlan = plan
        SharedStore.shared.isPro = owned
        if changed {
            WidgetCenter.shared.reloadAllTimelines()
            TripActions.notifyChanged()
        }
    }

    // MARK: Kauf

    func purchase() async {
        guard fixedStatus == nil, activity == nil else { return }
        if products[selectedPlan] == nil { await loadProducts() }
        guard let product = products[selectedPlan] else {
            message = L("store.error.unavailable")
            return
        }
        activity = .purchasing
        defer { activity = nil }
        do {
            switch try await product.purchase() {
            case .success(.verified(let transaction)):
                await transaction.finish()
                await syncEntitlement()
                // Falls currentEntitlements noch nachhängt: die eben bestätigte Transaktion zählt.
                if !isPro { apply(ProPlan(productID: transaction.productID)) }
            case .success(.unverified):
                message = L("store.error.unverified")
            case .pending:
                message = L("store.pending")
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            message = L("store.error.generic")
        }
    }

    func restore() async {
        guard fixedStatus == nil else {
            message = isPro ? L("store.restore.done") : L("store.restore.nothing")
            return
        }
        guard activity == nil else { return }
        activity = .restoring
        defer { activity = nil }
        do {
            try await AppStore.sync()
        } catch {
            // Abbruch der Anmeldung ist kein Fehler im eigentlichen Sinn; Status trotzdem prüfen.
        }
        await syncEntitlement()
        message = isPro ? L("store.restore.done") : L("store.restore.nothing")
    }
}

/// Paywall erscheint EINMAL von selbst nach dem ersten Aha-Moment (erster gesicherter
/// Parkplatz oder abgeschlossener Einrichtungs-Check). Danach nur noch über Knöpfe.
struct PaywallTrigger {
    static let key = "paywall.autoShown"
    let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    var alreadyShown: Bool { defaults.bool(forKey: Self.key) }

    /// true = jetzt zeigen (und gleich als gezeigt merken).
    func consume(isPro: Bool) -> Bool {
        guard !isPro, !alreadyShown else { return false }
        defaults.set(true, forKey: Self.key)
        return true
    }

    func reset() { defaults.removeObject(forKey: Self.key) }
}
