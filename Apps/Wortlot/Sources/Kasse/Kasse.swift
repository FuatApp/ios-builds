import Foundation
import StoreKit

/// Kauf über StoreKit 2: Jahresabo (7 Tage gratis für Neukunden) oder einmal Lifetime.
@MainActor
final class Kasse: ObservableObject {
    static let yearly = "de.appsjedewoche.wortlot.pro.year"
    static let lifetime = "de.appsjedewoche.wortlot.pro.life"
    static let catalog = [yearly, lifetime]
    /// Anzeigepreise, solange der Store (noch) nichts geliefert hat — gleich der Wortlot.storekit.
    static let shelfPrice: [String: Decimal] = [yearly: Decimal(string: "29.99") ?? 29.99, lifetime: Decimal(string: "49.99") ?? 49.99]

    enum Receipt: Equatable {
        case none
        case bought
        case pending
        case failed
        case nothingToRestore
    }

    @Published private(set) var products: [String: Product] = [:]
    @Published private(set) var unlocked = false
    @Published private(set) var working = false
    @Published var outcome: Receipt = .none
    @Published private(set) var trialOffered = true

    private let pinned: Bool
    private var ledgerWatch: Task<Void, Never>?

    init(pinnedPro: Bool) {
        pinned = pinnedPro
        unlocked = pinnedPro
    }

    var isPro: Bool { unlocked }

    func open() async {
        if ledgerWatch == nil {
            ledgerWatch = Task { [weak self] in
                for await ledgerChange in Transaction.updates {
                    if case .verified(let deal) = ledgerChange { await deal.finish() }
                    await self?.recheck()
                }
            }
        }
        await fetch()
        await recheck()
    }

    func fetch() async {
        guard let found = try? await Product.products(for: Kasse.catalog) else { return }
        var map: [String: Product] = [:]
        for item in found { map[item.id] = item }
        products = map
        if let plan = map[Kasse.yearly]?.subscription {
            trialOffered = await plan.isEligibleForIntroOffer
        }
    }

    func recheck() async {
        guard !pinned else { return }
        var owns = false
        for await claim in Transaction.currentEntitlements {
            guard case .verified(let deal) = claim, Kasse.catalog.contains(deal.productID), deal.revocationDate == nil else { continue }
            if let end = deal.expirationDate, end < Date() { continue }
            owns = true
        }
        unlocked = owns
    }

    func purchase(_ id: String) async {
        guard let product = products[id] else {
            await fetch()
            if products[id] == nil { outcome = .failed }
            return
        }
        working = true
        defer { self.working = false }
        do {
            let storeAnswer = try await product.purchase()
            switch storeAnswer {
            case .success(let verdict):
                if case .verified(let deal) = verdict {
                    await deal.finish()
                    await recheck()
                    outcome = unlocked ? .bought : .failed
                } else {
                    outcome = .failed
                }
            case .pending:
                outcome = .pending
            case .userCancelled: outcome = .none
            @unknown default:
                outcome = .none
            }
        } catch {
            outcome = .failed
        }
    }

    func reclaim() async {
        working = true
        defer { self.working = false }
        try? await AppStore.sync()
        await recheck()
        outcome = unlocked ? .bought : .nothingToRestore
    }

    // MARK: Anzeige

    /// Preis aus dem Store; vorher der Preis der Konfiguration in Euro.
    func displayPrice(_ id: String) -> String {
        if let product = products[id] { return product.displayPrice }
        let amount = Kasse.shelfPrice[id] ?? 0
        return amount.formatted(.currency(code: "EUR"))
    }

    /// Jahrespreis umgerechnet auf einen Monat (kleine Zeile unter dem Jahresabo).
    func monthlyShare() -> String {
        if let product = products[Kasse.yearly] {
            return (product.price / 12).formatted(product.priceFormatStyle)
        }
        let amount = (Kasse.shelfPrice[Kasse.yearly] ?? 0) / 12
        return amount.formatted(.currency(code: "EUR"))
    }
}
