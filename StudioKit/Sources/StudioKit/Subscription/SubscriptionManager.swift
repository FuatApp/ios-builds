import SwiftUI
import StoreKit

/// Zentrale Abo-Logik über alle Apps auf Basis von **StoreKit 2** (kein Drittanbieter-SDK,
/// kein Account-Setup nötig): `isPro`, Produkte, Kauf, Restore.
/// Eine Instanz pro App, via `.environment` injiziert.
@MainActor
@Observable
public final class SubscriptionManager {

    public private(set) var isPro: Bool = false
    /// Kaufbare Abo-Produkte in der Reihenfolge aus `AppConfig.subscriptionProductIDs`.
    public private(set) var products: [Product] = []
    /// Produkt-IDs, für die der Nutzer noch Anspruch auf das Einführungsangebot (Trial) hat.
    public private(set) var introEligibleProductIDs: Set<String> = []
    public private(set) var isLoading: Bool = false
    /// True während Produkte/Status geladen werden (für „Spinner vs. Fehler"-Unterscheidung auf der Paywall).
    public private(set) var isLoadingOffering: Bool = false
    /// True, wenn der letzte Ladevorgang fehlschlug ODER keine Produkte lieferte (→ Retry anbieten).
    public private(set) var offeringLoadFailed: Bool = false
    /// Gesetzt auf eine echte Kauf-Fehlermeldung; bleibt `nil` bei Nutzer-Abbruch (kein Alert nötig).
    public private(set) var purchaseError: String?
    public private(set) var lastErrorMessage: String?

    private let productIDs: [String]
    private var updatesTask: Task<Void, Never>?

    public init(productIDs: [String]) {
        self.productIDs = productIDs
    }

    /// Lauscht auf Transaktions-Updates außerhalb des Kauf-Flows (Verlängerungen,
    /// Ask-to-Buy-Freigaben, Käufe auf anderen Geräten). Einmal beim App-Start aufrufen.
    public func listenForTransactions() {
        guard updatesTask == nil else { return }
        updatesTask = Task { [weak self] in
            for await result in Transaction.updates {
                guard let self else { return }
                if case .verified(let transaction) = result {
                    await transaction.finish()
                }
                await self.updateEntitlement()
            }
        }
    }

    /// Lädt Kaufstatus + Produkte. Beim Erscheinen der App und vor Paywall aufrufen.
    public func refresh() async {
        guard !productIDs.isEmpty else {
            // Ohne Produkt-IDs zeigt die Paywall den Fehler-/Retry-Zustand statt eines ewigen Spinners.
            offeringLoadFailed = true
            return
        }
        isLoadingOffering = true
        defer { isLoadingOffering = false }
        await updateEntitlement()
        await loadProducts()
    }

    private func updateEntitlement() async {
        var active = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               productIDs.contains(transaction.productID),
               transaction.revocationDate == nil {
                active = true
            }
        }
        isPro = active
    }

    private func loadProducts() async {
        do {
            let fetched = try await Product.products(for: productIDs)
            // Anzeige-Reihenfolge folgt der Config, nicht der Store-Antwort.
            products = productIDs.compactMap { id in fetched.first { $0.id == id } }
            var eligible: Set<String> = []
            for product in products {
                if let sub = product.subscription, sub.introductoryOffer != nil,
                   await sub.isEligibleForIntroOffer {
                    eligible.insert(product.id)
                }
            }
            introEligibleProductIDs = eligible
            // Erfolgreich geladen, aber nichts kaufbar → ebenfalls als Fehler behandeln (Retry statt Spinner).
            offeringLoadFailed = products.isEmpty
        } catch {
            lastErrorMessage = error.localizedDescription
            offeringLoadFailed = true
        }
    }

    /// Kauf eines Produkts. Gibt `true` zurück, wenn der Nutzer danach Pro ist.
    @discardableResult
    public func purchase(_ product: Product) async -> Bool {
        isLoading = true
        purchaseError = nil
        defer { isLoading = false }
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                guard case .verified(let transaction) = verification else {
                    // Nicht verifizierbare Transaktion: nicht freischalten, generischen Fehler zeigen.
                    purchaseError = String(localized: "paywall.purchase.failed.message")
                    return false
                }
                await transaction.finish()
                await updateEntitlement()
                return isPro
            case .userCancelled:
                return false                       // Abbruch ist kein Fehler → kein Alert
            case .pending:
                return false                       // Ask to Buy o.ä. → kein Fehler-Alert
            @unknown default:
                return false
            }
        } catch {
            lastErrorMessage = error.localizedDescription
            purchaseError = error.localizedDescription
            return false
        }
    }

    /// Käufe wiederherstellen (Pflicht-Button auf der Paywall, 3.1.2).
    @discardableResult
    public func restore() async -> Bool {
        isLoading = true
        defer { isLoading = false }
        do {
            try await AppStore.sync()
        } catch {
            // Abbruch des App-Store-Logins o.ä. — Entitlement trotzdem neu prüfen.
            lastErrorMessage = error.localizedDescription
        }
        await updateEntitlement()
        return isPro
    }
}

// Injektion via `.environment(subs)` (iOS-17-@Observable-Muster), Zugriff via
// `@Environment(SubscriptionManager.self)`. Kein eigener EnvironmentKey nötig.
