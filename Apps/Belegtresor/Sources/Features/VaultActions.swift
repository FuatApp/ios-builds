import Foundation
import SwiftData

/// Zentrale Daten-Seiteneffekte, damit Liste und Detail IDENTISCH löschen/aktualisieren
/// (Edge Case 5 des Prompts).
@MainActor
enum VaultActions {

    /// Löschen in genau dieser Reihenfolge: Datensatz (Cascade löscht die Foto-Datensätze) →
    /// Bild-Ordner → Erinnerungen neu planen (Cancel passiert implizit, weil alle
    /// `warranty.`-IDs vor dem Neuplanen entfernt werden) → Widget aktualisieren.
    static func delete(item: PurchaseItem, context: ModelContext) {
        let itemID = item.id
        context.delete(item)
        try? context.save()
        ReceiptImageStore.deleteAll(itemID: itemID)
        dataDidChange(context: context)
    }

    /// Nach jedem Anlegen/Bearbeiten aufrufen: Erinnerungen komplett neu planen + Widget.
    static func dataDidChange(context: ModelContext) {
        let items = (try? context.fetch(FetchDescriptor<PurchaseItem>())) ?? []
        WidgetBridge.update(items: items)
        Task { await NotificationScheduler.rescheduleAll(items: items) }
    }
}
