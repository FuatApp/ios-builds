import Foundation

/// Eine einzige serielle Warteschlange für alles, was einen Belichtungsstapel anfasst: Kamera-Bilder,
/// Datei-Import, Entwicklung. So greifen nie zwei Threads gleichzeitig auf den Stapel zu.
final class PlateDesk {
    static let shared = PlateDesk()

    let queue = DispatchQueue(label: "de.appsjedewoche.lumenspur.plate", qos: .userInitiated)

    /// Führt `job` auf der Warteschlange aus und liefert das Ergebnis zurück.
    func perform<T>(_ job: @escaping () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { (waiter: CheckedContinuation<T, Error>) in
            queue.async {
                do { waiter.resume(returning: try job()) } catch { waiter.resume(throwing: error) }
            }
        }
    }
}

/// Drosselt Rückmeldungen nach Wanduhrzeit (Live-Vorschau etwa achtmal pro Sekunde).
struct PaceKeeper {
    let interval: TimeInterval
    private var last: TimeInterval = 0

    init(interval: TimeInterval) { self.interval = interval }

    mutating func ready(at moment: TimeInterval = ProcessInfo.processInfo.systemUptime) -> Bool {
        guard moment - last >= interval else { return false }
        last = moment
        return true
    }
}
