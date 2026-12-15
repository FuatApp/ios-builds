import Foundation

/// Garantie-Status eines Kaufs relativ zu `now`.
enum WarrantyStatus: Equatable {
    case active        // > 90 Tage Rest
    case expiringSoon  // 0...90 Tage Rest
    case expired       // Rest negativ
    case receiptOnly   // 0 Garantie-Monate: reiner Beleg (z. B. Steuerbeleg) — nie "abgelaufen"
}

/// Zustand der Erinnerungs-Zeile im Detail — ehrlich zur Planner-Logik:
/// abgelaufene und Nur-Beleg-Einträge bekommen KEINE Erinnerungen, egal ob die
/// Benachrichtigungs-Berechtigung erteilt ist.
enum ReminderDisplayState: Equatable {
    case active        // Erinnerungen geplant (30 & 7 Tage vorher)
    case denied        // Berechtigung verweigert → Hinweis auf Einstellungen
    case expired       // Garantie abgelaufen → Planner schließt aus
    case receiptOnly   // keine Garantiefrist → Planner schließt aus
}

/// Reine Datums-/Statuslogik — ohne UI, ohne SwiftData. `calendar` und `now` sind
/// injizierbar, damit die Unit-Tests deterministisch laufen (gregorianisch, Europe/Berlin).
enum WarrantyMath {

    /// Garantieende = Kaufdatum + Monate via `Calendar.date(byAdding: .month, ...)`.
    /// Monats-Overflow macht Calendar korrekt: 31.01. + 1 Monat = 28.02. (bzw. 29.02. im Schaltjahr).
    static func warrantyEnd(purchaseDate: Date, months: Int, calendar: Calendar) -> Date {
        calendar.date(byAdding: .month, value: months, to: purchaseDate) ?? purchaseDate
    }

    /// Volle Kalendertage von startOfDay(now) bis startOfDay(end). Negativ = abgelaufen.
    static func daysRemaining(until end: Date, now: Date, calendar: Calendar) -> Int {
        let start = calendar.startOfDay(for: now)
        let target = calendar.startOfDay(for: end)
        return calendar.dateComponents([.day], from: start, to: target).day ?? 0
    }

    /// expired: daysRemaining < 0 · expiringSoon: 0...90 · active: > 90
    static func status(end: Date, now: Date, calendar: Calendar) -> WarrantyStatus {
        let days = daysRemaining(until: end, now: now, calendar: calendar)
        if days < 0 { return .expired }
        if days <= 90 { return .expiringSoon }
        return .active
    }

    /// Summe der Preise aller Items, deren Status NICHT expired ist (geschützte Käufe).
    static func protectedValue(items: [(price: Decimal, end: Date)], now: Date, calendar: Calendar) -> Decimal {
        items
            .filter { status(end: $0.end, now: now, calendar: calendar) != .expired }
            .reduce(Decimal.zero) { $0 + $1.price }
    }

    /// Ableitung der Erinnerungs-Zeile: Status gewinnt vor Berechtigung — ein abgelaufener
    /// oder Nur-Beleg-Eintrag hat auch mit erteilter Berechtigung keine Erinnerungen.
    static func reminderDisplayState(status: WarrantyStatus,
                                     notificationsDenied: Bool) -> ReminderDisplayState {
        switch status {
        case .receiptOnly:          return .receiptOnly
        case .expired:              return .expired
        case .active, .expiringSoon: return notificationsDenied ? .denied : .active
        }
    }

    /// Formular-Validierung: name nicht leer (getrimmt), purchaseDate <= now,
    /// warrantyMonths 0...120, extraWarrantyMonths 0...120, price >= 0.
    static func validate(
        name: String,
        purchaseDate: Date,
        warrantyMonths: Int,
        extraWarrantyMonths: Int,
        price: Decimal,
        now: Date
    ) -> Bool {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        guard purchaseDate <= now else { return false }
        guard (0...120).contains(warrantyMonths) else { return false }
        guard (0...120).contains(extraWarrantyMonths) else { return false }
        guard price >= 0 else { return false }
        return true
    }
}
