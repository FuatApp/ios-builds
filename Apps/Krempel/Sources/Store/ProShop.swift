import Foundation
import StoreKit

/// StoreKit 2: genau ein Non-Consumable „Krempel Pro“. Der Preis kommt immer aus dem Store
/// (`displayPrice`), nie aus dem Code.
@MainActor
final class ProShop: ObservableObject {
    static let proID = "de.appsjedewoche.krempel.pro"

    enum LoadState: Equatable { case idle, loading, loaded, failed }

    @Published private(set) var product: Product?
    @Published private(set) var displayPrice: String?
    @Published private(set) var loadState: LoadState = .idle
    @Published private(set) var isPro = false
    @Published private(set) var checked = false
    @Published private(set) var busy = false
    @Published var note: String?

    private let switches: LaunchSwitches
    private var updates: Task<Void, Never>?

    init(switches: LaunchSwitches) {
        self.switches = switches
        guard !switches.automated else { return }
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                if case .verified(let transaction) = result {
                    await transaction.finish()
                }
                await self?.syncOwnership()
            }
        }
    }

    deinit {
        updates?.cancel()
    }

    /// Käufe kann man nur mit geladenem Produkt (nicht in der Automation).
    var canPurchase: Bool { product != nil && !busy && !isPro }

    func load() async {
        guard loadState != .loading, loadState != .loaded else { return }
        if switches.automated {
            fillAutomationPrice()
            return
        }
        loadState = .loading
        do {
            let found = try await Product.products(for: [Self.proID])
            product = found.first
            displayPrice = product?.displayPrice
            loadState = product == nil ? .failed : .loaded
        } catch {
            loadState = .failed
        }
    }

    /// NUR Automation (UI-Tests/Screenshots): StoreKit liefert im Simulator-UI-Test keine Produkte.
    /// Der Wert spiegelt Krempel.storekit; im echten Betrieb kommt der Preis aus `Product.displayPrice`.
    private func fillAutomationPrice() {
        let code = Locale.current.currency?.identifier ?? "EUR"
        displayPrice = (Decimal(string: "6.99") ?? 0).formatted(.currency(code: code))
        loadState = .loaded
    }

    func purchase() async {
        guard let product else { return }
        busy = true
        defer { busy = false }
        do {
            switch try await product.purchase() {
            case .success(let verification):
                guard case .verified(let transaction) = verification else {
                    note = String(localized: "purchase.error.unverified")
                    return
                }
                await transaction.finish()
                await syncOwnership()
            case .pending:
                note = String(localized: "purchase.pending")
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            note = String(localized: "purchase.error.generic")
        }
    }

    func restore() async {
        busy = true
        defer { busy = false }
        if !switches.automated {
            do {
                try await AppStore.sync()
            } catch {
                note = String(localized: "purchase.error.restore")
            }
        }
        await syncOwnership()
        if !isPro, note == nil { note = String(localized: "purchase.restore.none") }
    }

    func syncOwnership() async {
        if switches.automated {
            isPro = switches.proPreview
            checked = true
            return
        }
        var pro = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let t) = result, t.productID == Self.proID, t.revocationDate == nil {
                pro = true
            }
        }
        isPro = pro
        checked = true
    }
}
