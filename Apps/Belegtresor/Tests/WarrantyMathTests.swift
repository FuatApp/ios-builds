import Testing
import Foundation
@testable import Belegtresor

/// Deterministische Datums-/Statuslogik-Tests: gregorianischer Kalender, Europe/Berlin,
/// festes `now` — unabhängig von Gerätezeit und Locale.
@Suite("WarrantyMath")
struct WarrantyMathTests {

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

    // MARK: - Garantieende (Monats-Overflow)

    @Test func end_31Jan2026_plus1Month_is28Feb2026() {
        let end = WarrantyMath.warrantyEnd(purchaseDate: date(2026, 1, 31), months: 1, calendar: calendar)
        #expect(calendar.isDate(end, inSameDayAs: date(2026, 2, 28)))
    }

    @Test func end_31Jan2024_plus1Month_is29Feb2024() {
        // Schaltjahr.
        let end = WarrantyMath.warrantyEnd(purchaseDate: date(2024, 1, 31), months: 1, calendar: calendar)
        #expect(calendar.isDate(end, inSameDayAs: date(2024, 2, 29)))
    }

    @Test func end_31Aug_plus1Month_is30Sep() {
        let end = WarrantyMath.warrantyEnd(purchaseDate: date(2025, 8, 31), months: 1, calendar: calendar)
        #expect(calendar.isDate(end, inSameDayAs: date(2025, 9, 30)))
    }

    @Test func end_15Mar2026_plus24Months_is15Mar2028() {
        let end = WarrantyMath.warrantyEnd(purchaseDate: date(2026, 3, 15), months: 24, calendar: calendar)
        #expect(calendar.isDate(end, inSameDayAs: date(2028, 3, 15)))
    }

    @Test func end_zeroMonths_equalsPurchaseDate() {
        let purchase = date(2026, 5, 10)
        let end = WarrantyMath.warrantyEnd(purchaseDate: purchase, months: 0, calendar: calendar)
        #expect(end == purchase)
    }

    @Test func totalMonths_sumsExtraWarranty() {
        // 24 + 12 Monate Zusatzgarantie ⇒ Ende = Kaufdatum + 36 Monate.
        let item = PurchaseItem(name: "TV", purchaseDate: date(2026, 1, 15),
                                warrantyMonths: 24, extraWarrantyMonths: 12)
        #expect(item.totalWarrantyMonths == 36)
        let end = WarrantyMath.warrantyEnd(purchaseDate: item.purchaseDate,
                                           months: item.totalWarrantyMonths, calendar: calendar)
        #expect(calendar.isDate(end, inSameDayAs: date(2029, 1, 15)))
    }

    // MARK: - Status

    @Test func status_expired_whenEndYesterday() {
        let now = date(2026, 7, 6)
        let end = date(2026, 7, 5)
        #expect(WarrantyMath.status(end: end, now: now, calendar: calendar) == .expired)
    }

    @Test func status_expiringSoon_atExactly90Days() {
        let now = date(2026, 7, 6)
        let end = calendar.date(byAdding: .day, value: 90, to: now)!
        #expect(WarrantyMath.daysRemaining(until: end, now: now, calendar: calendar) == 90)
        #expect(WarrantyMath.status(end: end, now: now, calendar: calendar) == .expiringSoon)
    }

    @Test func status_active_at91Days() {
        let now = date(2026, 7, 6)
        let end = calendar.date(byAdding: .day, value: 91, to: now)!
        #expect(WarrantyMath.status(end: end, now: now, calendar: calendar) == .active)
    }

    @Test func status_expiringSoon_whenEndsToday() {
        // daysRemaining == 0 ⇒ expiringSoon, nicht expired.
        let now = date(2026, 7, 6, 9, 0)
        let end = date(2026, 7, 6, 18, 0)
        #expect(WarrantyMath.daysRemaining(until: end, now: now, calendar: calendar) == 0)
        #expect(WarrantyMath.status(end: end, now: now, calendar: calendar) == .expiringSoon)
    }

    // MARK: - „Nur Beleg"-Ableitung (0 Garantie-Monate, Audit M2)

    @Test func status_receiptOnly_whenZeroWarrantyMonths() {
        // Beleg ohne Garantie (z. B. Steuerbeleg): NIE „abgelaufen", sondern eigener Status.
        let item = PurchaseItem(name: "Steuerbeleg", purchaseDate: date(2020, 1, 1),
                                warrantyMonths: 0, extraWarrantyMonths: 0)
        #expect(item.warrantyStatus(now: date(2026, 7, 6), calendar: calendar) == .receiptOnly)
    }

    @Test func status_notReceiptOnly_whenOnlyExtraWarranty() {
        // Zusatzgarantie allein reicht: 0 + 12 Monate ist eine echte Frist.
        let item = PurchaseItem(name: "Toaster", purchaseDate: date(2026, 6, 1),
                                warrantyMonths: 0, extraWarrantyMonths: 12)
        #expect(item.warrantyStatus(now: date(2026, 7, 6), calendar: calendar) == .active)
    }

    @Test func status_expired_staysExpiredForRealWarranties() {
        // Echte, abgelaufene Garantie bleibt expired — receiptOnly gilt NUR für 0 Monate.
        let item = PurchaseItem(name: "Alt", purchaseDate: date(2020, 1, 1), warrantyMonths: 24)
        #expect(item.warrantyStatus(now: date(2026, 7, 6), calendar: calendar) == .expired)
    }

    // MARK: - Erinnerungs-Zustandslogik (Audit M3)

    @Test func reminderState_activeWarranty_followsPermission() {
        #expect(WarrantyMath.reminderDisplayState(status: .active, notificationsDenied: false) == .active)
        #expect(WarrantyMath.reminderDisplayState(status: .expiringSoon, notificationsDenied: false) == .active)
        #expect(WarrantyMath.reminderDisplayState(status: .active, notificationsDenied: true) == .denied)
        #expect(WarrantyMath.reminderDisplayState(status: .expiringSoon, notificationsDenied: true) == .denied)
    }

    @Test func reminderState_expiredAndReceiptOnly_neverClaimActive() {
        // Der Planner schließt beide aus — die Zeile darf nie „aktiv" behaupten,
        // auch nicht mit erteilter Berechtigung.
        for denied in [false, true] {
            #expect(WarrantyMath.reminderDisplayState(status: .expired, notificationsDenied: denied) == .expired)
            #expect(WarrantyMath.reminderDisplayState(status: .receiptOnly, notificationsDenied: denied) == .receiptOnly)
        }
    }

    // MARK: - Resttage (startOfDay-Logik)

    @Test func daysRemaining_ignoresTimeOfDay() {
        let lateNow = date(2026, 3, 10, 23, 59)
        let earlyNow = date(2026, 3, 10, 0, 1)
        let lateEnd = date(2026, 3, 11, 23, 59)
        let earlyEnd = date(2026, 3, 11, 0, 1)
        // 23:59 vs. 00:01 am selben Tag ⇒ gleicher Wert.
        #expect(WarrantyMath.daysRemaining(until: earlyEnd, now: lateNow, calendar: calendar) == 1)
        #expect(WarrantyMath.daysRemaining(until: lateEnd, now: earlyNow, calendar: calendar) == 1)
        #expect(
            WarrantyMath.daysRemaining(until: earlyEnd, now: lateNow, calendar: calendar)
                == WarrantyMath.daysRemaining(until: lateEnd, now: earlyNow, calendar: calendar)
        )
    }

    // MARK: - Gesamtwert

    @Test func protectedValue_sumsOnlyNonExpired() {
        let now = date(2026, 7, 6)
        let items: [(price: Decimal, end: Date)] = [
            (Decimal(string: "999.99")!, calendar.date(byAdding: .day, value: 200, to: now)!),  // aktiv
            (Decimal(string: "100")!, calendar.date(byAdding: .day, value: 50, to: now)!),      // bald ablaufend
            (Decimal(string: "50")!, calendar.date(byAdding: .day, value: -10, to: now)!)       // abgelaufen
        ]
        let value = WarrantyMath.protectedValue(items: items, now: now, calendar: calendar)
        #expect(value == Decimal(string: "1099.99")!)
    }

    // MARK: - Validierung

    @Test func validate_rejectsFuturePurchaseDate() {
        let now = date(2026, 7, 6)
        let future = date(2026, 7, 7)
        #expect(WarrantyMath.validate(name: "TV", purchaseDate: future, warrantyMonths: 24,
                                      extraWarrantyMonths: 0, price: 0, now: now) == false)
    }

    @Test func validate_rejectsEmptyName() {
        let now = date(2026, 7, 6)
        #expect(WarrantyMath.validate(name: "", purchaseDate: now, warrantyMonths: 24,
                                      extraWarrantyMonths: 0, price: 0, now: now) == false)
        // Auch nur-Whitespace ist ungültig.
        #expect(WarrantyMath.validate(name: "   \n", purchaseDate: now, warrantyMonths: 24,
                                      extraWarrantyMonths: 0, price: 0, now: now) == false)
    }

    @Test func validate_rejectsNegativePrice() {
        let now = date(2026, 7, 6)
        #expect(WarrantyMath.validate(name: "TV", purchaseDate: now, warrantyMonths: 24,
                                      extraWarrantyMonths: 0, price: -1, now: now) == false)
    }

    @Test func validate_acceptsZeroMonths() {
        let now = date(2026, 7, 6)
        #expect(WarrantyMath.validate(name: "TV", purchaseDate: now, warrantyMonths: 0,
                                      extraWarrantyMonths: 0, price: 0, now: now) == true)
    }
}
