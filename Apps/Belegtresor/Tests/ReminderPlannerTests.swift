import Testing
import Foundation
@testable import Belegtresor

/// Reine Planungslogik: 30/7-Tage-Termine um 10:00 Ortszeit, Vergangenheits-Skip,
/// deterministische Sortierung und das 60er-Cap unter dem iOS-64-Limit.
@Suite("WarrantyReminderPlanner")
struct ReminderPlannerTests {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Berlin") ?? .current
        return cal
    }

    private func date(_ year: Int, _ month: Int, _ day: Int,
                      _ hour: Int = 12, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day,
                                           hour: hour, minute: minute))!
    }

    /// Erwarteter Termin: (startOfDay(end) - daysBefore Tage) um 10:00.
    private func expectedFire(end: Date, daysBefore: Int) -> Date {
        let day = calendar.date(byAdding: .day, value: -daysBefore,
                                to: calendar.startOfDay(for: end))!
        return calendar.date(bySettingHour: 10, minute: 0, second: 0, of: day)!
    }

    @Test func plansTwoRemindersPerItem_at10OClock() {
        // Kauf 01.10.2024 + 24 Monate ⇒ Ende 01.10.2026.
        let item = PurchaseItem(name: "Waschmaschine", purchaseDate: date(2024, 10, 1),
                                warrantyMonths: 24)
        let now = date(2026, 6, 1)
        let planned = WarrantyReminderPlanner.plan(items: [item], now: now, calendar: calendar)

        #expect(planned.count == 2)
        // Termine: 01.09.2026 10:00 (30 Tage vorher) und 24.09.2026 10:00 (7 Tage vorher).
        #expect(planned[0].fireDate == date(2026, 9, 1, 10, 0))
        #expect(planned[0].daysBefore == 30)
        #expect(planned[0].notificationID == "warranty.\(item.id.uuidString).30")
        #expect(planned[1].fireDate == date(2026, 9, 24, 10, 0))
        #expect(planned[1].daysBefore == 7)
        #expect(planned[1].notificationID == "warranty.\(item.id.uuidString).7")
    }

    @Test func skipsPastReminderDates() {
        // Ende in 20 Tagen ⇒ 30-Tage-Termin liegt in der Vergangenheit ⇒ nur 7-Tage-Termin.
        let item = PurchaseItem(name: "Toaster", purchaseDate: date(2024, 9, 21),
                                warrantyMonths: 24)   // Ende 21.09.2026
        let now = date(2026, 9, 1)
        let planned = WarrantyReminderPlanner.plan(items: [item], now: now, calendar: calendar)

        #expect(planned.count == 1)
        #expect(planned[0].daysBefore == 7)
        #expect(planned[0].fireDate == date(2026, 9, 14, 10, 0))
    }

    @Test func skipsFullyPastItems() {
        let item = PurchaseItem(name: "Alt", purchaseDate: date(2020, 1, 1), warrantyMonths: 24)
        let now = date(2026, 7, 6)
        #expect(WarrantyReminderPlanner.plan(items: [item], now: now, calendar: calendar).isEmpty)
    }

    @Test func skipsZeroWarrantyItems() {
        let item = PurchaseItem(name: "Geschenk", purchaseDate: date(2026, 7, 1),
                                warrantyMonths: 0, extraWarrantyMonths: 0)
        let now = date(2026, 7, 6)
        #expect(WarrantyReminderPlanner.plan(items: [item], now: now, calendar: calendar).isEmpty)
    }

    @Test func sortsAscendingByFireDate() {
        let now = date(2026, 1, 1)
        // Bewusst ungeordnete Eingabe.
        let items = [
            PurchaseItem(name: "C", purchaseDate: date(2025, 6, 15), warrantyMonths: 24),
            PurchaseItem(name: "A", purchaseDate: date(2025, 2, 1), warrantyMonths: 24),
            PurchaseItem(name: "B", purchaseDate: date(2025, 4, 10), warrantyMonths: 24)
        ]
        let planned = WarrantyReminderPlanner.plan(items: items, now: now, calendar: calendar)
        #expect(planned.count == 6)
        for index in 1..<planned.count {
            #expect(planned[index - 1].fireDate <= planned[index].fireDate)
        }
    }

    @Test func capsAtSixtyReminders() {
        // 40 Items ⇒ 80 mögliche Termine ⇒ genau 60 geplant, und zwar die 60 frühesten.
        let now = date(2026, 6, 1)
        var items: [PurchaseItem] = []
        var allExpectedFires: [Date] = []
        for offset in 0..<40 {
            let purchase = calendar.date(byAdding: .day, value: offset * 3, to: date(2025, 8, 1))!
            let item = PurchaseItem(name: "Item \(offset)", purchaseDate: purchase,
                                    warrantyMonths: 12)
            items.append(item)
            let end = WarrantyMath.warrantyEnd(purchaseDate: purchase, months: 12, calendar: calendar)
            allExpectedFires.append(expectedFire(end: end, daysBefore: 30))
            allExpectedFires.append(expectedFire(end: end, daysBefore: 7))
        }
        allExpectedFires.sort()

        let planned = WarrantyReminderPlanner.plan(items: items, now: now, calendar: calendar)
        #expect(planned.count == WarrantyReminderPlanner.maxScheduled)
        #expect(planned.count == 60)
        #expect(planned.map(\.fireDate) == Array(allExpectedFires.prefix(60)))
        // Der späteste geplante fireDate liegt vor dem frühesten verworfenen.
        #expect(planned.last!.fireDate < allExpectedFires[60])
    }

    @Test func deterministicTieBreak() {
        // Zwei identische fireDates ⇒ Reihenfolge stabil über notificationID als Sekundärschlüssel.
        let now = date(2026, 1, 1)
        let purchase = date(2025, 9, 1)
        let itemA = PurchaseItem(name: "A", purchaseDate: purchase, warrantyMonths: 12)
        let itemB = PurchaseItem(name: "B", purchaseDate: purchase, warrantyMonths: 12)

        let planned1 = WarrantyReminderPlanner.plan(items: [itemA, itemB], now: now, calendar: calendar)
        let planned2 = WarrantyReminderPlanner.plan(items: [itemB, itemA], now: now, calendar: calendar)
        #expect(planned1 == planned2)

        // Bei gleichem fireDate sind die IDs aufsteigend sortiert.
        for index in 1..<planned1.count where planned1[index - 1].fireDate == planned1[index].fireDate {
            #expect(planned1[index - 1].notificationID < planned1[index].notificationID)
        }
    }
}
