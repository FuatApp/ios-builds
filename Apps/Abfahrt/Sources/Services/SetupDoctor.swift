import Foundation

/// Reine Diagnose für den Einrichtungs-Check (unit-getestet). Grundsatz: Nur melden, was die App
/// wirklich messen kann. Ob ein Widget auf dem CarPlay-Bildschirm liegt, verrät iOS nicht; WidgetKit
/// meldet nur, dass eine Timeline angefragt wurde, nicht von welchem Bildschirm.
enum SetupDoctor {

    enum Light: Equatable { case ok, action, unknown }

    // MARK: Widget

    enum WidgetVerdict: Equatable {
        case never
        /// Timeline wurde während einer Fahrt angefragt: Indiz fürs Auto, kein Beweis.
        case activeDuringTrip(Date)
        case active(Date)
        case stale(Date)

        var light: Light {
            switch self {
            case .never, .stale: return .action
            case .activeDuringTrip, .active: return .ok
            }
        }
    }

    static let staleAfter: TimeInterval = 7 * 86_400

    static func widget(seen: [Date], trips: [Trip], now: Date) -> WidgetVerdict {
        guard let latest = seen.max() else { return .never }
        let duringTrip = seen
            .filter { date in trips.contains { $0.start <= date && date <= ($0.end ?? now) } }
            .max()
        if let duringTrip, now.timeIntervalSince(duringTrip) <= staleAfter { return .activeDuringTrip(duringTrip) }
        if now.timeIntervalSince(latest) > staleAfter { return .stale(latest) }
        return .active(latest)
    }

    // MARK: Automation

    enum AutomationVerdict: Equatable {
        case never
        case ran(Date)
        /// Bewegungsdaten zeigen Fahrten, bei denen die Automation nicht gelaufen ist.
        case missedDrives(lastRun: Date?, count: Int)

        var light: Light {
            if case .ran = self { return .ok }
            return .action
        }
    }

    static let missWindow: TimeInterval = 14 * 86_400
    /// Eine einzelne verpasste Fahrt kann eine nicht verbundene Kurzstrecke sein.
    static let missThreshold = 2

    /// `.motion`-Fahrten entstehen nur, wenn sich keine Automation-Fahrt mit ihnen überschneidet
    /// (`TripLog.mergeMotion`). Liegen sie nach dem letzten Lauf, kam die Automation dort nicht an.
    static func automation(lastRun: Date?, trips: [Trip], now: Date) -> AutomationVerdict {
        let missed = trips.filter { trip in
            guard trip.source == .motion, now.timeIntervalSince(trip.start) <= missWindow else { return false }
            if let lastRun { return trip.start > lastRun }
            return true
        }.count
        if missed >= missThreshold { return .missedDrives(lastRun: lastRun, count: missed) }
        if let lastRun { return .ran(lastRun) }
        return .never
    }

    // MARK: iOS

    static func system(major: Int) -> Light { major >= 26 ? .ok : .action }
}
