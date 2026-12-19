#if DOUGHY_MARKETING
// Diese Datei ist NUR in der Build-Konfiguration „Marketing" aktiv (project.yml setzt dort
// SWIFT_ACTIVE_COMPILATION_CONDITIONS = DEBUG DOUGHY_MARKETING). Debug- und Release-Builds
// enthalten keinen einzigen Byte davon — der App-Store-Build (Release) hat also keine
// versteckte Funktion (App Review Guideline 2.3.1).
#if !DEBUG
#error("DOUGHY_MARKETING darf nur in der Debug-artigen Marketing-Konfiguration aktiv sein, nie im Store-Build (Guideline 2.3.1).")
#endif

import Foundation
import SwiftData

/// Aufnahme-Modus für Reels (docs/DOUGHY-LAUNCH.md §2, Serie A).
///
/// Stellt den Demo-Starter „Herbert" über ECHTE Modelldaten (letzte Fütterung, Ort,
/// Geburtstag) so ein, dass die echte Stimmungslogik (`StarterMood`) die gewünschte
/// Stimmung liefert — es wird nichts „vorgespielt", was die App nicht selbst zeigt.
///
/// Launch-Argumente (nur zusammen mit `-uiScreenshots`, das den Demo-Seed + in-memory
/// Store liefert):
/// - `-reelMode`                          Modus an (ohne das passiert nichts).
/// - `-reelMood <mood>`                   bubbly | content | peckish | hungry | starving | sleeping | birthday
/// - `-reelAgeDays <n>`                   Tag-Zähler: Herbert ist n Tage alt (Alters-Zeile im Home).
/// - `-reelForgottenDays <n>`             Für `starving`: letzte Fütterung vor n Tagen (A4 „9 Tage vergessen").
/// - `-reelNextFeedSeconds <s>`           Countdown: nächste Fütterung in s Sekunden (negativ = überfällig).
///                                        Überschreibt die Fütterungszeit aus `-reelMood`; die Stimmung folgt ehrlich.
/// - `-reelMoodSequence <m1,m2,…>`        Stimmungen nacheinander durchschalten (A4: hungry,starving; A5: alle 7).
/// - `-reelStep <s>`                      Sekunden je Stimmung (Default 1.2).
/// - `-reelSequenceDelay <s>`             Wartezeit ab App-Start bis zum ersten Wechsel (Default 3).
/// - `-reelLoop`                          Sequenz endlos wiederholen (A5-Karussell).
/// Meilenstein-Sheets sind im Modus unterdrückt (würden das Glas im Video verdecken).
@MainActor
enum MarketingMode {

    static var isActive: Bool { CommandLine.arguments.contains("-reelMode") }

    /// Meilenstein-Karten im Aufnahme-Modus aus (StarterHomeView.checkMilestones).
    static var suppressesMilestones: Bool { isActive }

    /// Alle 7 Stimmungen in Karussell-Reihenfolge — Geburtstag (Partyhut) zuletzt = Pointe.
    static let carouselOrder: [StarterMood.Mood] = [
        .bubbly, .content, .peckish, .hungry, .starving, .sleeping, .birthday
    ]

    /// Geburtstag des Starters ohne Jahrestag-Effekt (für alle Stimmungen außer `.birthday`).
    private static var baseBirthday: Date?

    // MARK: - Einstieg (DoughyApp.init, nach DemoData.seedIfRequested)

    static func configure(_ container: ModelContainer) {
        guard isActive else { return }
        let context = container.mainContext
        guard let starter = demoStarter(in: context) else {
            print("[ReelMode] Kein Demo-Starter — fehlt -uiScreenshots?")
            return
        }
        let now = Date.now
        let calendar = Calendar.current

        // Tag-Zähler: Geburtstag n Tage zurück (1 h Puffer, damit er nicht „heute" ist).
        if let days = intValue("-reelAgeDays"), days > 0,
           let born = calendar.date(byAdding: .day, value: -days, to: now) {
            starter.createdAt = born.addingTimeInterval(-3_600)
        }
        baseBirthday = starter.createdAt

        let sequence = moodSequence()
        let initial = sequence.first ?? mood(named: stringValue("-reelMood")) ?? .bubbly
        apply(initial, to: starter, now: now, calendar: calendar)

        if let seconds = doubleValue("-reelNextFeedSeconds") {
            let interval = TimeInterval(starter.feedIntervalHours) * 3_600
            starter.lastFedAt = now.addingTimeInterval(seconds - interval)
        }

        // Fütterungs-Historie konsistent halten: nichts, was „nach" der letzten Fütterung liegt.
        for feeding in starter.feedings where feeding.date > starter.lastFedAt {
            context.delete(feeding)
        }
        try? context.save()
        WidgetBridge.update(starter: starter)
        report(starter, now: now, calendar: calendar)

        if sequence.count > 1 {
            startSequence(sequence, container: container)
        }
    }

    // MARK: - Zustand setzen

    /// Setzt Herbert so, dass `StarterMood.mood` genau `mood` ergibt (Schwellen siehe StarterMood).
    static func apply(_ mood: StarterMood.Mood, to starter: Starter, now: Date, calendar: Calendar) {
        let hour: TimeInterval = 3_600
        let base = baseBirthday ?? starter.createdAt
        // Kein versehentlicher Jahrestag: sonst würde jede Stimmung zu `.birthday`.
        starter.createdAt = StarterMood.isBirthday(birthday: base, now: now, calendar: calendar)
            ? base.addingTimeInterval(-24 * hour)
            : base

        switch mood {
        case .sleeping:
            starter.location = .fridge
            starter.feedIntervalHours = 168
            starter.lastFedAt = now.addingTimeInterval(-48 * hour)      // 0,29 → schläft
        default:
            starter.location = .counter
            starter.feedIntervalHours = 24
            let hoursAgo: Double
            switch mood {
            case .bubbly, .birthday: hoursAgo = 2                        // 0,08
            case .content: hoursAgo = 15                                 // 0,63
            case .peckish: hoursAgo = 21                                 // 0,88
            case .hungry: hoursAgo = 30                                  // 1,25
            case .starving:
                // ≥ 1,5 × Intervall → „Feed me!"; mit -reelForgottenDays echte n Tage.
                let forgottenHours = Double(intValue("-reelForgottenDays") ?? 0) * 24
                hoursAgo = forgottenHours > 36 ? forgottenHours : 40     // 1,67
            case .sleeping: hoursAgo = 2
            }
            starter.lastFedAt = now.addingTimeInterval(-hoursAgo * hour)
        }

        if mood == .birthday {
            // Jahrestag heute: derselbe Kalendertag vor n vollen Jahren (mind. 1), 01:00 Uhr.
            let years = max(1, calendar.dateComponents([.year], from: base, to: now).year ?? 1)
            if let anniversary = calendar.date(byAdding: .year, value: -years, to: now) {
                starter.createdAt = calendar.startOfDay(for: anniversary).addingTimeInterval(hour)
            }
        }
    }

    // MARK: - Sequenz / Karussell

    private static func startSequence(_ sequence: [StarterMood.Mood], container: ModelContainer) {
        let step = max(0.3, doubleValue("-reelStep") ?? 1.2)
        let delay = max(0, doubleValue("-reelSequenceDelay") ?? 3)
        let loops = CommandLine.arguments.contains("-reelLoop")
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(delay))
            var index = 1   // Element 0 ist schon gesetzt.
            while loops || index < sequence.count {
                let context = container.mainContext
                guard let starter = demoStarter(in: context) else { return }
                apply(sequence[index % sequence.count], to: starter,
                      now: .now, calendar: .current)
                try? context.save()
                index += 1
                try? await Task.sleep(for: .seconds(step))
            }
        }
    }

    // MARK: - Hilfen

    private static func demoStarter(in context: ModelContext) -> Starter? {
        let descriptor = FetchDescriptor<Starter>(sortBy: [SortDescriptor(\.createdAt)])
        return (try? context.fetch(descriptor))?.first
    }

    private static func moodSequence() -> [StarterMood.Mood] {
        guard let raw = stringValue("-reelMoodSequence") else { return [] }
        if raw == "all" { return carouselOrder }
        return raw.split(separator: ",").compactMap { mood(named: String($0)) }
    }

    private static func mood(named name: String?) -> StarterMood.Mood? {
        guard let name else { return nil }
        return StarterMood.Mood(rawValue: name.trimmingCharacters(in: .whitespaces))
    }

    private static func stringValue(_ key: String) -> String? {
        let args = CommandLine.arguments
        guard let index = args.firstIndex(of: key), index + 1 < args.count else { return nil }
        return args[index + 1]
    }

    private static func intValue(_ key: String) -> Int? { stringValue(key).flatMap { Int($0) } }
    private static func doubleValue(_ key: String) -> Double? { stringValue(key).flatMap { Double($0) } }

    /// Protokoll für den CI-Log: tatsächliche Stimmung laut echter Logik.
    private static func report(_ starter: Starter, now: Date, calendar: Calendar) {
        let mood = starter.mood(now: now, calendar: calendar)
        print("[ReelMode] mood=\(mood.rawValue) lastFedAt=\(starter.lastFedAt) "
              + "next=\(starter.nextFeedDate) born=\(starter.createdAt) "
              + "location=\(starter.locationRaw)")
    }
}
#endif
