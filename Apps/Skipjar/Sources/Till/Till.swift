import Foundation
import Observation
import StoreKit

/// Kasse für „Skipjar Pro“ (Non-Consumable, StoreKit 2). Der Preis kommt immer aus dem Store;
/// nur Testläufe ohne Store nutzen den Betrag aus Skipjar.storekit.
@MainActor
@Observable
final class Till {
    static let proID = "de.appsjedewoche.skipjar.pro"
    /// Betrag aus Skipjar.storekit, nur für Testläufe und als Zahl für die Prozent-Rechnung ohne Store.
    static let rehearsalAmount = Decimal(string: "7.99")!

    enum Shelf: Equatable { case untouched, asking, stocked, empty }

    private(set) var item: Product?
    private(set) var shelf = Shelf.untouched
    private(set) var ownsPro = false
    /// Erst nach der ersten Prüfung steht fest, ob Werbung laufen darf.
    private(set) var checked = false
    private(set) var working = false
    var notice: String?

    @ObservationIgnored private let flags: StartFlags
    @ObservationIgnored private var storeNewsTask: Task<Void, Never>?
    /// Wird bei jeder Änderung von `ownsPro` aufgerufen (und beim ersten Ergebnis).
    @ObservationIgnored var proChanged: ((Bool) -> Void)?

    init(flags: StartFlags) {
        self.flags = flags
        if !flags.rehearsal {
            storeNewsTask = Task { [weak self] in
                for await storeNews in Transaction.updates {
                    if case .verified(let paid) = storeNews { await paid.finish() }
                    await self?.reloadEntitlement()
                }
            }
        }
    }

    /// Preis als Text, wie ihn der Store für das Land liefert.
    var priceText: String? {
        if let item { return item.displayPrice }
        guard flags.rehearsal, !flags.emptyShelf else { return nil }
        let shopCurrency = Locale.current.currency?.identifier ?? "EUR"
        return Till.rehearsalAmount.formatted(.currency(code: shopCurrency))
    }

    /// Preis als Zahl für „x % deiner Ersparnis“.
    var priceAmount: Double? {
        if let item { return NSDecimalNumber(decimal: item.price).doubleValue }
        return flags.rehearsal && !flags.emptyShelf ? NSDecimalNumber(decimal: Till.rehearsalAmount).doubleValue : nil
    }

    func stock() async {
        guard shelf == .untouched || shelf == .empty else { return }
        if flags.rehearsal {
            shelf = flags.emptyShelf ? .empty : .stocked
            return
        }
        shelf = .asking
        let found = try? await Product.products(for: [Till.proID])
        item = found?.first
        shelf = item == nil ? .empty : .stocked
    }

    var canCheckout: Bool { item != nil && !working && !ownsPro }

    func checkout() async {
        guard let item, !working else { return }
        working = true
        defer { working = false }
        do {
            switch try await item.purchase() {
            case .success(let outcome):
                if case .verified(let paid) = outcome {
                    await paid.finish()
                    await reloadEntitlement()
                } else {
                    notice = String(localized: "till.problem.unverified")
                }
            case .pending:
                notice = String(localized: "till.problem.pending")
            case .userCancelled: break
            @unknown default:
                break
            }
        } catch {
            notice = String(localized: "till.problem.generic")
        }
    }

    func pullBackPurchase() async {
        working = true
        defer { working = false }
        if !flags.rehearsal {
            do { try await AppStore.sync() } catch { notice = String(localized: "till.problem.restore") }
        }
        await reloadEntitlement()
        if !ownsPro && notice == nil { notice = String(localized: "till.restore.none") }
    }

    /// Liest die gültigen Käufe. Testläufe folgen -skipjarPro.
    func reloadEntitlement() async {
        let earlier = ownsPro
        var holds = false
        if flags.rehearsal {
            holds = flags.fakePro
        } else {
            for await ownedItem in Transaction.currentEntitlements {
                guard case .verified(let paid) = ownedItem else { continue }
                if paid.productID == Till.proID && paid.revocationDate == nil { holds = true }
            }
        }
        ownsPro = holds
        let firstAnswer = !checked
        checked = true
        if firstAnswer || earlier != holds { proChanged?(holds) }
    }
}
