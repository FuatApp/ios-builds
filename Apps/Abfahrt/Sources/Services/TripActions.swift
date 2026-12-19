import Foundation
import WidgetKit
import ActivityKit

extension Notification.Name {
    /// Daten im App-Group-Speicher haben sich geändert (Intent, Import, Kauf).
    static let abfahrtDataChanged = Notification.Name("de.appsjedewoche.abfahrt.dataChanged")
}

/// Merkt sich, wann die Kurzbefehle-Automationen zuletzt ankamen (Einrichtungs-Check).
enum IntentLedger {
    enum Event: String { case start, end }

    private static var defaults: UserDefaults { .standard }

    static func mark(_ event: Event, at date: Date) {
        defaults.set(date, forKey: "ledger." + event.rawValue)
    }

    static func last(_ event: Event) -> Date? {
        defaults.object(forKey: "ledger." + event.rawValue) as? Date
    }
}

/// Gemeinsame Abläufe für App Intents und App-Knöpfe. Die Regeln für doppelte und
/// verspätete Aufrufe stecken in `TripLog` (Shared, unit-getestet).
@MainActor
enum TripActions {
    private static var store: SharedStore { .shared }

    static func notifyChanged() {
        NotificationCenter.default.post(name: .abfahrtDataChanged, object: nil)
    }

    /// Was bei Fahrtbeginn/-ende erklingt (Zuordnung + eigene Töne + Pro-Grenze: `SoundResolver`).
    static func soundSource(_ event: SoundEvent, settings: Settings) -> SoundSource {
        SoundResolver.source(for: event, settings: settings, assignment: store.soundAssignment,
                             library: store.customSounds, isPro: store.isPro)
    }

    // MARK: Fahrt beginnt

    static func beginTrip(source: TripSource, now: Date = Date()) async {
        var log = store.tripLog
        let trip = log.begin(at: now, source: source)
        store.tripLog = log
        if source == .shortcut { IntentLedger.mark(.start, at: now) }
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetKind.trips)
        notifyChanged()

        let isNewTrip = abs(trip.start.timeIntervalSince(now)) < 0.5
        let settings = store.settings
        guard !LaunchFlags.isAutomation else { return }

        if store.isPro && settings.liveActivityOn {
            await TripLiveActivity.start(trip: trip, now: now) // idempotent je Fahrt
        }
        if isNewTrip && settings.greetingSoundOn {
            await SoundPlayer.shared.playAndWait(source: soundSource(.start, settings: settings))
        }
    }

    // MARK: Fahrt endet

    static func endTrip(source: TripSource, now: Date = Date()) async {
        var log = store.tripLog
        let ended = log.end(at: now)
        store.tripLog = log
        if source == .shortcut { IntentLedger.mark(.end, at: now) }
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetKind.trips)

        if !LaunchFlags.isAutomation { await TripLiveActivity.endAll() }

        // Doppeltes „Fahrt endet" kurz nach dem ersten darf den Parkzeitpunkt nicht verschieben.
        var shouldPark = true
        if ended == nil, let spot = store.parkSpot {
            let age = now.timeIntervalSince(spot.parkedAt)
            if age >= 0 && age < 15 * 60 { shouldPark = false }
        }
        notifyChanged()
        guard shouldPark else { return }

        let settings = store.settings
        let playArrival = settings.arrivalSoundOn && !LaunchFlags.isAutomation
        if playArrival {
            // Ton und Standortabruf parallel, damit die Automation nicht doppelt wartet.
            async let sound: Bool = SoundPlayer.shared.playAndWait(source: soundSource(.end, settings: settings))
            await saveParking(now: now)
            _ = await sound
        } else {
            await saveParking(now: now)
        }
    }

    // MARK: Parkplatz

    /// Speichert sofort Zeitpunkt (ohne Koordinate), versucht dann den Standort.
    /// Scheitert der Abruf, bleibt `coordinate == nil` → Widget bittet ums Antippen.
    static func saveParking(now: Date = Date()) async {
        // Neuer Platz: die Parkscheibe/Parkuhr des alten Platzes gilt nicht mehr.
        ParkingReminders.clear()
        store.parkSpot = ParkSpot(parkedAt: now, coordinate: nil, placeName: nil, accuracyMeters: nil)
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetKind.parking)
        notifyChanged()

        let coordinate: Coordinate?
        var accuracy: Double?
        if LaunchFlags.isAutomation {
            coordinate = DemoData.parkingCoordinate
            accuracy = 12
        } else if let location = await LocationService.shared.currentLocation(timeout: 8) {
            coordinate = Coordinate(latitude: location.coordinate.latitude,
                                    longitude: location.coordinate.longitude)
            accuracy = location.horizontalAccuracy
        } else {
            coordinate = nil
        }
        guard let coordinate,
              var spot = store.parkSpot,
              abs(spot.parkedAt.timeIntervalSince(now)) < 0.5 else { return } // inzwischen überschrieben
        spot.coordinate = coordinate
        spot.accuracyMeters = accuracy
        store.parkSpot = spot
        if !LaunchFlags.isAutomation { store.lastLocation = coordinate }
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetKind.parking)
        notifyChanged()
    }

    // MARK: Selbsttest (Einrichtungs-Check)

    struct TestLine: Equatable {
        var ok: Bool
        var text: String
    }

    /// Spielt durch, was bei Fahrtbeginn passiert, OHNE Fahrtenbuch, Parkplatz oder Automation-Zeitstempel
    /// zu ändern. Sagt also etwas über Ton und Live Activity, nichts darüber, ob die Automation existiert.
    static func testStart() async -> [TestLine] {
        guard !LaunchFlags.isAutomation else { return [TestLine(ok: true, text: L("setup.test.demo"))] }
        let settings = store.settings
        var lines: [TestLine] = []

        var startedActivity = false
        if !store.isPro {
            lines.append(TestLine(ok: false, text: L("setup.test.live.pro")))
        } else if !settings.liveActivityOn {
            lines.append(TestLine(ok: false, text: L("setup.test.live.off")))
        } else if !ActivityAuthorizationInfo().areActivitiesEnabled {
            lines.append(TestLine(ok: false, text: L("setup.test.live.denied")))
        } else if TripLiveActivity.isRunning {
            lines.append(TestLine(ok: true, text: L("setup.test.live.running")))
        } else {
            await TripLiveActivity.start(trip: Trip(id: UUID(), start: Date(), end: nil, source: .manual))
            startedActivity = TripLiveActivity.isRunning
            lines.append(startedActivity ? TestLine(ok: true, text: L("setup.test.live.ok"))
                                         : TestLine(ok: false, text: L("setup.test.live.failed")))
        }

        let played = await SoundPlayer.shared.playAndWait(source: soundSource(.start, settings: settings))
        lines.insert(soundLine(played: played, enabled: settings.greetingSoundOn), at: 0)

        if startedActivity {
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            await TripLiveActivity.endAll()
        }
        return lines
    }

    /// Spielt durch, was bei Fahrtende passiert, ohne den gesicherten Parkplatz zu überschreiben.
    static func testEnd() async -> [TestLine] {
        guard !LaunchFlags.isAutomation else { return [TestLine(ok: true, text: L("setup.test.demo"))] }
        let settings = store.settings
        async let played: Bool = SoundPlayer.shared.playAndWait(source: soundSource(.end, settings: settings))
        let location = await LocationService.shared.currentLocation(timeout: 8)
        let soundPlayed = await played
        return [
            soundLine(played: soundPlayed, enabled: settings.arrivalSoundOn),
            location != nil ? TestLine(ok: true, text: L("setup.test.location.ok"))
                            : TestLine(ok: false, text: L("setup.test.location.failed")),
        ]
    }

    private static func soundLine(played: Bool, enabled: Bool) -> TestLine {
        if !played { return TestLine(ok: false, text: L("setup.test.sound.failed")) }
        return enabled ? TestLine(ok: true, text: L("setup.test.sound.ok"))
                       : TestLine(ok: false, text: L("setup.test.sound.disabled"))
    }
}
