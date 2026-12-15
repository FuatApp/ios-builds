import Testing
import Foundation
@testable import Fangbuch

// B3: Regel-Matching, jährliches Schonzeit-Fenster (inkl. Jahreswechsel),
// Mindestmaß-Hervorhebung — alles pure Nutzer-Regeln, nie blockierend.

private let cal: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
    return calendar
}()

private func d(_ isoDay: String, hour: Int = 12) -> Date {
    let parts = isoDay.split(separator: "-").compactMap { Int($0) }
    return cal.date(from: DateComponents(year: parts[0], month: parts[1],
                                         day: parts[2], hour: hour))!
}

@Suite("SpeciesRuleCheck")
struct SpeciesRuleCheckTests {

    private let hechtRule = SpeciesRuleInput(speciesName: "Hecht",
                                             minLengthCm: 50,
                                             closedFrom: MonthDay(2, 15),
                                             closedTo: MonthDay(4, 30))

    // MARK: - Matching

    @Test func matchingIsCaseInsensitiveAndTrimmed() {
        #expect(SpeciesRuleCheck.matchingRule(species: " hecht ",
                                              rules: [hechtRule]) == hechtRule)
        #expect(SpeciesRuleCheck.matchingRule(species: "Zander",
                                              rules: [hechtRule]) == nil)
        #expect(SpeciesRuleCheck.matchingRule(species: "   ", rules: [hechtRule]) == nil)
    }

    // MARK: - Jährliches Fenster

    @Test func annualWindowInclusiveBounds() {
        let from = MonthDay(2, 15)
        let to = MonthDay(4, 30)
        #expect(SpeciesRuleCheck.isInAnnualWindow(d("2026-02-15"), from: from, to: to,
                                                  calendar: cal))
        #expect(SpeciesRuleCheck.isInAnnualWindow(d("2026-04-30"), from: from, to: to,
                                                  calendar: cal))
        #expect(SpeciesRuleCheck.isInAnnualWindow(d("2026-03-10"), from: from, to: to,
                                                  calendar: cal))
        #expect(!SpeciesRuleCheck.isInAnnualWindow(d("2026-02-14"), from: from, to: to,
                                                   calendar: cal))
        #expect(!SpeciesRuleCheck.isInAnnualWindow(d("2026-05-01"), from: from, to: to,
                                                   calendar: cal))
        // Jahr ist egal — das Fenster wiederholt sich jährlich.
        #expect(SpeciesRuleCheck.isInAnnualWindow(d("2031-03-01"), from: from, to: to,
                                                  calendar: cal))
    }

    @Test func annualWindowAcrossYearBoundary() {
        // Aal-Beispiel: 01.11.–31.01. umschließt den Jahreswechsel.
        let from = MonthDay(11, 1)
        let to = MonthDay(1, 31)
        #expect(SpeciesRuleCheck.isInAnnualWindow(d("2026-12-24"), from: from, to: to,
                                                  calendar: cal))
        #expect(SpeciesRuleCheck.isInAnnualWindow(d("2026-01-15"), from: from, to: to,
                                                  calendar: cal))
        #expect(SpeciesRuleCheck.isInAnnualWindow(d("2026-11-01"), from: from, to: to,
                                                  calendar: cal))
        #expect(!SpeciesRuleCheck.isInAnnualWindow(d("2026-02-01"), from: from, to: to,
                                                   calendar: cal))
        #expect(!SpeciesRuleCheck.isInAnnualWindow(d("2026-06-15"), from: from, to: to,
                                                   calendar: cal))
    }

    // MARK: - Hinweis

    @Test func hintFlagsClosedSeasonAndUndersize() throws {
        let hint = try #require(SpeciesRuleCheck.hint(species: "Hecht",
                                                      date: d("2026-03-10"),
                                                      lengthCm: 45,
                                                      rules: [hechtRule],
                                                      calendar: cal))
        #expect(hint.closedSeasonActive)
        #expect(hint.belowMinimumLength)
    }

    @Test func hintOutsideSeasonWithLegalSizeFlagsNothing() throws {
        let hint = try #require(SpeciesRuleCheck.hint(species: "Hecht",
                                                      date: d("2026-08-10"),
                                                      lengthCm: 66,
                                                      rules: [hechtRule],
                                                      calendar: cal))
        #expect(!hint.closedSeasonActive)
        #expect(!hint.belowMinimumLength)
    }

    @Test func hintWithoutLengthNeverFlagsMinimum() throws {
        let hint = try #require(SpeciesRuleCheck.hint(species: "Hecht",
                                                      date: d("2026-03-10"),
                                                      lengthCm: nil,
                                                      rules: [hechtRule],
                                                      calendar: cal))
        #expect(hint.closedSeasonActive)
        #expect(!hint.belowMinimumLength)
    }

    @Test func exactMinimumLengthIsNotFlagged() throws {
        let hint = try #require(SpeciesRuleCheck.hint(species: "Hecht",
                                                      date: d("2026-08-10"),
                                                      lengthCm: 50,
                                                      rules: [hechtRule],
                                                      calendar: cal))
        #expect(!hint.belowMinimumLength)
    }

    @Test func noMatchingRuleMeansNoHint() {
        #expect(SpeciesRuleCheck.hint(species: "Zander", date: d("2026-03-10"),
                                      lengthCm: 30, rules: [hechtRule],
                                      calendar: cal) == nil)
    }

    // MARK: - MonthDay-Validierung

    @Test func monthDayRejectsInvalidComponents() {
        #expect(MonthDay(month: 13, day: 1) == nil)
        #expect(MonthDay(month: 0, day: 1) == nil)
        #expect(MonthDay(month: 5, day: 32) == nil)
        #expect(MonthDay(month: 5, day: nil) == nil)
        #expect(MonthDay(month: nil, day: 5) == nil)
        #expect(MonthDay(month: 2, day: 15) == MonthDay(2, 15))
    }
}
