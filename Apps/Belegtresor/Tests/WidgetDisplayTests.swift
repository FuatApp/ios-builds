import Testing
@testable import Belegtresor

/// Widget-Resttage-Anzeige (Audit M1): negative Tage hießen vorher für immer „heute",
/// weil die Timeline nach dem Garantieende weiterlief, ohne dass die App neue Daten schrieb.
@Suite("WidgetDaysDisplay")
struct WidgetDisplayTests {

    @Test func negativeDaysAreExpired_notToday() {
        #expect(WidgetDaysDisplay.state(daysRemaining: -1) == .expired)
        #expect(WidgetDaysDisplay.state(daysRemaining: -365) == .expired)
    }

    @Test func zeroDaysIsToday() {
        #expect(WidgetDaysDisplay.state(daysRemaining: 0) == .today)
    }

    @Test func positiveDaysStayCountdown() {
        #expect(WidgetDaysDisplay.state(daysRemaining: 1) == .days(1))
        #expect(WidgetDaysDisplay.state(daysRemaining: 90) == .days(90))
        #expect(WidgetDaysDisplay.state(daysRemaining: 720) == .days(720))
    }
}
