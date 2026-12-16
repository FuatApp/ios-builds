import Foundation
import SwiftData
import WidgetKit

/// App-seitig: berechnet die Monats-Rücklage aus SwiftData + Einstellungen, schreibt die
/// Widget-Zusammenfassung in den App-Group-Store und stößt ein Widget-Reload an.
/// Wird nach JEDER Einnahmen-Änderung und Settings-Änderung aufgerufen (§10). (Nur App-Target.)
enum WidgetBridge {
    @MainActor
    static func refresh(_ context: ModelContext, settings: TaxSettingsSnapshot) {
        let entries = (try? context.fetch(FetchDescriptor<IncomeEntry>())) ?? []
        let calendar = Calendar.current
        let now = Date.now
        let monthEntries = entries.filter {
            calendar.isDate($0.date, equalTo: now, toGranularity: .month)
        }
        let yearEntries = entries.filter {
            calendar.isDate($0.date, equalTo: now, toGranularity: .year)
        }
        let summary = TaxEstimator.summary(periodEntries: monthEntries,
                                           yearEntries: yearEntries,
                                           settings: settings,
                                           now: now,
                                           calendar: calendar)
        let data = WidgetData(
            setAsideCents: summary.totalReserveCents,
            yoursCents: summary.yoursCents,
            monthLabel: now.formatted(.dateTime.month(.wide).year()),
            currencyCode: settings.currencyCode
        )
        SharedStore.save(data)
        WidgetCenter.shared.reloadTimelines(ofKind: SharedStore.widgetKind)
    }
}
