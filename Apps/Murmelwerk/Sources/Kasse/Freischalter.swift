import Foundation
import StoreKit

/// Kasse für „Murmelwerk Pro“: StoreKit 2, ein einziges Non-Consumable. Den Preis liefert der Store
/// (`displayPrice`); nur Probe- und Schaubild-Läufe ohne Store-Verbindung zeigen einen Ersatzbetrag.
///
/// Startargumente:
///   `-murmelVollversion`  Pro ohne StoreKit (Store-Screenshots der Vollversion).
///   `-murmelProbe`        UI-Tests: StoreKit-Fehler erscheinen nie als Meldung.
@MainActor
final class Freischalter: ObservableObject {
    static let produktKennung = "de.appsjedewoche.murmelwerk.pro"

    @Published private(set) var istPro = false
    @Published private(set) var preisText: String?
    /// Kauf oder Abgleich läuft gerade.
    @Published private(set) var beschaeftigt = false
    /// Mindestens eine Prüfung der Berechtigungen ist durch.
    @Published private(set) var geprueft = false
    /// Lokalisierter Fehlertext für die Oberfläche; die Oberfläche setzt ihn nach dem Anzeigen zurück.
    @Published var meldung: String?

    private var angebot: Product?
    private let vollversion: Bool
    private let probe: Bool
    /// UI-Rauchprobe: kein Store-Aufruf, sofort der Ersatzpreis.
    private let nurAttrappe: Bool
    private var kassenwache: Task<Void, Never>?

    init(argumente: [String] = ProcessInfo.processInfo.arguments) {
        vollversion = argumente.contains("-murmelVollversion")
        probe = argumente.contains("-murmelProbe") || argumente.contains("-murmelSchaubild")
        nurAttrappe = argumente.contains("-murmelProbe")
        guard !vollversion else { return }
        // Käufe von außerhalb dieser Sitzung: zweites Gerät, Familienfreigabe, Erstattung, Ask to Buy.
        kassenwache = Task { [weak self] in
            for await neuigkeit in Transaction.updates {
                if case .verified(let beleg) = neuigkeit {
                    await beleg.finish()
                }
                await self?.pruefen()
            }
        }
    }

    deinit {
        kassenwache?.cancel()
    }

    /// Kaufknopf aktiv: Angebot geladen, nichts läuft, Pro noch nicht vorhanden.
    var kaufMoeglich: Bool { angebot != nil && !beschaeftigt && !istPro }

    /// Liest alle gültigen Berechtigungen und setzt `istPro`.
    func pruefen() async {
        if vollversion {
            istPro = true
            geprueft = true
            return
        }
        var besitzt = false
        for await eintrag in Transaction.currentEntitlements {
            guard case .verified(let beleg) = eintrag else { continue }
            if beleg.productID == Self.produktKennung, beleg.revocationDate == nil {
                besitzt = true
            }
        }
        istPro = besitzt
        geprueft = true
    }

    /// Holt Produkt und Preis aus dem Store (einmal; erneut nur, solange nichts geladen ist).
    func angebotLaden() async {
        guard angebot == nil else { return }
        let euroBild = probe && Locale.current.currency?.identifier == "EUR"
        if nurAttrappe || euroBild {
            // Rauchprobe fragt den Store nicht; das deutsche Store-Bild zeigt den Euro-Preis statt der
            // US-Storefront des Simulators.
            preisText = Self.ersatzpreis()
            return
        }
        do {
            let gefunden = try await Product.products(for: [Self.produktKennung])
            angebot = gefunden.first(where: { $0.id == Self.produktKennung })
        } catch {
            angebot = nil
        }
        if let angebot {
            preisText = angebot.displayPrice
            // Preis ist da: eine alte Störungsmeldung daneben wäre falsch.
            meldung = nil
        } else if vollversion || probe {
            preisText = Self.ersatzpreis()
        } else {
            melde(String(localized: "kasse.fehler.angebot"))
        }
    }

    func kaufen() async {
        guard !istPro, !beschaeftigt else { return }
        if angebot == nil { await angebotLaden() }
        guard let angebot else { return }
        beschaeftigt = true
        defer { beschaeftigt = false }
        let ausgang: Product.PurchaseResult
        do {
            ausgang = try await angebot.purchase()
        } catch {
            melde(String(localized: "kasse.fehler.kauf"))
            return
        }
        switch ausgang {
        case .success(let pruefung):
            switch pruefung {
            case .verified(let beleg):
                await beleg.finish()
                await pruefen()
            case .unverified:
                melde(String(localized: "kasse.fehler.unbestaetigt"))
            }
        case .pending:
            melde(String(localized: "kasse.fehler.ausstehend"))
        default:
            // Selbst abgebrochen oder ein künftiger, unbekannter Ausgang: keine Meldung.
            break
        }
    }

    /// „Käufe wiederherstellen“: gleicht mit dem App Store ab (kann nach der Apple-ID fragen).
    func wiederherstellen() async {
        guard !beschaeftigt else { return }
        beschaeftigt = true
        defer { beschaeftigt = false }
        var abgleichGescheitert = false
        if !vollversion {
            do { try await AppStore.sync() } catch { abgleichGescheitert = true }
        }
        await pruefen()
        if istPro { return }
        if abgleichGescheitert {
            melde(String(localized: "kasse.fehler.wiederherstellen"))
        } else {
            melde(String(localized: "kasse.fehler.nichtsgefunden"))
        }
    }

    /// Meldungen erscheinen nie in Probe-Läufen.
    private func melde(_ text: String) {
        guard !probe else { return }
        meldung = text
    }

    /// Nur für Probe- und Schaubild-Läufe ohne Store: entspricht dem Betrag in Murmelwerk.storekit.
    private static func ersatzpreis() -> String {
        let waehrung = Locale.current.currency?.identifier ?? "EUR"
        let betrag = Decimal(599) / Decimal(100)
        return betrag.formatted(.currency(code: waehrung))
    }
}
