import Foundation
import SwiftData

/// Demo-Inhalte für Store-Screenshots. Wird NUR mit dem Launch-Argument
/// `-uiScreenshots` befüllt (Screenshot-CI) — nie im normalen Betrieb.
@MainActor
enum DemoData {

    static func seedIfRequested(into container: ModelContainer) {
        guard CommandLine.arguments.contains("-uiScreenshots") else { return }
        let context = container.mainContext
        let existing = (try? context.fetchCount(FetchDescriptor<IncomeEntry>())) ?? 0
        guard existing == 0 else { return }

        let cal = Calendar.current
        func daysAgo(_ n: Int) -> Date { cal.date(byAdding: .day, value: -n, to: .now) ?? .now }

        // Glaubwürdiger Freelancer-Monat: ein paar Projekt-Zahlungen, verschiedene Kunden.
        let entries: [(Int, Int, String, String?)] = [
            (185000, 2,  "Studio Nordlicht", "Website relaunch — final payment"),
            (92000,  5,  "GreenCart GmbH", "App icon set"),
            (240000, 9,  "Fahrschule Vogel", "Booking tool, milestone 2"),
            (68000,  12, "Podcast Fabrik", "Cover artwork"),
            (155000, 16, "Studio Nordlicht", "Retainer June"),
            (49000,  21, "Kanzlei Berger", "Landing page copy"),
            (210000, 27, "GreenCart GmbH", "Checkout redesign"),
            (86000,  34, "Atelier Munk", "Brand guide"),
            (132000, 41, "Fahrschule Vogel", "Booking tool, milestone 1"),
            (75000,  48, "Podcast Fabrik", "Episode artwork bundle"),
        ]
        for (cents, days, client, note) in entries {
            context.insert(IncomeEntry(amountCents: cents, date: daysAgo(days),
                                       client: client, note: note, vatRateRaw: 19))
        }
        try? context.save()
    }
}
