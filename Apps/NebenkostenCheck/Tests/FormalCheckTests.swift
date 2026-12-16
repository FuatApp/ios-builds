import Foundation
import Testing
@testable import NebenkostenCheck

/// Unit-Tests für die Fristen-/Formal-Logik (CONTENT.md Kapitel 4, R1–R4, C1–C2).
/// Kalender injiziert (Europe/Berlin, gregorianisch) → deterministisch.
/// Schwerpunkt: Grenzfälle der 12-Monats-Fristen (§§ 187, 188 BGB) und Schaltjahr.
struct FormalCheckTests {

    private let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return c
    }()

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    private func pruefe(beginn: Date, ende: Date, zugang: Date) -> FormalCheck.Ergebnis {
        FormalCheck.pruefe(.init(zeitraumBeginn: beginn, zeitraumEnde: ende,
                                 zugangsdatum: zugang), calendar: calendar)
    }

    // MARK: R1 — Abrechnungszeitraum max. 12 Monate

    @Test func kalenderjahrIstZulaessig() {
        let ergebnis = pruefe(beginn: date(2024, 1, 1), ende: date(2024, 12, 31),
                              zugang: date(2025, 6, 1))
        #expect(ergebnis.zeitraumOK)
        #expect(ergebnis.zeitraumPlausibel)
    }

    @Test func zwoelfMonatePlusEinTagIstZuLang() {
        // 01.01.2024–01.01.2025 = 12 Monate + 1 Tag.
        let ergebnis = pruefe(beginn: date(2024, 1, 1), ende: date(2025, 1, 1),
                              zugang: date(2025, 6, 1))
        #expect(!ergebnis.zeitraumOK)
    }

    @Test func schaltjahrKalenderjahrIstZulaessig() {
        // 2024 ist Schaltjahr (366 Tage) — trotzdem genau 12 Monate.
        let ergebnis = pruefe(beginn: date(2024, 1, 1), ende: date(2024, 12, 31),
                              zugang: date(2025, 1, 15))
        #expect(ergebnis.zeitraumOK)
    }

    @Test func unterjaehrigerZeitraumIstZulaessig() {
        // Einzug Mitte des Jahres: 15.06.–31.12.
        let ergebnis = pruefe(beginn: date(2024, 6, 15), ende: date(2024, 12, 31),
                              zugang: date(2025, 3, 1))
        #expect(ergebnis.zeitraumOK)
    }

    @Test func vierzehnMonateSindZuLang() {
        let ergebnis = pruefe(beginn: date(2024, 1, 1), ende: date(2025, 2, 28),
                              zugang: date(2025, 6, 1))
        #expect(!ergebnis.zeitraumOK)
    }

    @Test func endeVorBeginnIstUnplausibel() {
        let ergebnis = pruefe(beginn: date(2024, 12, 31), ende: date(2024, 1, 1),
                              zugang: date(2025, 6, 1))
        #expect(!ergebnis.zeitraumPlausibel)
        #expect(ergebnis.hinweisKeys.contains("formal.hinweis.zeitraumUnplausibel"))
    }

    // MARK: R2/C1 — Abrechnungsfrist des Vermieters (Ende + 12 Monate, § 188 II BGB)

    @Test func vermieterFristIstEndeplus12Monate() {
        let ergebnis = pruefe(beginn: date(2024, 1, 1), ende: date(2024, 12, 31),
                              zugang: date(2025, 6, 1))
        // Beispiel aus CONTENT.md R2: Zeitraum bis 31.12.2024 → Zugang bis 31.12.2025.
        #expect(ergebnis.vermieterFrist == calendar.startOfDay(for: date(2025, 12, 31)))
    }

    @Test func zugangGenauAmFristtagIstGewahrt() {
        // „Ablauf des Tages" — der Fristtag selbst zählt noch.
        let ergebnis = pruefe(beginn: date(2024, 1, 1), ende: date(2024, 12, 31),
                              zugang: date(2025, 12, 31))
        #expect(ergebnis.vermieterFristGewahrt)
    }

    @Test func zugangEinenTagNachFristIstVerspaetet() {
        let ergebnis = pruefe(beginn: date(2024, 1, 1), ende: date(2024, 12, 31),
                              zugang: date(2026, 1, 1))
        #expect(!ergebnis.vermieterFristGewahrt)
        #expect(ergebnis.hinweisKeys.contains("formal.hinweis.verspaetet"))
    }

    @Test func schalttagEndeClamptAufMonatsletzten() {
        // Zeitraum endet 29.02.2024 (Schalttag) → Frist 28.02.2025 (§ 188 III BGB:
        // fehlt der Tag, gilt der Monatsletzte — Calendar clampt genau so).
        let ergebnis = pruefe(beginn: date(2023, 3, 1), ende: date(2024, 2, 29),
                              zugang: date(2025, 2, 28))
        #expect(ergebnis.vermieterFrist == calendar.startOfDay(for: date(2025, 2, 28)))
        #expect(ergebnis.vermieterFristGewahrt)

        let verspaetet = pruefe(beginn: date(2023, 3, 1), ende: date(2024, 2, 29),
                                zugang: date(2025, 3, 1))
        #expect(!verspaetet.vermieterFristGewahrt)
    }

    // MARK: R4/C2 — Einwendungsfrist des Mieters (Zugang + 12 Monate)

    @Test func einwendungsfristIstZugangPlus12Monate() {
        let ergebnis = pruefe(beginn: date(2024, 1, 1), ende: date(2024, 12, 31),
                              zugang: date(2025, 7, 15))
        #expect(ergebnis.einwendungsfrist == calendar.startOfDay(for: date(2026, 7, 15)))
    }

    @Test func einwendungsfristSchalttagZugang() {
        // Zugang 29.02.2024 → Frist 28.02.2025 (Monatsletzter).
        let ergebnis = pruefe(beginn: date(2023, 1, 1), ende: date(2023, 12, 31),
                              zugang: date(2024, 2, 29))
        #expect(ergebnis.einwendungsfrist == calendar.startOfDay(for: date(2025, 2, 28)))
    }

    // MARK: Countdown

    @Test func tageVerbleibendPositiv() {
        let frist = date(2026, 7, 28)
        let heute = date(2026, 7, 18)
        #expect(FormalCheck.tageVerbleibend(bis: frist, heute: heute, calendar: calendar) == 10)
    }

    @Test func tageVerbleibendAmFristtagIstNull() {
        let frist = date(2026, 7, 18)
        #expect(FormalCheck.tageVerbleibend(bis: frist, heute: frist, calendar: calendar) == 0)
    }

    @Test func tageVerbleibendNachAblaufNegativ() {
        let frist = date(2026, 7, 10)
        let heute = date(2026, 7, 18)
        #expect(FormalCheck.tageVerbleibend(bis: frist, heute: heute, calendar: calendar) == -8)
    }

    // MARK: Abrechnungsmonate (Basis der €/m²/Monat-Ampel)

    @Test func kalenderjahrHatZwoelfMonate() {
        #expect(FormalCheck.abrechnungsmonate(beginn: date(2024, 1, 1),
                                              ende: date(2024, 12, 31),
                                              calendar: calendar) == 12)
    }

    @Test func halbjahrHatSechsMonate() {
        #expect(FormalCheck.abrechnungsmonate(beginn: date(2024, 7, 1),
                                              ende: date(2024, 12, 31),
                                              calendar: calendar) == 6)
    }

    @Test func angebrocheneMonateZaehlenVoll() {
        // 15.06.–31.12. = 6,5 Monate → 7.
        #expect(FormalCheck.abrechnungsmonate(beginn: date(2024, 6, 15),
                                              ende: date(2024, 12, 31),
                                              calendar: calendar) == 7)
    }

    @Test func monateWerdenAufZwoelfGedeckelt() {
        // Überlanger Zeitraum (R1 schlägt separat an) — Ampel-Basis bleibt 12.
        #expect(FormalCheck.abrechnungsmonate(beginn: date(2024, 1, 1),
                                              ende: date(2025, 6, 30),
                                              calendar: calendar) == 12)
    }

    @Test func unplausiblerZeitraumFaelltAufEinenMonat() {
        #expect(FormalCheck.abrechnungsmonate(beginn: date(2024, 12, 31),
                                              ende: date(2024, 1, 1),
                                              calendar: calendar) == 1)
    }

    // MARK: Vorauszahlungs-Abgleich

    @Test func vorauszahlungGleichKeineDifferenz() {
        #expect(FormalCheck.vorauszahlungsDifferenz(geleistet: 2760, abgezogen: 2760) == nil)
    }

    @Test func vorauszahlungInnerhalbToleranzKeineDifferenz() {
        #expect(FormalCheck.vorauszahlungsDifferenz(geleistet: Decimal(string: "2760.50")!,
                                                    abgezogen: 2760) == nil)
    }

    @Test func vorauszahlungZuWenigAbgezogen() {
        let diff = FormalCheck.vorauszahlungsDifferenz(geleistet: 2760, abgezogen: 2400)
        #expect(diff == Decimal(360))
    }

    @Test func vorauszahlungOhneAngabenNichtPruefbar() {
        #expect(FormalCheck.vorauszahlungsDifferenz(geleistet: nil, abgezogen: 2760) == nil)
        #expect(FormalCheck.vorauszahlungsDifferenz(geleistet: 2760, abgezogen: nil) == nil)
    }
}
