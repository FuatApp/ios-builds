import Foundation
import StoreKit

/// Die Kasse für „Krempel Pro“ (StoreKit 2, genau ein Non-Consumable). Den Preis nennt immer der
/// Store (`displayPrice`); im Code steht keiner, außer der Probe-Anzeige für Testläufe.
@MainActor
final class ProShop: ObservableObject {
    static let ticketID = "de.appsjedewoche.krempel.pro"

    /// Wie weit das Produkt aus dem Store geholt ist.
    enum ShelfLoad: Equatable { case untouched, fetching, stocked, missing }

    @Published private(set) var ticket: Product?
    @Published private(set) var displayPrice: String?
    @Published private(set) var shelf = ShelfLoad.untouched
    /// Pro gehört dem Spieler (geprüfte Transaktion, nicht erstattet).
    @Published private(set) var proInHand = false
    @Published private(set) var checked = false
    /// Kauf oder Wiederherstellen läuft gerade.
    @Published private(set) var ringing = false
    @Published var note: String?

    private let switches: LaunchSwitches
    private var watcher: Task<Void, Never>?

    init(switches: LaunchSwitches) {
        self.switches = switches
        if switches.automated { return }
        // Käufe von anderswo (Familienfreigabe, zweites Gerät, Rückerstattung) kommen hier an.
        watcher = Task { @MainActor [weak self] in
            for await change in Transaction.updates {
                if case .verified(let receipt) = change { await receipt.finish() }
                await self?.recount()
            }
        }
    }

    deinit { watcher?.cancel() }

    /// Kaufen geht nur mit geladenem Produkt, ohne laufenden Vorgang und ohne Pro.
    var canPurchase: Bool { ticket != nil && !ringing && !proInHand }

    func stockShelf() async {
        if shelf == .fetching || shelf == .stocked { return }
        if switches.automated {
            showProbePrice()
            return
        }
        shelf = .fetching
        let fetched = try? await Product.products(for: [Self.ticketID])
        ticket = fetched?.first { $0.id == Self.ticketID }
        displayPrice = ticket?.displayPrice
        shelf = ticket == nil ? .missing : .stocked
    }

    /// NUR in UI-Tests und Screenshots: dort liefert StoreKit keine Produkte. Der Betrag spiegelt
    /// Krempel.storekit; im echten Betrieb gilt allein `Product.displayPrice`.
    private func showProbePrice() {
        let isoCode = Locale.current.currency?.identifier ?? "EUR"
        displayPrice = Decimal(string: "6.99").map { $0.formatted(.currency(code: isoCode)) }
        shelf = .stocked
    }

    func buyPro() async {
        guard let ticket else { return }
        ringing = true
        defer { ringing = false }
        let outcome: Product.PurchaseResult
        do {
            outcome = try await ticket.purchase()
        } catch {
            note = String(localized: "purchase.error.generic")
            return
        }
        switch outcome {
        case .success(.verified(let receipt)):
            await receipt.finish()
            await recount()
        case .success(.unverified(_, _)):
            note = String(localized: "purchase.error.unverified")
        case .pending:
            note = String(localized: "purchase.pending")
        case .userCancelled: return
        @unknown default: return
        }
    }

    func restorePro() async {
        ringing = true
        defer { ringing = false }
        if !switches.automated {
            do { try await AppStore.sync() } catch { note = String(localized: "purchase.error.restore") }
        }
        await recount()
        if !proInHand && note == nil { note = String(localized: "purchase.restore.none") }
    }

    /// Zählt die gültigen Berechtigungen neu. Testläufe nehmen den Startschalter `-krempelProPreview`.
    func recount() async {
        guard !switches.automated else {
            proInHand = switches.proPreview
            checked = true
            return
        }
        var owns = false
        for await entry in Transaction.currentEntitlements {
            guard case .verified(let grant) = entry else { continue }
            if grant.productID == Self.ticketID && grant.revocationDate == nil { owns = true }
        }
        proInHand = owns
        checked = true
    }
}
