import Foundation
import CoreMotion
import WidgetKit

/// Liest die Bewegungsaktivität der letzten 7 Tage (nur `automotive`) und trägt daraus
/// Fahrten nach. Kein GPS, nichts verlässt das Gerät.
@MainActor
enum MotionImporter {
    private static let manager = CMMotionActivityManager()

    static var isAvailable: Bool { CMMotionActivityManager.isActivityAvailable() }
    static var status: CMAuthorizationStatus { CMMotionActivityManager.authorizationStatus() }

    /// Abfrage. Löst beim allerersten Aufruf den Systemdialog aus → nur auf Knopfdruck
    /// oder wenn bereits erlaubt aufrufen. Liefert `true`, wenn Daten gelesen wurden.
    @discardableResult
    static func importRecent(now: Date = Date()) async -> Bool {
        guard isAvailable, !LaunchFlags.isAutomation else { return false }
        guard status != .denied, status != .restricted else { return false }
        let from = now.addingTimeInterval(-7 * 86_400)
        let activities: [CMMotionActivity]? = await withCheckedContinuation { cont in
            manager.queryActivityStarting(from: from, to: now, to: OperationQueue.main) { list, error in
                cont.resume(returning: error == nil ? (list ?? []) : nil)
            }
        }
        guard let activities else { return false }
        let segments = drivingSegments(activities.map {
            Sample(start: $0.startDate,
                   driving: $0.automotive && $0.confidence != .low,
                   unknown: $0.unknown || ($0.confidence == .low && !$0.automotive))
        })
        let store = SharedStore.shared
        var log = store.tripLog
        log.mergeMotion(segments.map { (start: $0.start, end: $0.end) }, now: now)
        store.tripLog = log
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetKind.trips)
        TripActions.notifyChanged()
        return true
    }

    static func importIfAuthorized() async {
        guard status == .authorized else { return }
        await importRecent()
    }

    struct Sample {
        var start: Date
        var driving: Bool
        var unknown: Bool
    }

    /// Fahrt = Folge von `automotive`-Abschnitten; endet beim ersten sicheren Nicht-Fahren.
    /// Unbekannte Abschnitte unterbrechen nicht (z. B. kurze Funklöcher der Sensorik).
    /// Lücken unter 3 min (Ampel, Tankstelle) werden zusammengezogen. Offene Fahrten
    /// (läuft noch) werden nicht übernommen.
    static func drivingSegments(_ samples: [Sample]) -> [(start: Date, end: Date)] {
        var raw: [(start: Date, end: Date)] = []
        var current: Date?
        for s in samples.sorted(by: { $0.start < $1.start }) {
            if s.driving {
                if current == nil { current = s.start }
            } else if !s.unknown, let begin = current {
                raw.append((begin, s.start))
                current = nil
            }
        }
        var merged: [(start: Date, end: Date)] = []
        for seg in raw {
            if let last = merged.last, seg.start.timeIntervalSince(last.end) < 180 {
                merged[merged.count - 1].end = seg.end
            } else {
                merged.append(seg)
            }
        }
        return merged
    }
}
