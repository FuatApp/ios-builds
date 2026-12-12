import Foundation
import StoreKit

/// Kauf über StoreKit 2: Jahresabo (7 Tage gratis für Neukunden) oder einmal Lifetime.
@MainActor
final class Kasse: ObservableObject {
    static let yearly = "de.appsjedewoche.tiefwort.pro.year"
    static let lifetime = "de.appsjedewoche.tiefwort.pro.life"
    static let catalog = [yearly, lifetime]
    /// Musterpreise nur für UI-Test und Vorführzustand (gleich der Tiefwort.storekit). Nutzer sehen nie einen festen Preis.
    static let shelfPrice: [String: Decimal] = [yearly: Decimal(string: "29.99") ?? 29.99, lifetime: Decimal(string: "49.99") ?? 49.99]

    enum Receipt: Equatable {
        case none
        case bought
        case pending
        case failed
        case nothingToRestore
    }

    /// Stand der Preisabfrage für die Pro-Seite.
    enum PriceTide: Equatable {
        case idle
        case loading
        case ready
        case failed
    }

    @Published private(set) var products: [String: Product] = [:]
    @Published private(set) var shelfState: PriceTide = .idle
    @Published private(set) var unlocked = false
    /// Erst wahr, wenn der Kaufstatus geprüft ist. Vorher startet keine Werbung.
    @Published private(set) var settled = false
    @Published private(set) var working = false
    @Published var outcome: Receipt = .none
    @Published private(set) var trialOffered = false

    private let pinned: Bool
    private let sample: Bool
    private var ledgerWatch: Task<Void, Never>?

    init(pinnedPro: Bool, sample: Bool = false) {
        pinned = pinnedPro
        self.sample = sample
        unlocked = pinnedPro
        settled = pinnedPro || sample
        trialOffered = sample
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
        // Erst der Kaufstatus (liegt auf dem Gerät), dann die Preise (Netz).
        await recheck()
        settled = true
        await fetch()
    }

    func fetch() async {
        guard !sample, shelfState != .loading else { return }
        shelfState = .loading
        var map: [String: Product] = [:]
        for item in (try? await Product.products(for: Kasse.catalog)) ?? [] { map[item.id] = item }
        let gift = await Kasse.freeWeek(of: map[Kasse.yearly])
        guard !map.isEmpty else {
            shelfState = products.isEmpty ? .failed : .ready
            return
        }
        trialOffered = gift
        products = map
        shelfState = .ready
    }

    /// „7 Tage gratis“ nur, wenn das Abo diese Woche wirklich anbietet und der Nutzer sie noch bekommt.
    private static func freeWeek(of product: Product?) async -> Bool {
        guard let plan = product?.subscription, let gift = plan.introductoryOffer, gift.paymentMode == .freeTrial else { return false }
        let week = (gift.period.unit == .week && gift.period.value == 1) || (gift.period.unit == .day && gift.period.value == 7)
        guard week else { return false }
        return await plan.isEligibleForIntroOffer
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
            outcome = .failed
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

    /// Preis aus dem Store; nil, solange keiner geladen ist.
    func displayPrice(_ id: String) -> String? {
        if let product = products[id] { return product.displayPrice }
        guard sample, let amount = Kasse.shelfPrice[id] else { return nil }
        return amount.formatted(.currency(code: "EUR"))
    }

    /// Jahrespreis umgerechnet auf einen Monat (kleine Zeile unter dem Jahresabo).
    func monthlyShare() -> String? {
        if let product = products[Kasse.yearly] {
            return (product.price / 12).formatted(product.priceFormatStyle)
        }
        guard sample, let year = Kasse.shelfPrice[Kasse.yearly] else { return nil }
        return (year / 12).formatted(.currency(code: "EUR"))
    }
}
