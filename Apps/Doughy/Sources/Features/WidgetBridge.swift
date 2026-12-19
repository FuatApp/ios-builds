import Foundation
import SwiftData
import WidgetKit

/// App-seitig: schreibt den aktiven Starter in den App-Group-Store und stößt ein
/// Widget-Reload an. Aufruf nach jedem Füttern/Anlegen/Umzug/Archivieren sowie beim
/// App-Start. (Nur App-Target.)
enum WidgetBridge {

    @MainActor
    static func update(starter: Starter?) {
        let data: WidgetData
        if let starter, !starter.isArchived {
            data = WidgetData(name: starter.name,
                              lastFedAt: starter.lastFedAt,
                              intervalHours: starter.feedIntervalHours,
                              locationRaw: starter.locationRaw,
                              birthday: starter.createdAt,
                              jarStyleRaw: starter.jarStyleRaw)
        } else {
            data = .empty
        }
        SharedStore.save(data)
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Fallback ohne bekannten „aktuellen" Starter: nimmt den ältesten aktiven.
    @MainActor
    static func refresh(_ context: ModelContext, preferredID: UUID? = nil) {
        let starters = (try? context.fetch(FetchDescriptor<Starter>())) ?? []
        let active = starters.filter { !$0.isArchived }
        let chosen = active.first { $0.id == preferredID }
            ?? active.sorted { $0.createdAt < $1.createdAt }.first
        update(starter: chosen)
    }
}
