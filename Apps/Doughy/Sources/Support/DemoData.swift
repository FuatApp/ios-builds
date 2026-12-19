import Foundation
import SwiftData
import UIKit

/// Demo-Inhalte für Store-Screenshots. Wird NUR mit dem Launch-Argument
/// `-uiScreenshots` befüllt (Screenshot-CI) — nie im normalen Betrieb.
/// Der Container ist in Screenshot-Läufen in-memory (DoughyApp.makeContainer) —
/// ein persistierter EN-Seed würde sonst den DE-Lauf überleben.
/// Brot-Fotos sind GENERIERTE Platzhalter-JPEGs — die Kamera wird im Simulator NIE geöffnet.
@MainActor
enum DemoData {

    static func seedIfRequested(into container: ModelContainer) {
        guard CommandLine.arguments.contains("-uiScreenshots") else { return }
        let context = container.mainContext
        let existing = (try? context.fetchCount(FetchDescriptor<Starter>())) ?? 0
        guard existing == 0 else { return }

        let cal = Calendar.current
        let now = Date.now

        // Sprache des Screenshot-Laufs (-AppleLanguages "(de)") — Demo-Texte passend wählen.
        let lang = (UserDefaults.standard.array(forKey: "AppleLanguages") as? [String])?.first
            ?? Locale.preferredLanguages.first ?? "en"
        let isGerman = lang.hasPrefix("de")

        func daysAgo(_ days: Int, hour: Int = 8) -> Date {
            let day = cal.startOfDay(for: cal.date(byAdding: .day, value: -days, to: now) ?? now)
            return cal.date(byAdding: .hour, value: hour, to: day) ?? day
        }

        // ----- Herbert: 2 Jahre alt, frisch gefüttert (bubbly fürs Home-Screenshot).
        // Mit -uiScreenshotsHungry stattdessen deutlich überfällig (Sprechblase!). -----
        let hungryVariant = CommandLine.arguments.contains("-uiScreenshotsHungry")
        let birthday = cal.date(byAdding: .year, value: -2, to: now)
            .flatMap { cal.date(byAdding: .day, value: -12, to: $0) } ?? now
        let herbert = Starter(name: "Herbert",
                              createdAt: birthday,
                              flourKind: .rye,
                              location: .counter,
                              feedIntervalHours: 24,
                              lastFedAt: cal.date(byAdding: .hour,
                                                  value: hungryVariant ? -38 : -2,
                                                  to: now) ?? now,
                              jarStyle: .cloth,
                              accessory: .none,
                              notes: isGerman ? "Riecht nach Apfel, mag es warm."
                                              : "Smells like apples, loves it warm.")
        context.insert(herbert)

        // ----- ~15 sichtbare Fütterungen (täglich, pünktlich — Streak fürs Gefühl) -----
        let flours: [FlourKind] = [.rye, .rye, .wholegrain, .rye, .wheat]
        for day in (hungryVariant ? 2 : 0)..<15 {
            let feeding = Feeding(date: day == 0
                                    ? (cal.date(byAdding: .hour, value: -2, to: now) ?? now)
                                    : daysAgo(day, hour: 8),
                                  ratioStarter: 1, ratioFlour: 5, ratioWater: 5,
                                  flourKind: flours[day % flours.count],
                                  note: day == 3
                                    ? (isGerman ? "Extra aktiv heute!" : "Extra bubbly today!")
                                    : nil,
                                  riseObserved: day % 3 != 1,
                                  starter: herbert)
            context.insert(feeding)
        }

        // ----- 6 Backen mit hübschen Platzhalter-Fotos (programmatisch generiert) -----
        let bakes: [(title: String, days: Int, rating: Int, hydration: Double?,
                     notes: String?, hue: CGFloat)] = isGerman ? [
            ("Country Loaf", 3, 5, 75, "Offene Krume, beste Kruste bisher.", 0.07),
            ("Roggen-Kruste", 9, 4, 82, "Kräftig, leicht säuerlich.", 0.05),
            ("Sesam-Batard", 16, 4, 74, nil, 0.09),
            ("Sonntagsbrot", 24, 5, 78, "Für Oma gebacken.", 0.08),
            ("Ciabatta-Versuch", 33, 3, 84, "Etwas flach — nächstes Mal kürzer falten.", 0.10),
            ("Erstes Vollkorn", 42, 4, 80, nil, 0.06)
        ] : [
            ("Country Loaf", 3, 5, 75, "Open crumb, best crust so far.", 0.07),
            ("Rye Crust", 9, 4, 82, "Hearty, slightly tangy.", 0.05),
            ("Sesame Batard", 16, 4, 74, nil, 0.09),
            ("Sunday Loaf", 24, 5, 78, "Baked for grandma.", 0.08),
            ("Ciabatta Attempt", 33, 3, 84, "A bit flat — shorter folds next time.", 0.10),
            ("First Whole Grain", 42, 4, 80, nil, 0.06)
        ]
        for bake in bakes {
            context.insert(Bake(date: daysAgo(bake.days, hour: 17),
                                title: bake.title,
                                rating: bake.rating,
                                crumbNotes: bake.notes,
                                photoData: placeholderBreadJPEG(hue: bake.hue),
                                hydrationPercent: bake.hydration,
                                createdAt: daysAgo(bake.days, hour: 17),
                                starter: herbert))
        }

        try? context.save()
    }

    /// Erzeugt ein brotfarbenes Platzhalter-Foto (warmer Gradient + Laib-Ellipse mit
    /// „Einschnitten") — bewusst generisch, damit Screenshots ohne Kamera entstehen.
    private static func placeholderBreadJPEG(hue: CGFloat) -> Data? {
        let size = CGSize(width: 800, height: 600)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            let cg = context.cgContext
            // Holz-Untergrund.
            let top = UIColor(hue: hue, saturation: 0.35, brightness: 0.80, alpha: 1)
            let bottom = UIColor(hue: hue, saturation: 0.50, brightness: 0.45, alpha: 1)
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                         colors: [top.cgColor, bottom.cgColor] as CFArray,
                                         locations: [0, 1]) {
                cg.drawLinearGradient(gradient, start: .zero,
                                      end: CGPoint(x: 0, y: size.height), options: [])
            } else {
                bottom.setFill()
                cg.fill(CGRect(origin: .zero, size: size))
            }
            // Laib.
            let loaf = CGRect(x: 140, y: 160, width: 520, height: 300)
            UIColor(hue: hue, saturation: 0.55, brightness: 0.62, alpha: 1).setFill()
            cg.fillEllipse(in: loaf)
            // Helle Kruste oben.
            UIColor(hue: hue, saturation: 0.40, brightness: 0.78, alpha: 1).setFill()
            cg.fillEllipse(in: loaf.insetBy(dx: 40, dy: 55).offsetBy(dx: 0, dy: -25))
            // „Einschnitte" (Scoring).
            UIColor(hue: hue, saturation: 0.60, brightness: 0.35, alpha: 0.8).setStroke()
            cg.setLineWidth(10)
            cg.setLineCap(.round)
            for offset in stride(from: -80, through: 80, by: 80) {
                cg.move(to: CGPoint(x: 400 + CGFloat(offset) - 60, y: 250))
                cg.addLine(to: CGPoint(x: 400 + CGFloat(offset) + 60, y: 330))
            }
            cg.strokePath()
        }
        return image.jpegData(compressionQuality: 0.7)
    }
}
