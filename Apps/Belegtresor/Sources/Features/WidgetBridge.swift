import Foundation
import SwiftData
import WidgetKit

/// App-seitig: berechnet die Widget-Zusammenfassung (nächster Ablauf + Anzahl aktiver
/// Garantien), schreibt sie in den App-Group-Store und stößt ein Widget-Reload an.
/// Aufruf nach jedem Anlegen/Bearbeiten/Löschen sowie beim App-Start. (Nur App-Target.)
enum WidgetBridge {

    @MainActor
    static func update(items: [PurchaseItem], now: Date = .now) {
        let calendar = Calendar.current
        // Nur echte Garantien (aktiv/bald ablaufend) — Nur-Beleg-Einträge haben keine Frist
        // und dürfen weder als „nächster Ablauf" noch im Zähler auftauchen.
        let active = items.filter {
            let status = $0.warrantyStatus(now: now, calendar: calendar)
            return status == .active || status == .expiringSoon
        }
        let next = active.min {
            $0.warrantyEnd(calendar: calendar) < $1.warrantyEnd(calendar: calendar)
        }
        let data = WidgetData(
            nextExpiryName: next?.name,
            nextExpiryDate: next?.warrantyEnd(calendar: calendar),
            activeCount: active.count
        )
        SharedStore.save(data)
        WidgetCenter.shared.reloadAllTimelines()
    }

    @MainActor
    static func refresh(_ context: ModelContext) {
        let items = (try? context.fetch(FetchDescriptor<PurchaseItem>())) ?? []
        update(items: items)
    }
}
