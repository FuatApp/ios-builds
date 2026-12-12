import JarCore
import XCTest

/// Kalender, Runde, Ersparnis, Codes, Rangliste und Themen-Erkennung.
final class JarCoreRuleTests: XCTestCase {
    // MARK: Kalender

    func testDayStampRoundTrip() {
        let day = DayStamp(year: 2027, month: 1, day: 17)
        XCTAssertEqual(day.description, "2027-01-17")
        XCTAssertEqual(DayStamp(iso: "2027-01-17"), day)
        XCTAssertEqual(DayStamp(year: 1970, month: 1, day: 1).serial, 0)
        XCTAssertEqual(DayStamp(year: 2024, month: 3, day: 1).adding(days: -1).day, 29, "Schaltjahr")
        XCTAssertEqual(DayStamp(year: 2027, month: 1, day: 1).isoWeekday, 5, "01.01.2027 ist ein Freitag")
    }

    func testEasterAndAshWednesday() {
        XCTAssertEqual(Season.easterSunday(2027), DayStamp(year: 2027, month: 3, day: 28))
        XCTAssertEqual(Season.easterSunday(2028), DayStamp(year: 2028, month: 4, day: 16))
        XCTAssertEqual(Season.easterSunday(2026), DayStamp(year: 2026, month: 4, day: 5))
        XCTAssertEqual(Season.ashWednesday(2027), DayStamp(year: 2027, month: 2, day: 10))
        XCTAssertEqual(Season.ashWednesday(2027).isoWeekday, 3, "Aschermittwoch ist ein Mittwoch")
    }

    func testWindows() {
        let december = DayStamp(year: 2026, month: 12, day: 12)
        let jan = Season.window(.january, from: december)
        XCTAssertEqual(jan.start, DayStamp(year: 2027, month: 1, day: 1))
        XCTAssertEqual(jan.length, 31)
        let midJanuary = Season.window(.january, from: DayStamp(year: 2027, month: 1, day: 20))
        XCTAssertEqual(midJanuary.start, DayStamp(year: 2027, month: 1, day: 1), "laufender Januar zählt")
        let lent = Season.window(.lent, from: december)
        XCTAssertEqual(lent.start, DayStamp(year: 2027, month: 2, day: 10))
        XCTAssertEqual(lent.start.adding(days: lent.length), DayStamp(year: 2027, month: 3, day: 28), "endet vor Ostersonntag")
        let afterEaster = Season.window(.lent, from: DayStamp(year: 2027, month: 4, day: 1))
        XCTAssertEqual(afterEaster.start, Season.ashWednesday(2028))
        XCTAssertEqual(Season.window(.thirty, from: december).length, 30)
        XCTAssertEqual(Season.window(.open, from: december, openLength: 500).length, 120)
    }

    // MARK: Runde

    private func round(_ length: Int = 31) -> Pledge {
        Pledge(id: "ABCDEFGH", vice: .sugar, stretch: .january, start: DayStamp(year: 2027, month: 1, day: 1), length: length)
    }

    func testPhases() {
        let pledge = round()
        XCTAssertEqual(pledge.phase(on: DayStamp(year: 2026, month: 12, day: 29)), .upcoming(daysToGo: 3))
        XCTAssertEqual(pledge.phase(on: DayStamp(year: 2027, month: 1, day: 17)), .running(dayNumber: 17))
        XCTAssertEqual(pledge.phase(on: DayStamp(year: 2027, month: 2, day: 1)), .finished)
    }

    func testRecordingRulesAndJokers() {
        var pledge = round()
        let today = DayStamp(year: 2027, month: 1, day: 5)
        XCTAssertFalse(pledge.record(.kept, on: today.adding(days: 1), today: today), "keine Zukunft")
        XCTAssertFalse(pledge.record(.kept, on: DayStamp(year: 2026, month: 12, day: 31), today: today), "nicht vor dem Start")
        for offset in 0..<5 { pledge.record(.kept, on: pledge.start.adding(days: offset), today: today) }
        XCTAssertEqual(pledge.keptDays, 5)
        XCTAssertEqual(pledge.currentRun(today: today), 5)
        pledge.record(.slipped, on: today, today: today)
        XCTAssertEqual(pledge.keptDays, 4)
        XCTAssertEqual(pledge.jokersLeft, 1)
        XCTAssertFalse(pledge.isBroken)
        XCTAssertEqual(pledge.currentRun(today: today), 0)
        pledge.record(.slipped, on: pledge.start, today: today)
        XCTAssertFalse(pledge.isBroken, "zwei Joker")
        pledge.record(.slipped, on: pledge.start.adding(days: 1), today: today)
        XCTAssertTrue(pledge.isBroken)
        XCTAssertEqual(pledge.brokenOnDay, 5)
        pledge.record(nil, on: today, today: today)
        XCTAssertEqual(pledge.slips, 2, "Eintrag zurücknehmen")
    }

    func testUnrecordedAndFill() {
        var pledge = round(10)
        let today = pledge.start.adding(days: 4)
        pledge.record(.kept, on: pledge.start.adding(days: 1), today: today)
        XCTAssertEqual(pledge.unrecorded(before: today).count, 3)
        XCTAssertEqual(pledge.currentRun(today: today), 0, "Tag 4 offen, Tag 3 offen")
        XCTAssertEqual(pledge.fill, 0.1, accuracy: 0.0001)
    }

    // MARK: Ersparnis

    func testThrift() {
        let habits = Habits(sugarGrams: 50, sugarSpend: 2, drinksPerWeek: 7, drinkPrice: 5, screenHours: 3, customSpend: 4)
        XCTAssertEqual(Thrift.tally(.sugar, days: 10, habits: habits), Tally(sugarGrams: 500, drinks: 0, hours: 0, money: 20))
        let drinks = Thrift.tally(.alcohol, days: 14, habits: habits)
        XCTAssertEqual(drinks.drinks, 14, accuracy: 0.0001)
        XCTAssertEqual(drinks.money, 70, accuracy: 0.0001)
        XCTAssertEqual(Thrift.tally(.scrolling, days: 2, habits: habits).hours, 6)
        XCTAssertEqual(Thrift.tally(.custom, days: -3, habits: habits).money, 0, "keine negativen Tage")
        let silly = Habits(sugarGrams: 99_999, sugarSpend: -4).clamped
        XCTAssertEqual(silly.sugarGrams, 500)
        XCTAssertEqual(silly.sugarSpend, 0)
        XCTAssertEqual(Thrift.share(of: 7.99, in: 124), 7)
        XCTAssertNil(Thrift.share(of: 7.99, in: 0))
    }

    // MARK: Codes

    func testInvitationRoundTrip() {
        let invite = Invitation(roundID: "7K2Q9XMA", vice: .alcohol, stretch: .lent, start: DayStamp(year: 2027, month: 2, day: 10),
                                length: 46, host: "Jörg 🍋", label: nil)
        let text = RoundCode.text(for: invite)
        XCTAssertTrue(text.hasPrefix("J-"))
        XCTAssertEqual(RoundCode.read("Komm mit! " + text + " bis bald"), .invitation(invite))
        XCTAssertEqual(RoundCode.read(RoundCode.link(for: invite).absoluteString), .invitation(invite))
        XCTAssertEqual(RoundCode.read(text.lowercased()), .invitation(invite), "Groß/klein egal")
    }

    func testStandingRoundTripAndTypo() {
        let stand = Standing(roundID: "7K2Q9XMA", nickname: "Mia", dayNumber: 17, kept: 15, slips: 2)
        let text = RoundCode.text(for: stand)
        XCTAssertEqual(RoundCode.read(text), .standing(stand))
        // Ein Zeichen vertauschen: Prüfsumme muss es ablehnen.
        var broken = Array(text)
        let slot = broken.count - 5
        broken[slot] = broken[slot] == "A" ? "B" : "A"
        XCTAssertNil(RoundCode.read(String(broken)))
        XCTAssertNil(RoundCode.read("S-1234"))
        XCTAssertNil(RoundCode.read("nichts hier"))
    }

    func testLongNamesAreCut() {
        let invite = Invitation(roundID: RoundCode.freshRoundID(), vice: .custom, stretch: .open,
                                start: DayStamp(year: 2027, month: 5, day: 1), length: 21,
                                host: String(repeating: "ä", count: 40), label: "Kein Kaffee nach 14 Uhr, wirklich nicht")
        guard case .invitation(let back)? = RoundCode.read(RoundCode.text(for: invite)) else { return XCTFail("nicht lesbar") }
        XCTAssertEqual(back.host.utf8.count, 24)
        XCTAssertLessThanOrEqual(back.label?.utf8.count ?? 0, 24)
        XCTAssertEqual(back.roundID, invite.roundID)
    }

    func testCrcKnownValue() {
        XCTAssertEqual(RoundCode.crc16(Array("123456789".utf8)), 0x29B1, "CRC-16/CCITT-FALSE Prüfwert")
    }

    // MARK: Rangliste

    func testHuddleAbsorbAndRanking() {
        var huddle = Huddle(roundID: "7K2Q9XMA")
        let lena = Standing(roundID: "7K2Q9XMA", nickname: "Lena", dayNumber: 5, kept: 5, slips: 0)
        XCTAssertEqual(huddle.absorb(lena, myName: "Mia"), .joined("Lena"))
        XCTAssertEqual(huddle.absorb(Standing(roundID: "7K2Q9XMA", nickname: "lena", dayNumber: 4, kept: 4, slips: 0), myName: "Mia"),
                       .outdated("lena"))
        XCTAssertEqual(huddle.absorb(Standing(roundID: "7K2Q9XMA", nickname: "Lena", dayNumber: 6, kept: 5, slips: 1), myName: "Mia"),
                       .refreshed("Lena"))
        XCTAssertEqual(huddle.absorb(Standing(roundID: "OTHER123", nickname: "Can", dayNumber: 2, kept: 2, slips: 0), myName: "Mia"),
                       .otherRound)
        XCTAssertEqual(huddle.absorb(Standing(roundID: "7K2Q9XMA", nickname: "MIA", dayNumber: 6, kept: 6, slips: 0), myName: "Mia"),
                       .mine)
        XCTAssertEqual(huddle.mates.count, 1)
        let ranked = Huddle.ranking([
            Mate(nickname: "Can", dayNumber: 9, kept: 9, slips: 3),
            Mate(nickname: "Jonas", dayNumber: 9, kept: 8, slips: 1),
            Mate(nickname: "Lena", dayNumber: 9, kept: 8, slips: 0),
        ])
        XCTAssertEqual(ranked.map(\.nickname), ["Lena", "Jonas", "Can"], "Gebrochene ans Ende")
    }

    // MARK: Themen

    func testTopicSorter() {
        XCTAssertEqual(TopicSorter.sort("Ich will mich umbringen"), .crisis)
        XCTAssertEqual(TopicSorter.sort("my hands are shaking and I feel a craving"), .withdrawal, "Entzug vor Drang")
        XCTAssertEqual(TopicSorter.sort("Ich habe einen Schweißausbruch"), .withdrawal)
        XCTAssertEqual(TopicSorter.sort("I slipped last night"), .slipped)
        XCTAssertEqual(TopicSorter.sort("Heute Abend ist eine Party bei Kollegen"), .social)
        XCTAssertEqual(TopicSorter.sort("so much stress at work"), .stressed)
        XCTAssertEqual(TopicSorter.sort("mir ist langweilig"), .bored)
        XCTAssertEqual(TopicSorter.sort("Ich hab so Lust auf Schokolade"), .craving)
        XCTAssertEqual(TopicSorter.sort("Ich bin stolz auf mich"), .proud)
        XCTAssertEqual(TopicSorter.sort("Hallo"), .unclear)
        XCTAssertTrue(Topic.crisis.needsHelpLines && Topic.withdrawal.needsHelpLines && !Topic.craving.needsHelpLines)
    }

    /// Die Beispielcodes der Review-Notiz (STORE_LISTING.md) müssen gültig bleiben: 30-Tage-Runde von „Mia“.
    func testReviewNoteSampleCodes() {
        guard case .invitation(let invite)? = RoundCode.read("skipjar://j/04004009X4FCSV92C1306KB9C409ZK8") else {
            return XCTFail("Beispiel-Einladung ungültig")
        }
        XCTAssertEqual(invite.roundID, "SKPJ4R26")
        XCTAssertEqual(invite.vice, .sugar)
        XCTAssertEqual(invite.stretch, .thirty)
        XCTAssertEqual(invite.start, DayStamp(year: 2026, month: 12, day: 12))
        XCTAssertEqual(invite.length, 30)
        XCTAssertEqual(invite.host, "Mia")
        XCTAssertEqual(RoundCode.read("J-0400-4009-X4FC-SV92-C130-6KB9-C409-ZK8"), .invitation(invite), "Text-Form = Link-Form")
        guard case .standing(let stand)? = RoundCode.read("Mia: S-0B6E-T8K0-8R20-6083-9NMP-2JG9") else {
            return XCTFail("Beispiel-Stand ungültig")
        }
        XCTAssertEqual(stand, Standing(roundID: "SKPJ4R26", nickname: "Mia", dayNumber: 4, kept: 3, slips: 1))
        XCTAssertEqual(RoundCode.read("skipjar://s/0B6ET8K08R2060839NMP2JG9"), .standing(stand))
    }

    /// Krisen-Weiche: jede Wendung muss vor jedem anderen Thema zur Hilfe-Seite führen.
    func testCrisisCues() {
        let crisis = [
            "Ich bin so lebensmüde", "Ich bin lebensmuede und müde", "Das hat alles keinen Sinn mehr",
            "Ich will einfach nicht mehr da sein", "Ich will nicht mehr aufwachen", "Ich könnte mir was antun",
            "Ich will mir etwas antun", "Ich will mich verletzen", "I want to hurt myself", "I might harm myself",
            "There is no reason to live", "I have nothing to live for", "I can't go on", "I can’t go on like this",
            "i cant go on", "I cannot go on", "I just want to end it all", "Thinking about an overdose",
            "Ich denke an eine Überdosis", "Ich will mich überdosieren",
        ]
        for message in crisis {
            XCTAssertEqual(TopicSorter.sort(message), .crisis, message)
        }
    }

    /// Entzugszeichen: Schwitzen und Erbrechen führen zur Hilfe-Seite, auch neben Drang-Wörtern.
    func testWithdrawalCues() {
        let withdrawal = [
            "Ich schwitze die ganze Nacht", "Ich schwitz total und hab Lust auf ein Bier", "I keep sweating",
            "night sweats since Monday", "Ich muss mich ständig erbrechen", "Erbrechen seit heute früh",
            "I vomited twice", "I'm throwing up", "I threw up this morning", "I need to throw up and I want a drink",
        ]
        for message in withdrawal {
            XCTAssertEqual(TopicSorter.sort(message), .withdrawal, message)
            XCTAssertTrue(TopicSorter.sort(message).needsHelpLines, message)
        }
    }
}
