import Foundation
import StoreKit

/// StoreKit 2: Abo-Gruppe „Fingra Pro“ (Monat, Jahr mit 7 Tagen gratis) und Lifetime.
/// Preise kommen immer aus dem Store (`displayPrice`), nie aus dem Code.
@MainActor
final class FingraPurchases: ObservableObject {
    static let monthlyID = "de.appsjedewoche.fingra.pro.monthly"
    static let yearlyID = "de.appsjedewoche.fingra.pro.yearly"
    static let lifetimeID = "de.appsjedewoche.fingra.pro.lifetime"
    static let allIDs = [yearlyID, monthlyID, lifetimeID]

    enum LoadState: Equatable {
        case idle, loading, loaded, failed
    }

    /// Ein Angebot auf der Paywall. `product` fehlt nur bei Automation (Testpreise, siehe `fillAutomationPrices`).
    struct Offer: Identifiable {
        let id: String
        let displayPrice: String
        let product: Product?
    }

    @Published private(set) var products: [Product] = []
    @Published private(set) var offers: [Offer] = []
    @Published private(set) var loadState: LoadState = .idle
    @Published private(set) var isPro = false
    /// Gratiszeitraum nur anzeigen, wenn der Account ihn noch bekommt (sonst Bait-and-Switch).
    @Published private(set) var trialEligible = false
    @Published private(set) var busy = false
    @Published var message: String?

    private var updates: Task<Void, Never>?

    init() {
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                if case .verified(let transaction) = result {
                    await transaction.finish()
                }
                await self?.reconcileEntitlements()
            }
        }
    }

    deinit {
        updates?.cancel()
    }

    func product(_ id: String) -> Product? { products.first { $0.id == id } }

    func offer(_ id: String) -> Offer? { offers.first { $0.id == id } }

    func load() async {
        guard loadState != .loading else { return }
        if LaunchOptions.current.resetsState {
            fillAutomationPrices()
            return
        }
        loadState = .loading
        do {
            let found = try await Product.products(for: Self.allIDs)
            products = Self.allIDs.compactMap { id in found.first { $0.id == id } }
            offers = products.map { Offer(id: $0.id, displayPrice: $0.displayPrice, product: $0) }
            if let sub = product(Self.yearlyID)?.subscription, sub.introductoryOffer != nil {
                trialEligible = await sub.isEligibleForIntroOffer
            } else {
                trialEligible = false
            }
            loadState = offers.isEmpty ? .failed : .loaded
        } catch {
            loadState = .failed
        }
    }

    /// NUR Automation (UI-Tests/Screenshots per Launch-Argument): StoreKit liefert im
    /// Simulator-UI-Test keine Produkte. Die Werte spiegeln Fingra.storekit; im echten Betrieb
    /// kommt jeder Preis aus `Product.displayPrice`. Kaufen ist hier nicht möglich.
    private func fillAutomationPrices() {
        let currency = Locale.current.currency?.identifier ?? "EUR"
        let style = Decimal.FormatStyle.Currency(code: currency)
        // US-Screenshots zeigen die echten US-Preise aus ASC (8,99 / 44,99 / 119,99 $), sonst die EUR-Preise.
        let fixture: [(String, String)] = currency == "USD"
            ? [(Self.yearlyID, "44.99"), (Self.monthlyID, "8.99"), (Self.lifetimeID, "119.99")]
            : [(Self.yearlyID, "49.99"), (Self.monthlyID, "9.99"), (Self.lifetimeID, "129.99")]
        offers = fixture.map { id, raw in
            Offer(id: id, displayPrice: (Decimal(string: raw) ?? 0).formatted(style), product: nil)
        }
        trialEligible = true
        loadState = .loaded
    }

    @discardableResult
    func purchase(_ product: Product) async -> Bool {
        busy = true
        defer { busy = false }
        do {
            switch try await product.purchase() {
            case .success(let verification):
                guard case .verified(let transaction) = verification else {
                    message = String(localized: "buy.fail.unverified")
                    return false
                }
                await transaction.finish()
                await reconcileEntitlements()
                return isPro
            case .pending:
                message = String(localized: "buy.waiting")
                return false
            case .userCancelled:
                return false
            @unknown default:
                return false
            }
        } catch {
            message = String(localized: "buy.fail.generic")
            return false
        }
    }

    func recoverPurchases() async {
        busy = true
        defer { busy = false }
        do {
            try await AppStore.sync()
        } catch {
            message = String(localized: "buy.fail.restore")
        }
        await reconcileEntitlements()
        if !isPro, message == nil { message = String(localized: "buy.restore.empty") }
    }

    func reconcileEntitlements() async {
        var pro = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let t) = result, Self.allIDs.contains(t.productID), t.revocationDate == nil {
                pro = true
            }
        }
        isPro = pro
    }
}
