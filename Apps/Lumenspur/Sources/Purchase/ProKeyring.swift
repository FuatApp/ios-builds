import Foundation
import Observation
import StoreKit

/// Einmalkauf „Lumenspur Pro“ über StoreKit 2. Der angezeigte Preis kommt immer vom Store.
@MainActor
@Observable
final class ProKeyring {
    static let productID = "de.appsjedewoche.lumenspur.pro"

    enum Fetch: Equatable { case idle, loading, ready, unavailable }

    private(set) var product: Product?
    private(set) var priceLabel: String?
    private(set) var phase = Fetch.idle
    /// Pro gehört dem Nutzer (geprüfte, nicht erstattete Transaktion).
    private(set) var unlocked = false
    /// Mindestens einmal gegen den Store geprüft.
    private(set) var settled = false
    private(set) var busy = false
    var message: String?

    @ObservationIgnored private let boot: BootArgs
    @ObservationIgnored private var watchTask: Task<Void, Never>?
    /// Meldet jeden Wechsel des Pro-Status (Werbung an/aus).
    @ObservationIgnored var onChange: ((Bool) -> Void)?

    init(boot: BootArgs) {
        self.boot = boot
        guard !boot.scripted else { return }
        watchTask = Task { [weak self] in
            for await news in Transaction.updates {
                if case .verified(let deal) = news { await deal.finish() }
                await self?.refresh()
            }
        }
    }

    func fetchOffer() async {
        guard phase == .idle || phase == .unavailable else { return }
        if boot.scripted {
            if boot.storeless, phase == .idle { phase = .unavailable; return }
            // Store-Bilder und UI-Tests haben keinen Store; der Betrag entspricht Lumenspur.storekit.
            let money = Locale.current.currency?.identifier ?? "EUR"
            priceLabel = Decimal(string: "9.99")?.formatted(.currency(code: money))
            phase = .ready
            return
        }
        message = nil
        phase = .loading
        do {
            product = try await Product.products(for: [Self.productID]).first
        } catch {
            product = nil
        }
        priceLabel = product?.displayPrice
        phase = product == nil ? .unavailable : .ready
    }

    var canBuy: Bool { product != nil && !busy && !unlocked }

    func buy() async {
        guard let product, !busy else { return }
        message = nil
        busy = true
        defer { self.busy = false }
        do {
            let verdict = try await product.purchase()
            switch verdict {
            case .success(let check):
                guard case .verified(let deal) = check else {
                    message = String(localized: "leaflet.error.unverified")
                    return
                }
                await deal.finish()
                await refresh()
            case .pending:
                message = String(localized: "leaflet.error.pending")
            default:
                break // abgebrochen: nichts zu melden
            }
        } catch {
            message = String(localized: "leaflet.error.failed")
        }
    }

    func recoverPurchase() async {
        message = nil
        busy = true
        defer { self.busy = false }
        var trouble: String?
        if !boot.scripted {
            do {
                try await AppStore.sync()
            } catch StoreKitError.userCancelled {
                return // Anmeldung abgebrochen: nichts zu melden
            } catch {
                trouble = String(localized: "leaflet.error.restore")
            }
        }
        await refresh()
        // Immer ein Ergebnis zeigen: wiederhergestellt, Störung oder kein früherer Kauf.
        message = unlocked ? String(localized: "leaflet.restore.done") : trouble ?? String(localized: "leaflet.restore.nothing")
    }

    /// Alte Meldung vergessen (Pro-Seite oder Einstellungen neu geöffnet).
    func forgetMessage() { if !busy { message = nil } }

    /// Liest die gültigen Käufe neu. Testläufe folgen dem Schalter -lumenspurPro.
    func refresh() async {
        let before = unlocked
        if boot.scripted {
            unlocked = boot.pretendPro
        } else {
            var owned = false
            for await held in Transaction.currentEntitlements {
                if case .verified(let deal) = held, deal.productID == Self.productID, deal.revocationDate == nil {
                    owned = true
                }
            }
            unlocked = owned
        }
        let first = !settled
        settled = true
        if first || before != unlocked { onChange?(unlocked) }
    }
}
